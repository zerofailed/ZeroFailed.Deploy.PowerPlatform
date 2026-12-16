# <copyright file="Export-DataverseTableData.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_writeDataverseJsonFile.ps1
    . $PSScriptRoot/_assertEmptyExportFolder.ps1
    . $PSScriptRoot/Read-DataverseTableData.ps1
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_getDataverseExportFiles.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    # Make other functions available for mocking
    function Get-DataverseTableLoadOrder { param ($EnvironmentUrl, $Tables) }
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, $Headers, [switch] $All) }
    function _getDataverseEntitySets { param ($EnvironmentUrl) }

    $url = 'https://contoso-dev.crm11.dynamics.com'
    function New-Id { param ([string] $Prefix, [int] $Number) "00000000-0000-0000-0000-$Prefix{0:d10}" -f $Number }
    $product1 = New-Id 'c1' 1
    $product2 = New-Id 'c1' 2
    $category1 = New-Id 'c5' 1
    $category2 = New-Id 'c5' 2

    function New-Record {
        param ([hashtable] $Values)
        $record = [System.Collections.Generic.Dictionary[string, object]]::new()
        foreach ($key in $Values.Keys) { $record[$key] = $Values[$key] }
        $record
    }

    function New-Plan {
        [pscustomobject]@{
            Order = @('zfs_category', 'zfs_product')
            Tables = [ordered]@{
                zfs_category = @{ LogicalName = 'zfs_category'; EntitySetName = 'zfs_categories'; PrimaryIdAttribute = 'zfs_categoryid' }
                zfs_product = @{ LogicalName = 'zfs_product'; EntitySetName = 'zfs_products'; PrimaryIdAttribute = 'zfs_productid' }
            }
            ManyToMany = @(@{
                SchemaName = 'zfs_product_zfs_category'; Entity1 = 'zfs_product'; Entity2 = 'zfs_category'; IntersectEntity = 'zfs_product_zfs_category'
                Entity1Attribute = 'zfs_productid'; Entity2Attribute = 'zfs_categoryid'; Entity1NavigationProperty = 'zfs_product_zfs_category'
            })
        }
    }

    function Invoke-Export {
        param ([object[]] $Tables = @('ZFS_Product', @{ name = 'zfs_category'; filter = "statecode eq 0 and zfs_name ne 'A&B'" }), [string] $Path = (Join-Path $TestDrive 'export'))
        Export-DataverseTableData -EnvironmentUrl $url -Tables $Tables -Path $Path
    }
}

Describe 'Export-DataverseTableData' {

    BeforeEach {
        Remove-Item -Path (Join-Path $TestDrive '*') -Recurse -Force -ErrorAction Ignore
        Mock Get-DataverseTableLoadOrder { New-Plan }
        Mock _getDataverseEntitySets { @{ zfs_product_zfs_category = @{ EntitySetName = 'zfs_product_zfs_categoryset'; PrimaryIdAttribute = 'zfs_product_zfs_categoryid' } } }
        Mock _invokeDataverseWebApi -ParameterFilter { $Path -like 'zfs_products`?*' } {
            , @(
                (New-Record @{ '@odata.etag' = 'W/"1"'; zfs_productid = $product1; zfs_name = 'Widget'; zfs_price = [decimal] '9.50'; createdon = '2026-01-02T03:04:05Z'; _zfs_supplierid_value = $null })
                (New-Record @{ '@odata.etag' = 'W/"2"'; zfs_productid = $product2; zfs_name = 'Gadget'; _ownerid_value = $category1; '_ownerid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = 'systemuser' })
            )
        }
        # Only category1 is active, so the filter leaves out category2
        Mock _invokeDataverseWebApi -ParameterFilter { $Path -like 'zfs_categories`?*' } { , @((New-Record @{ zfs_categoryid = $category1.ToUpperInvariant(); zfs_name = 'Tools' })) }
        Mock _invokeDataverseWebApi -ParameterFilter { $Path -like 'zfs_product_zfs_categoryset`?*' } {
            , @(
                (New-Record @{ zfs_productid = $product1; zfs_categoryid = $category1 })
                (New-Record @{ zfs_productid = $product2.ToUpperInvariant(); zfs_categoryid = $category1 })
                (New-Record @{ zfs_productid = $product1; zfs_categoryid = $category2 })
            )
        }
    }

    Context 'Checks before reading the environment' {

        It 'should throw for <Case>' -ForEach @(
            @{ Case = 'no tables'; Tables = @(); Expected = 'There are no tables to export.' }
            @{ Case = 'a name that is not a logical name'; Tables = @('zfs product'); Expected = "'zfs product' isn't the logical name of a table. A logical name has only lowercase letters, digits and underscores." }
            @{ Case = 'a table that is there twice'; Tables = @('zfs_product', @{ name = 'ZFS_Product' }); Expected = "The table 'zfs_product' is in the list to export more than once." }
            @{ Case = 'an unknown setting'; Tables = @(@{ name = 'zfs_product'; columns = @('zfs_name') }); Expected = "A table to export has the setting 'columns'. Each table can only have 'name' and 'filter'." }
        ) {
            { Invoke-Export -Tables $tables } | Should -Throw $expected
            Should -Invoke Get-DataverseTableLoadOrder -Times 0
        }

        It 'should throw for a folder that is not empty' {
            $folder = Join-Path $TestDrive 'used'
            $null = New-Item -ItemType Directory -Path $folder
            Set-Content -Path (Join-Path $folder 'notes.txt') -Value 'x'

            { Invoke-Export -Path $folder } | Should -Throw "The folder '$folder' isn't empty. Export into a new folder, so that the export doesn't mix with other files."
            Should -Invoke Get-DataverseTableLoadOrder -Times 0
        }

        It 'should accept an empty folder' {
            $folder = Join-Path $TestDrive 'empty'
            $null = New-Item -ItemType Directory -Path $folder

            { Invoke-Export -Path $folder } | Should -Not -Throw
        }
    }

    Context 'An export' {

        BeforeEach {
            $result = Invoke-Export
            $folder = Join-Path $TestDrive 'export'
        }

        It 'should read the metadata of the tables in the list' {
            Should -Invoke Get-DataverseTableLoadOrder -Times 1 -ParameterFilter { $EnvironmentUrl -eq $url -and ($Tables -join ',') -eq 'zfs_product,zfs_category' }
        }

        It 'should read every column, sorted by ID, with the lookup annotations, in pages' {
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
                $Method -eq 'GET' -and $All -and $Path -eq 'zfs_products?$orderby=zfs_productid' -and
                $Headers.Prefer -eq 'odata.include-annotations="Microsoft.Dynamics.CRM.lookuplogicalname",odata.maxpagesize=5000'
            }
        }

        It 'should apply the filter, encoded for the URL' {
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "zfs_categories?`$orderby=zfs_categoryid&`$filter=statecode%20eq%200%20and%20zfs_name%20ne%20%27A%26B%27" }
        }

        It 'should read the associations from the intersect table' {
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
                $All -and $Path -eq 'zfs_product_zfs_categoryset?$select=zfs_productid,zfs_categoryid&$orderby=zfs_productid,zfs_categoryid' -and $Headers.Prefer -eq 'odata.maxpagesize=5000'
            }
        }

        It 'should write each table as a JSON array, without the ETags' {
            $json = Get-Content -Raw -Path (Join-Path $folder 'tables/zfs_product.json')
            $json | Should -Not -Match 'odata.etag'
            $json | Should -Not -Match "`r"
            $json | Should -Match '"zfs_price": 9.5\b'
            $json | Should -Match '"createdon": "2026-01-02T03:04:05Z"'
            (Get-Content -Raw -Path (Join-Path $folder 'tables/zfs_category.json')).TrimStart() | Should -BeLike '`[*'
        }

        It 'should keep only the associations between exported records, with lowercase IDs' {
            $json = Get-Content -Raw -Path (Join-Path $folder 'manyToMany/zfs_product_zfs_category.json')
            $json | Should -Not -Match $category2
            $json | Should -Match $product2
            $json | Should -Not -MatchExactly $product2.ToUpperInvariant()
        }

        It 'should write a manifest without the environment' {
            $manifest = Get-Content -Raw -Path (Join-Path $folder 'manifest.json') | ConvertFrom-Json
            $manifest.formatVersion | Should -Be 1
            Get-Content -Raw -Path (Join-Path $folder 'manifest.json') | Should -Match '"exportedOn": "\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ"'
            $manifest.tables.name | Should -Be @('zfs_product', 'zfs_category')
            $manifest.tables.records | Should -Be @(2, 1)
            $manifest.tables[0].filter | Should -BeNullOrEmpty
            $manifest.tables[1].filter | Should -Be "statecode eq 0 and zfs_name ne 'A&B'"
            $manifest.manyToMany[0].name | Should -Be 'zfs_product_zfs_category'
            $manifest.manyToMany[0].associations | Should -Be 2
            Get-Content -Raw -Path (Join-Path $folder 'manifest.json') | Should -Not -Match 'contoso'
        }

        It 'should return the folder and the counts' {
            $result.Path | Should -Be $folder
            $result.Tables['zfs_product'] | Should -Be 2
            $result.ManyToMany['zfs_product_zfs_category'] | Should -Be 2
        }

        It 'should give files that Read-DataverseTableData reads back as they were' {
            $data = Read-DataverseTableData -Path $folder

            @($data.Tables.Keys) | Should -Be @('zfs_product', 'zfs_category')
            $data.Tables['zfs_product'][0]['zfs_price'] | Should -Be ([decimal] '9.50')
            $data.Tables['zfs_product'][0]['createdon'] | Should -BeOfType [string]
            $data.Tables['zfs_product'][0].ContainsKey('_zfs_supplierid_value') | Should -BeTrue
            $data.Tables['zfs_product'][1]['_ownerid_value@Microsoft.Dynamics.CRM.lookuplogicalname'] | Should -Be 'systemuser'
            $data.ManyToMany['zfs_product_zfs_category'][1]['zfs_productid'] | Should -Be $product2
        }
    }

    It 'should resolve a path on a PowerShell drive' {
        $result = Invoke-Export -Path 'TestDrive:/drive-export'

        $result.Path | Should -Be (Join-Path $TestDrive 'drive-export')
        Test-Path (Join-Path $TestDrive 'drive-export/manifest.json') | Should -BeTrue
    }

    It 'should throw for a path that is a file' {
        $file = Join-Path $TestDrive 'file.json'
        Set-Content -Path $file -Value 'x'

        { Invoke-Export -Path $file } | Should -Throw "The folder '$file' isn't empty.*"
    }

    It 'should not read associations when the tables have no many-to-many relationships' {
        Mock Get-DataverseTableLoadOrder { $plan = New-Plan; $plan.ManyToMany = @(); $plan }

        $result = Invoke-Export

        Should -Invoke _getDataverseEntitySets -Times 0
        $result.ManyToMany.Count | Should -Be 0
        Test-Path (Join-Path $TestDrive 'export/manyToMany') | Should -BeFalse
    }

    It 'should throw when the intersect table has no entity set' {
        Mock _getDataverseEntitySets { @{} }

        { Invoke-Export } | Should -Throw "The environment has no entity set for the intersect table 'zfs_product_zfs_category' of the relationship 'zfs_product_zfs_category', so the function can't read its associations."
    }

    It 'should write no files when a read fails' {
        Mock _invokeDataverseWebApi -ParameterFilter { $Path -like 'zfs_categories`?*' } { throw 'The Dataverse Web API returned 400.' }

        { Invoke-Export } | Should -Throw 'The Dataverse Web API returned 400.'
        Test-Path (Join-Path $TestDrive 'export') | Should -BeFalse
    }
}
