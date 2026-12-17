# <copyright file="Invoke-DataverseSmokeTest.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Invoke-DataverseSmokeTest {
    <#
    .SYNOPSIS
        Checks that the tables and apps of a deployment exist in a Dataverse environment, and that each table's records can be read.
    .DESCRIPTION
        A smoke test is a quick check, after a deployment, that the environment works at all. The function makes these checks through the Dataverse Web API, and only reads:

        - Each table exists, and the function can read up to 5 of its records. A table can set a minimum number of records, and then the function reads up to that many, and fails the check when there are fewer. A table with no records passes when it has no minimum.
        - Each app exists: a model-driven app, or else a canvas app, with that unique name or display name.

        The function runs every check, even after one fails, and doesn't throw an error for a check that fails. An error from Dataverse, such as a missing privilege, fails the check, and its message is in the check's result.

        Returns a list of results, one for each check, each an object with these properties:

        - Kind: 'Table' or 'App'.
        - Name: the table's logical name, or the app's name as the caller gave it.
        - Passed: $true or $false.
        - Message: what the check found.

        The function needs the Azure sign-in from 'connectAzure', for the Web API.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'.
    .PARAMETER Tables
        The tables to check. Each item is a table's logical name, or a hashtable with 'name' and an optional 'minimumRecords', the fewest records that the table must have.
    .PARAMETER Apps
        The apps to check. Each item is an app's unique name, such as 'contoso_Products' for a model-driven app or 'contoso_products_1a2b3' for a canvas app, or the app's display name, such as 'Contoso Products'.
    .EXAMPLE
        ```powershell
        $results = Invoke-DataverseSmokeTest -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Tables 'contoso_product', @{ name = 'contoso_category'; minimumRecords = 1 } -Apps 'contoso_Products'
        $results | Where-Object { !$_.Passed }
        ```

        Checks two tables and an app, and lists the checks that failed.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter()]
        [AllowEmptyCollection()]
        [object[]] $Tables = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [string[]] $Apps = @()
    )

    # Check the input before any request, so that a mistake doesn't leave some checks run
    $tableChecks = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($item in $Tables) {
        if ($item -is [System.Collections.IDictionary]) {
            $unknown = @($item.get_Keys() | Where-Object { $_ -notin 'name', 'minimumRecords' })
            if ($unknown.Count -gt 0) {
                throw "A table to check has the setting '$($unknown[0])'. Each table can only have 'name' and 'minimumRecords'."
            }
            $name = "$($item['name'])".Trim()
            $minimum = 0
            # A blank minimum is the default, 0, as in the 'smokeTests' setting
            if (![string]::IsNullOrWhiteSpace("$($item['minimumRecords'])") -and (![int]::TryParse("$($item['minimumRecords'])", [ref] $minimum) -or $minimum -lt 0 -or $minimum -gt 5000)) {
                throw "The table '$name' has the minimum of records '$($item['minimumRecords'])'. It must be a whole number from 0 to 5000."
            }
        }
        else {
            $name = "$item".Trim()
            $minimum = 0
        }
        # The name goes into a filter, so it must be a plain logical name
        if ($name -cnotmatch '^[a-z][a-z0-9_]*\z') {
            throw "'$name' isn't a table's logical name. A logical name has lowercase letters, digits and underscores, and starts with a letter."
        }
        if ($tableChecks | Where-Object { $_.Name -eq $name }) {
            throw "The table '$name' is in the list more than once."
        }
        $tableChecks.Add(@{ Name = $name; Minimum = $minimum })
    }
    $appNames = [System.Collections.Generic.List[string]]::new()
    foreach ($app in $Apps) {
        $name = "$app".Trim()
        if (!$name) {
            throw "An app to check has no name."
        }
        if ($appNames -contains $name) {
            throw "The app '$name' is in the list more than once."
        }
        $appNames.Add($name)
    }

    $results = [System.Collections.Generic.List[object]]::new()
    $add = {
        param ($Kind, $Name, $Passed, $Message)
        $results.Add([pscustomobject]@{ Kind = $Kind; Name = $Name; Passed = $Passed; Message = $Message })
    }
    $webApi = @{ EnvironmentUrl = $EnvironmentUrl; Method = 'GET' }
    $records = { param ($Count) $Count -eq 1 ? 'record' : 'records' }

    if ($tableChecks.Count -gt 0) {
        # One request for every table's metadata
        $filter = ($tableChecks | ForEach-Object { "LogicalName eq '$($_.Name)'" }) -join ' or '
        $definitions = @{}
        $metadataError = $null
        try {
            $list = _invokeDataverseWebApi @webApi -Path "EntityDefinitions?`$select=LogicalName,EntitySetName,PrimaryIdAttribute&`$filter=$filter" -All
            foreach ($definition in @($list | Where-Object { $_ -is [System.Collections.IDictionary] })) {
                $definitions["$($definition['LogicalName'])"] = $definition
            }
        }
        catch {
            $metadataError = $_.Exception.Message
        }

        foreach ($table in $tableChecks) {
            if ($metadataError) {
                & $add 'Table' $table.Name $false "Couldn't read the tables' metadata: $metadataError"
                continue
            }
            if (!$definitions.ContainsKey($table.Name)) {
                & $add 'Table' $table.Name $false "There's no table '$($table.Name)' in the environment."
                continue
            }
            # Without these, the request would go to another path, such as the service root, which also returns a list
            $entitySet = "$($definitions[$table.Name]['EntitySetName'])"
            $idColumn = "$($definitions[$table.Name]['PrimaryIdAttribute'])"
            if (!$entitySet -or !$idColumn) {
                & $add 'Table' $table.Name $false "The table '$($table.Name)' can't be read through the Web API, because its metadata has no entity set name or primary column."
                continue
            }
            # Read only the ID column, so that a large minimum doesn't make the response too slow
            $top = [Math]::Max(5, $table.Minimum)
            try {
                $page = _invokeDataverseWebApi @webApi -Path "$entitySet`?`$select=$idColumn&`$top=$top"
                if ($page -isnot [System.Collections.Generic.IDictionary[string, object]] -or !$page.ContainsKey('value')) {
                    throw "The response had no list of records."
                }
                $count = @($page['value'] | Where-Object { $null -ne $_ }).Count
            }
            catch {
                & $add 'Table' $table.Name $false "Couldn't read the records of the table '$($table.Name)': $($_.Exception.Message)"
                continue
            }
            if ($count -lt $table.Minimum) {
                & $add 'Table' $table.Name $false "The table '$($table.Name)' has $count $(& $records $count), fewer than its minimum of $($table.Minimum)."
            }
            else {
                $more = $count -eq $top ? ' or more' : ''
                & $add 'Table' $table.Name $true "The table '$($table.Name)' exists, and the test read $count$more $(& $records $count)."
            }
        }
    }

    foreach ($name in $appNames) {
        # A parameter alias, so that characters such as '+' and '&' in a name reach Dataverse unchanged
        $alias = "@p1&@p1=$([uri]::EscapeDataString("'$($name.Replace("'", "''"))'"))"
        try {
            # A model-driven app's display name is in 'name'. A canvas app's unique name is in 'name', and its display name in 'displayname'.
            $modelDriven = _invokeDataverseWebApi @webApi -Path "appmodules?`$select=appmoduleid,uniquename,name&`$filter=uniquename eq @p1 or name eq $alias" -All
            $found = @($modelDriven | Where-Object { $_ -is [System.Collections.IDictionary] })
            if ($found.Count -gt 0) {
                & $add 'App' $name $true "The model-driven app '$($found[0]['name'])' ($($found[0]['uniquename'])) exists."
                continue
            }
            $canvas = _invokeDataverseWebApi @webApi -Path "canvasapps?`$select=canvasappid,name,displayname&`$filter=name eq @p1 or displayname eq $alias" -All
            $found = @($canvas | Where-Object { $_ -is [System.Collections.IDictionary] })
            if ($found.Count -gt 0) {
                & $add 'App' $name $true "The canvas app '$($found[0]['displayname'])' ($($found[0]['name'])) exists."
                continue
            }
            & $add 'App' $name $false "There's no model-driven app or canvas app with the unique name or display name '$name' in the environment."
        }
        catch {
            & $add 'App' $name $false "Couldn't look for the app '$name': $($_.Exception.Message)"
        }
    }

    # The comma stops PowerShell from unrolling the list, so that a caller always gets an array
    , $results.ToArray()
}
