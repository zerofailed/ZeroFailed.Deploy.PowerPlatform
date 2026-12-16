# <copyright file="Import-DataverseTableData.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Import-DataverseTableData {
    <#
    .SYNOPSIS
        Restores the records of some Dataverse tables, with their IDs, lookups, owners, states and many-to-many relationships.
    .DESCRIPTION
        Systems outside Dataverse can refer to records by their IDs, so the restore keeps each record's ID. It creates a record that doesn't exist, and overwrites one that does, with an upsert: a PATCH to the record's URL. It leaves alone the records in the environment that aren't in the data, and the columns that the data doesn't have.

        The restore overwrites records, so it needs -AllowDestructive in every environment. The function checks this before it reads or writes anything else.

        The function works out the order of the tables with Get-DataverseTableLoadOrder. It checks the data and the owners. It also checks that each record that a lookup or a many-to-many relationship refers to is in the data or in the environment. A problem stops the function before it writes anything. Then it restores the data in these steps:

        - The function activates each inactive record that the data makes active, because Dataverse doesn't allow changes to some inactive records.
        - The first pass creates or updates each record, table by table, without the lookups that wait for the second pass.
        - The second pass sets those lookups, once every record exists.
        - The function sets the state (statecode and statuscode) of each other record whose state in the environment differs from the data, because Dataverse creates records active.
        - It adds the many-to-many relationships in the data that the environment doesn't have, and doesn't remove any.

        Each step sends its requests in $batch requests of 100, with _invokeDataverseBatch. Dataverse saves each batch completely or not at all, and the function stops at the first batch that fails.

        Owners: the restore gives each record of a user-owned table the owner in the data. The owner needs its 'Microsoft.Dynamics.CRM.lookuplogicalname' annotation, which says whether it's a user or a team. The owner map changes the ID of an owner, such as a user whose ID differs in the target environment. The function stops when a mapped owner doesn't exist. The default owner replaces an owner that isn't an enabled user, or a team that can own records, in the environment. Without a default owner, the function stops before it writes anything, and lists the missing owners.

        Created on: a new record keeps the date in its 'createdon', through 'overriddencreatedon'. Dataverse can't change the date of a record that exists.

        Custom logic: by default, each request bypasses the environment's custom plugins and workflows, with the header 'MSCRM.BypassBusinessLogicExecution: CustomSync,CustomAsync'. It doesn't start Power Automate flows either, because of the header 'MSCRM.SuppressCallbackRegistrationExpanderJob: true'. So the restore doesn't send emails or change other records. Bypassing custom logic needs the privilege prvBypassCustomBusinessLogic, which the System Administrator role has. Use -RunCustomLogic to send neither header.

        The function doesn't copy file and image columns. It gives a warning for each table that has them.

        Some tables, such as cases and opportunities, close their records with their own messages, so Dataverse doesn't let the restore set their states. Dataverse also doesn't allow changes to some records once they're closed. A restore of these tables can fail.

        In what-if mode, the function doesn't change anything. It reads the environment, and reports the records that it would create and overwrite, and the relationships that it would add.

        When a step fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges']. They include the table or relationship of the failed batch, because the batches before it stay saved.

        Returns an object with these properties:

        - Order: the tables' logical names, in the order that the function loaded them.
        - Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Web API.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'.
    .PARAMETER Data
        The data to restore, a hashtable with two keys. 'Tables' maps each table's logical name onto its records, as the Dataverse Web API returns them, with the 'Microsoft.Dynamics.CRM.lookuplogicalname' annotations. 'ManyToMany' is optional, and maps the schema name of each many-to-many relationship onto its associations: each a hashtable with the IDs of the two records, by the relationship's intersect columns.
    .PARAMETER OwnerMap
        Maps the ID of an owner in the data onto the ID of a user or team in the environment. A user maps onto a user, and a team onto a team.
    .PARAMETER DefaultOwnerId
        The ID of the user that owns the records whose owners aren't in the environment.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration. The function uses it for the safeguards and its messages.
    .PARAMETER RunCustomLogic
        Let the environment's custom plugins, workflows and Power Automate flows run for the restored records.
    .PARAMETER AllowDestructive
        Allow the restore, which overwrites records. Pass the value of 'PowerPlatformAllowDestructive'.
    .PARAMETER WhatIfMode
        Don't change anything. Return the changes that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $data = @{
            Tables = @{
                zfs_product = @(
                    @{ zfs_productid = '00000000-0000-0000-0000-000000000001'; zfs_name = 'Widget'; statecode = 0; statuscode = 1 }
                )
            }
        }
        $result = Import-DataverseTableData -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Data $data -Environment $DeploymentConfig.ppEnvironment -AllowDestructive
        $result.Changes
        ```

        Creates the product 'Widget' with its ID, or overwrites it.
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

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Data,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $OwnerMap,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $DefaultOwnerId,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $RunCustomLogic,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $guid = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z'
    $domain = $Environment ? "$($Environment.domain)".Trim() : ''
    $place = $domain ? "the environment '$domain'" : 'the environment'
    $tablesData = $Data['Tables']
    if ($tablesData -isnot [System.Collections.IDictionary] -or $tablesData.Count -eq 0) {
        throw "The data to restore has no tables. 'Tables' must map each table's logical name onto its records."
    }
    $manyToManyData = $Data['ManyToMany'] -is [System.Collections.IDictionary] ? $Data['ManyToMany'] : @{}

    # Check the safeguards before reading anything
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }
    $mode = _resolvePowerPlatformChangeMode -Kind Destructive -Operation "restore table data into $place over the records that have the same IDs" @modeSettings

    # The data's table names may differ in case from the logical names. Keep their order, which breaks ties in the load order.
    $recordsByTable = [ordered]@{}
    foreach ($key in $tablesData.Keys) {
        $name = "$key".Trim().ToLowerInvariant()
        if ($recordsByTable.Contains($name)) {
            throw "The data has the table '$name' more than once, with names that differ only in case."
        }
        $recordsByTable[$name] = $null -eq $tablesData[$key] ? @() : @($tablesData[$key])
    }
    $plan = Get-DataverseTableLoadOrder -EnvironmentUrl $EnvironmentUrl -Tables @($recordsByTable.Keys)

    # Check the data before reading the environment's records
    $dataIds = @{}
    foreach ($tableName in $plan.Order) {
        $table = $plan.Tables[$tableName]
        if (@($table.FileColumns).Count -gt 0) {
            Write-Warning "The table '$tableName' has file or image columns ($(@($table.FileColumns) -join ', ')), which the restore doesn't copy."
        }
        $dataIds[$tableName] = [System.Collections.Generic.HashSet[string]]::new()
        foreach ($record in $recordsByTable[$tableName]) {
            if ($record -isnot [System.Collections.IDictionary]) {
                throw "Each record of the table '$tableName' in the data must be an object with the record's columns."
            }
            $id = "$($record[$table.PrimaryIdAttribute])"
            if ($id -notmatch $guid) {
                throw "A record of the table '$tableName' in the data has no ID in '$($table.PrimaryIdAttribute)', or an ID that isn't a GUID: '$id'."
            }
            if (!$dataIds[$tableName].Add($id.ToLowerInvariant())) {
                throw "The data has the record $id of the table '$tableName' more than once."
            }
        }
    }
    $relationships = @{}
    foreach ($relationship in $plan.ManyToMany) {
        $relationships[$relationship.SchemaName] = $relationship
    }
    $associations = @{}
    foreach ($schemaName in $manyToManyData.Keys) {
        $relationship = $relationships[$schemaName]
        if (!$relationship) {
            throw "'$schemaName' in the data's 'ManyToMany' isn't a many-to-many relationship between two tables in the data."
        }
        $associations[$schemaName] = $null -eq $manyToManyData[$schemaName] ? @() : @($manyToManyData[$schemaName])
        foreach ($association in $associations[$schemaName]) {
            if ($association -isnot [System.Collections.IDictionary] -or "$($association[$relationship.Entity1Attribute])" -notmatch $guid -or "$($association[$relationship.Entity2Attribute])" -notmatch $guid) {
                throw "Each association of the relationship '$schemaName' in the data must have the IDs of two records, in '$($relationship.Entity1Attribute)' and '$($relationship.Entity2Attribute)'."
            }
        }
    }

    # Read which records exist, with their states, and the owners, so that the function can stop before it writes anything
    $existing = @{}
    $owners = @{}
    foreach ($tableName in $plan.Order) {
        $table = $plan.Tables[$tableName]
        $select = @('statecode', 'statuscode' | Where-Object { $table.Columns.ContainsKey($_) })
        $existing[$tableName] = _findDataverseRecords -EnvironmentUrl $EnvironmentUrl -EntitySetName $table.EntitySetName -PrimaryIdAttribute $table.PrimaryIdAttribute -Ids @($dataIds[$tableName]) -Select $select
        if ($table.OwnershipType -ne 'OrganizationOwned') {
            foreach ($record in $recordsByTable[$tableName]) {
                if ($record['_ownerid_value']) {
                    $type = "$($record['_ownerid_value@Microsoft.Dynamics.CRM.lookuplogicalname'])"
                    if (!$type) {
                        throw "The record $($record[$table.PrimaryIdAttribute]) of the table '$tableName' has an owner, but not whether it's a user or a team. Export the data with the 'Microsoft.Dynamics.CRM.lookuplogicalname' annotations."
                    }
                    $owner = @{ Type = $type; Id = "$($record['_ownerid_value'])".ToLowerInvariant() }
                    $owners["$($owner.Type):$($owner.Id)"] = $owner
                }
            }
        }
    }
    $resolvedOwners = $owners.Count -gt 0 ? (_resolveDataverseOwners -EnvironmentUrl $EnvironmentUrl -Owners @($owners.Values) -OwnerMap $OwnerMap -DefaultOwnerId $DefaultOwnerId -Place $place) : @{}
    $entitySets = _getDataverseEntitySets -EnvironmentUrl $EnvironmentUrl
    $entitySetNames = @{}
    foreach ($name in $entitySets.Keys) {
        $entitySetNames[$name] = $entitySets[$name].EntitySetName
    }

    # The records that the lookups and associations refer to, by table
    $references = @{}
    $addReference = {
        param ($Table, $Id)
        if (!$references.ContainsKey($Table)) {
            $references[$Table] = [System.Collections.Generic.HashSet[string]]::new()
        }
        $null = $references[$Table].Add($Id)
    }

    $converted = @{}
    foreach ($tableName in $plan.Order) {
        $table = $plan.Tables[$tableName]
        $converted[$tableName] = @(
            foreach ($record in $recordsByTable[$tableName]) {
                $id = "$($record[$table.PrimaryIdAttribute])".ToLowerInvariant()
                $owner = $null
                if ($table.OwnershipType -ne 'OrganizationOwned' -and $record['_ownerid_value']) {
                    $type = "$($record['_ownerid_value@Microsoft.Dynamics.CRM.lookuplogicalname'])"
                    $owner = $resolvedOwners["${type}:$("$($record['_ownerid_value'])".ToLowerInvariant())"]
                }
                $result = _convertToDataverseRestoreRecord -Record $record -Table $table -Exists:($existing[$tableName].Contains($id)) -Owner $owner -EntitySetNames $entitySetNames
                # Leave out the state of a record that already has it
                $current = $existing[$tableName][$id]
                if ($result.State -and $current -and "$($current['statecode'])" -eq "$($result.State.statecode)" -and (!$result.State.Contains('statuscode') -or "$($current['statuscode'])" -eq "$($result.State.statuscode)")) {
                    $result.State = $null
                }
                # Activate an inactive record before the first pass updates it, because Dataverse doesn't allow changes to some inactive records
                if ($result.State -and $current -and "$($current['statecode'])" -ne '0' -and "$($result.State.statecode)" -eq '0') {
                    $result.Reactivate = $result.State
                    $result.State = $null
                }
                foreach ($reference in $result.References) {
                    & $addReference $reference.Table $reference.Id
                }
                $result
            }
        )
    }
    foreach ($schemaName in $associations.Keys) {
        $relationship = $relationships[$schemaName]
        foreach ($association in $associations[$schemaName]) {
            & $addReference $relationship.Entity1 "$($association[$relationship.Entity1Attribute])".ToLowerInvariant()
            & $addReference $relationship.Entity2 "$($association[$relationship.Entity2Attribute])".ToLowerInvariant()
        }
    }

    # Check that each record that the data refers to is in the data or the environment
    $found = @{}
    $missing = [System.Collections.Generic.List[string]]::new()
    foreach ($tableName in @($references.Keys | Sort-Object)) {
        $ids = @($references[$tableName] | Where-Object { !$dataIds[$tableName] -or !$dataIds[$tableName].Contains($_) } | Sort-Object)
        if ($ids.Count -gt 0) {
            $set = $entitySets[$tableName]
            $found[$tableName] = _findDataverseRecords -EnvironmentUrl $EnvironmentUrl -EntitySetName $set.EntitySetName -PrimaryIdAttribute $set.PrimaryIdAttribute -Ids $ids
            $ids | Where-Object { !$found[$tableName].Contains($_) } | ForEach-Object { $missing.Add("$tableName $_") }
        }
    }
    if ($missing.Count -gt 0) {
        $list = ($missing | Select-Object -First 10) -join ', '
        $more = $missing.Count -gt 10 ? ", and $($missing.Count - 10) more" : ''
        throw "The data refers to these records, which aren't in the data or in ${place}: $list$more. Add them to the data, or restore them first."
    }

    # The changes to the tables, which the function records once it has made them
    $tableChanges = [ordered]@{}
    foreach ($tableName in $plan.Order) {
        $count = $converted[$tableName].Count
        if ($count -gt 0) {
            $overwritten = @($converted[$tableName] | Where-Object { $existing[$tableName].Contains($_.Id) }).Count
            $tableChanges[$tableName] = @{
                Action = $overwritten -gt 0 ? 'Overwrite' : 'Create'
                Target = "table '$tableName' in $place"
                Description = "$count records: $($count - $overwritten) new, $overwritten overwritten"
            }
        }
    }

    # The associations that the environment doesn't have
    $newAssociations = [ordered]@{}
    foreach ($schemaName in @($associations.Keys | Sort-Object)) {
        $relationship = $relationships[$schemaName]
        $table1 = $plan.Tables[$relationship.Entity1]
        $table2 = $plan.Tables[$relationship.Entity2]
        $pairs = [ordered]@{}
        foreach ($association in $associations[$schemaName]) {
            $id1 = "$($association[$relationship.Entity1Attribute])".ToLowerInvariant()
            $id2 = "$($association[$relationship.Entity2Attribute])".ToLowerInvariant()
            $pairs["$id1|$id2"] = @{ Id1 = $id1; Id2 = $id2 }
        }
        $current = @{}
        foreach ($id1 in @($pairs.Values | ForEach-Object { $_.Id1 } | Select-Object -Unique)) {
            # Only a record that is already in the environment can have associations
            $inEnvironment = $existing[$relationship.Entity1].Contains($id1) -or ($found[$relationship.Entity1] -and $found[$relationship.Entity1].Contains($id1))
            if ($inEnvironment) {
                $related = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "$($table1.EntitySetName)($id1)/$($relationship.Entity1NavigationProperty)?`$select=$($table2.PrimaryIdAttribute)" -All
                foreach ($record in @($related | Where-Object { $_ -is [System.Collections.IDictionary] })) {
                    $current["$id1|$("$($record[$table2.PrimaryIdAttribute])".ToLowerInvariant())"] = $true
                }
            }
        }
        $toAdd = @($pairs.Keys | Where-Object { !$current.ContainsKey($_) } | ForEach-Object { $pairs[$_] })
        if ($toAdd.Count -gt 0) {
            $newAssociations[$schemaName] = $toAdd
        }
    }

    $changes = [System.Collections.Generic.List[object]]::new()
    if ($mode -ne 'Apply') {
        foreach ($change in $tableChanges.Values) {
            $changes.Add((_newPowerPlatformChange @change -Mode $mode))
        }
        foreach ($schemaName in $newAssociations.Keys) {
            $changes.Add((_newPowerPlatformChange -Action Create -Target "relationship '$schemaName' in $place" -Description "$($newAssociations[$schemaName].Count) associations" -Mode $mode))
        }
        return [pscustomobject]@{ Order = $plan.Order; Changes = $changes.ToArray() }
    }

    $headers = @{}
    if (!$RunCustomLogic) {
        $headers['MSCRM.BypassBusinessLogicExecution'] = 'CustomSync,CustomAsync'
        $headers['MSCRM.SuppressCallbackRegistrationExpanderJob'] = 'true'
    }
    $updateOnly = $headers + @{ 'If-Match' = '*' }

    # The change that the function is making, which may be partly saved when a batch fails
    $inProgress = $null
    try {
        # Activate the inactive records that the data makes active. Then the first pass creates or updates each record, without the lookups that wait for the second pass. The second pass sets those lookups, and then the states of the records.
        $updates = @{ Reactivate = 'the states'; Deferred = 'the lookups'; State = 'the states' }
        foreach ($step in 'Reactivate', 'FirstPass', 'Deferred', 'State') {
            foreach ($tableName in $plan.Order) {
                $set = $plan.Tables[$tableName].EntitySetName
                if ($step -eq 'FirstPass') {
                    $requests = @($converted[$tableName] | ForEach-Object { @{ Method = 'PATCH'; Path = "$set($($_.Id))"; Body = $_.Body; Headers = $headers } })
                    $change = $tableChanges[$tableName]
                }
                else {
                    $requests = @($converted[$tableName] | Where-Object { $_[$step] -and $_[$step].Count -gt 0 } | ForEach-Object {
                        @{ Method = 'PATCH'; Path = "$set($($_.Id))"; Body = $_[$step]; Headers = $updateOnly }
                    })
                    $change = @{ Action = 'Update'; Target = "table '$tableName' in $place"; Description = "$($updates[$step]) of $($requests.Count) records" }
                }
                if ($requests.Count -gt 0) {
                    $inProgress = $change
                    $null = _invokeDataverseBatch -EnvironmentUrl $EnvironmentUrl -Requests $requests
                    $inProgress = $null
                    if ($step -eq 'FirstPass') {
                        $changes.Add((_newPowerPlatformChange @change -Mode Apply))
                    }
                }
            }
        }

        if ($newAssociations.Count -gt 0) {
            $root = _getDataverseEnvironmentRoot -EnvironmentUrl $EnvironmentUrl
            foreach ($schemaName in $newAssociations.Keys) {
                $relationship = $relationships[$schemaName]
                $set1 = $plan.Tables[$relationship.Entity1].EntitySetName
                $set2 = $plan.Tables[$relationship.Entity2].EntitySetName
                $requests = @($newAssociations[$schemaName] | ForEach-Object {
                    @{
                        Method = 'POST'
                        Path = "$set1($($_.Id1))/$($relationship.Entity1NavigationProperty)/`$ref"
                        Body = @{ '@odata.id' = "$root/api/data/v9.2/$set2($($_.Id2))" }
                        Headers = $headers
                    }
                })
                $change = @{ Action = 'Create'; Target = "relationship '$schemaName' in $place"; Description = "$($requests.Count) associations" }
                $inProgress = $change
                $null = _invokeDataverseBatch -EnvironmentUrl $EnvironmentUrl -Requests $requests
                $inProgress = $null
                $changes.Add((_newPowerPlatformChange @change -Mode Apply))
            }
        }
    }
    catch {
        # Attach the changes that the function made before the error, so that the run's list of changes has them
        if ($inProgress) {
            $partial = @{ Action = $inProgress.Action; Target = $inProgress.Target; Description = "$($inProgress.Description), stopped by the error. The error says which batches Dataverse saved." }
            $changes.Add((_newPowerPlatformChange @partial -Mode Apply))
        }
        $_.Exception.Data['PowerPlatformChanges'] = $changes.ToArray()
        throw
    }

    [pscustomobject]@{ Order = $plan.Order; Changes = $changes.ToArray() }
}
