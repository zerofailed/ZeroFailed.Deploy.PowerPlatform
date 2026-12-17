# <copyright file="Invoke-DataverseSmokeTest.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'

    # A fake environment: the tables' metadata, the records of each entity set, and the apps
    function Set-Environment {
        param ([hashtable] $Records = @{}, [string[]] $ModelDrivenApps = @(), [string[]] $CanvasApps = @())
        $script:records = $Records
        $script:modelDrivenApps = $ModelDrivenApps
        $script:canvasApps = $CanvasApps
    }

    function Invoke-FakeWebApi {
        param ($Path)
        if ($Path -like 'EntityDefinitions*') {
            $names = [regex]::Matches($Path, "LogicalName eq '([a-z0-9_]+)'") | ForEach-Object { $_.Groups[1].Value }
            return , @($names | Where-Object { $script:records.ContainsKey($_) } | ForEach-Object { @{ LogicalName = $_; EntitySetName = "$($_)s"; PrimaryIdAttribute = "$($_)id" } })
        }
        if ($Path -match "^appmodules\?.*@p1=(.*)$") {
            $name = [uri]::UnescapeDataString($Matches[1]).Trim("'")
            return , @($script:modelDrivenApps | Where-Object { $_ -eq $name -or "$_ app" -eq $name } | ForEach-Object { @{ appmoduleid = '1'; uniquename = $_; name = "$_ app" } })
        }
        if ($Path -match "^canvasapps\?.*@p1=(.*)$") {
            $name = [uri]::UnescapeDataString($Matches[1]).Trim("'")
            return , @($script:canvasApps | Where-Object { $_ -eq $name -or "$_ canvas" -eq $name } | ForEach-Object { @{ canvasappid = '2'; name = $_; displayname = "$_ canvas" } })
        }
        if ($Path -match '^([a-z0-9_]+)s\?\$select=([a-z0-9_]+)id&\$top=(\d+)$' -and $Matches[1] -eq $Matches[2]) {
            $count = [Math]::Min($script:records[$Matches[1]], [int] $Matches[3])
            # The real function returns a dictionary, which has 'ContainsKey' but not 'Contains'
            $page = [System.Collections.Generic.Dictionary[string, object]]::new()
            $page['value'] = @(1..$count | Where-Object { $count -gt 0 } | ForEach-Object { @{ id = $_ } })
            return $page
        }
        throw "Unexpected path: $Path"
    }
}

Describe 'Invoke-DataverseSmokeTest' {

    BeforeEach {
        Mock _invokeDataverseWebApi { Invoke-FakeWebApi -Path $Path }
    }

    It 'should pass a table that exists and can be read, even with no records' {
        Set-Environment -Records @{ contoso_product = 7; contoso_category = 0 }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables 'contoso_product', ' contoso_category '

        $results | Should -HaveCount 2
        $results[0].Kind | Should -Be 'Table'
        $results[0].Name | Should -Be 'contoso_product'
        $results[0].Passed | Should -BeTrue
        $results[0].Message | Should -Be "The table 'contoso_product' exists, and the test read 5 or more records."
        $results[1].Passed | Should -BeTrue
        $results[1].Message | Should -Be "The table 'contoso_category' exists, and the test read 0 records."
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
            $Path -eq "EntityDefinitions?`$select=LogicalName,EntitySetName,PrimaryIdAttribute&`$filter=LogicalName eq 'contoso_product' or LogicalName eq 'contoso_category'"
        }
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "contoso_products?`$select=contoso_productid&`$top=5" -and !$All }
    }

    It 'should check the minimum number of records, and read that many' {
        Set-Environment -Records @{ contoso_product = 7; contoso_category = 1; contoso_tag = 1 }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables @{ name = 'contoso_product'; minimumRecords = 7 }, @{ name = 'contoso_category'; minimumRecords = '3' }, @{ name = 'contoso_tag'; minimumRecords = ' ' }

        $results[0].Passed | Should -BeTrue
        $results[0].Message | Should -Be "The table 'contoso_product' exists, and the test read 7 or more records."
        $results[1].Passed | Should -BeFalse
        $results[1].Message | Should -Be "The table 'contoso_category' has 1 record, fewer than its minimum of 3."
        $results[2].Passed | Should -BeTrue
        $results[2].Message | Should -Be "The table 'contoso_tag' exists, and the test read 1 record."
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "contoso_products?`$select=contoso_productid&`$top=7" }
    }

    It 'should fail a table that does not exist, and still check the others' {
        Set-Environment -Records @{ contoso_product = 1 }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables 'contoso_missing', 'contoso_product'

        $results[0].Passed | Should -BeFalse
        $results[0].Message | Should -Be "There's no table 'contoso_missing' in the environment."
        $results[1].Passed | Should -BeTrue
    }

    It "should fail a table whose records can't be read, with Dataverse's message" {
        Set-Environment -Records @{ contoso_product = 1; contoso_category = 1 }
        Mock _invokeDataverseWebApi { throw 'The Dataverse Web API returned 403.' } -ParameterFilter { $Path -like 'contoso_products?*' }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables 'contoso_product', 'contoso_category'

        $results[0].Passed | Should -BeFalse
        $results[0].Message | Should -Be "Couldn't read the records of the table 'contoso_product': The Dataverse Web API returned 403."
        $results[1].Passed | Should -BeTrue
    }

    It "should fail a table whose metadata has no <Missing>, without reading it" -ForEach @(
        @{ Missing = 'entity set name'; Definition = @{ LogicalName = 'contoso_product'; EntitySetName = $null; PrimaryIdAttribute = 'contoso_productid' } }
        @{ Missing = 'primary column'; Definition = @{ LogicalName = 'contoso_product'; EntitySetName = 'contoso_products'; PrimaryIdAttribute = '' } }
    ) {
        Mock _invokeDataverseWebApi { , @($Definition) } -ParameterFilter { $Path -like 'EntityDefinitions*' }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables 'contoso_product'

        $results[0].Passed | Should -BeFalse
        $results[0].Message | Should -Be "The table 'contoso_product' can't be read through the Web API, because its metadata has no entity set name or primary column."
        Should -Invoke _invokeDataverseWebApi -Times 1
    }

    It 'should fail a table when the response has no list of records' {
        Set-Environment -Records @{ contoso_product = 1 }
        Mock _invokeDataverseWebApi { $null } -ParameterFilter { $Path -like 'contoso_products?*' }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables 'contoso_product'

        $results[0].Passed | Should -BeFalse
        $results[0].Message | Should -Be "Couldn't read the records of the table 'contoso_product': The response had no list of records."
    }

    It "should fail every table when the metadata can't be read" {
        Mock _invokeDataverseWebApi { throw 'The Dataverse Web API returned 500.' } -ParameterFilter { $Path -like 'EntityDefinitions*' }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables 'contoso_product', 'contoso_category'

        $results | Should -HaveCount 2
        $results | ForEach-Object { $_.Passed | Should -BeFalse; $_.Message | Should -Be "Couldn't read the tables' metadata: The Dataverse Web API returned 500." }
    }

    It 'should find a model-driven app, and then a canvas app, by its unique name or display name' {
        Set-Environment -ModelDrivenApps 'contoso_Products' -CanvasApps 'contoso_stock_1a2b3'

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Apps 'contoso_Products', 'contoso_stock_1a2b3', 'contoso_stock_1a2b3 canvas', 'contoso_missing'

        $results | Should -HaveCount 4
        $results[0].Kind | Should -Be 'App'
        $results[0].Name | Should -Be 'contoso_Products'
        $results[0].Passed | Should -BeTrue
        $results[0].Message | Should -Be "The model-driven app 'contoso_Products app' (contoso_Products) exists."
        $results[1].Passed | Should -BeTrue
        $results[1].Message | Should -Be "The canvas app 'contoso_stock_1a2b3 canvas' (contoso_stock_1a2b3) exists."
        $results[2].Name | Should -Be 'contoso_stock_1a2b3 canvas'
        $results[2].Message | Should -Be "The canvas app 'contoso_stock_1a2b3 canvas' (contoso_stock_1a2b3) exists."
        $results[3].Passed | Should -BeFalse
        $results[3].Message | Should -Be "There's no model-driven app or canvas app with the unique name or display name 'contoso_missing' in the environment."
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "appmodules?`$select=appmoduleid,uniquename,name&`$filter=uniquename eq @p1 or name eq @p1&@p1=%27contoso_Products%27" -and $All }
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "canvasapps?`$select=canvasappid,name,displayname&`$filter=name eq @p1 or displayname eq @p1&@p1=%27contoso_stock_1a2b3%27" -and $All }
        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Path -like 'canvasapps*contoso_Products*' }
    }

    It "should encode an app's name, and fail the check when Dataverse returns an error" {
        Mock _invokeDataverseWebApi { throw 'The Dataverse Web API returned 403.' } -ParameterFilter { $Path -like 'appmodules*' }

        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url -Apps "O'Neil & Sons"

        $results[0].Passed | Should -BeFalse
        $results[0].Message | Should -Be "Couldn't look for the app 'O'Neil & Sons': The Dataverse Web API returned 403."
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like "*@p1=%27O%27%27Neil%20%26%20Sons%27" }
    }

    It 'should return an empty list, and send no requests, when there is nothing to check' {
        $results = Invoke-DataverseSmokeTest -EnvironmentUrl $url

        , $results | Should -BeOfType [object[]]
        $results | Should -HaveCount 0
        Should -Invoke _invokeDataverseWebApi -Times 0
    }

    It 'should throw before any request for <Case>' -ForEach @(
        @{ Case = 'a name that is not a logical name'; Tables = @('Contoso Product'); Apps = @(); Expected = "'Contoso Product' isn't a table's logical name. A logical name has lowercase letters, digits and underscores, and starts with a letter." }
        @{ Case = 'a table listed twice'; Tables = @('contoso_product', @{ name = 'contoso_product' }); Apps = @(); Expected = "The table 'contoso_product' is in the list more than once." }
        @{ Case = 'an unknown setting'; Tables = @(@{ name = 'contoso_product'; filter = 'x' }); Apps = @(); Expected = "A table to check has the setting 'filter'. Each table can only have 'name' and 'minimumRecords'." }
        @{ Case = 'a minimum that is not valid'; Tables = @(@{ name = 'contoso_product'; minimumRecords = -1 }); Apps = @(); Expected = "The table 'contoso_product' has the minimum of records '-1'. It must be a whole number from 0 to 5000." }
        @{ Case = 'an app with no name'; Tables = @(); Apps = @(' '); Expected = 'An app to check has no name.' }
        @{ Case = 'an app listed twice'; Tables = @(); Apps = @('a', 'a'); Expected = "The app 'a' is in the list more than once." }
    ) {
        { Invoke-DataverseSmokeTest -EnvironmentUrl $url -Tables $Tables -Apps $Apps } | Should -Throw $Expected
        Should -Invoke _invokeDataverseWebApi -Times 0
    }
}
