# <copyright file="Import-DataverseTableData.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1
    . $PSScriptRoot/_getDataverseEnvironmentRoot.ps1
    . $PSScriptRoot/_convertToDataverseRestoreRecord.ps1

    # Make other functions available for mocking
    function Get-DataverseTableLoadOrder { param ($EnvironmentUrl, $Tables) }
    function _findDataverseRecords { param ($EnvironmentUrl, $EntitySetName, $PrimaryIdAttribute, $Ids, $Select, $Filter) }
    function _resolveDataverseOwners { param ($EnvironmentUrl, $Owners, $OwnerMap, $DefaultOwnerId, $Place) }
    function _getDataverseEntitySets { param ($EnvironmentUrl) }
    function _invokeDataverseBatch { param ($EnvironmentUrl, $Requests) }
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    $environment = @{ domain = 'contoso-test'; isProduction = $false; adoptExisting = $false }
    function New-Id { param ([string] $Prefix, [int] $Number) "00000000-0000-0000-0000-$Prefix{0:d10}" -f $Number }
    $product1 = New-Id 'c1' 1
    $product2 = New-Id 'c1' 2
    $match1 = New-Id 'c2' 1
    $tag1 = New-Id 'c3' 1
    $tag2 = New-Id 'c3' 2
    $user1 = New-Id 'a1' 1
    $account1 = New-Id 'd1' 1
    $account2 = New-Id 'd1' 2

    function New-Column { param ([string] $Type = 'String') @{ Type = $Type; ValidForCreate = $true; ValidForUpdate = $true } }

    function New-Plan {
        $tables = [ordered]@{
            zfs_product = @{
                LogicalName = 'zfs_product'; EntitySetName = 'zfs_products'; PrimaryIdAttribute = 'zfs_productid'; OwnershipType = 'UserOwned'; FileColumns = @()
                Columns = @{ zfs_name = New-Column; statecode = New-Column State; statuscode = New-Column Status; zfs_preferredmatchid = New-Column Lookup; zfs_supplierid = New-Column Lookup }
                Lookups = @{
                    zfs_preferredmatchid = @{ Targets = @{ zfm_productmatch = 'zfs_PreferredMatchId' }; Deferred = $true; CanCreate = $true; CanUpdate = $true }
                    zfs_supplierid = @{ Targets = @{ account = 'zfs_SupplierId' }; Deferred = $false; CanCreate = $true; CanUpdate = $true }
                }
            }
            zfm_productmatch = @{
                LogicalName = 'zfm_productmatch'; EntitySetName = 'zfm_productmatchs'; PrimaryIdAttribute = 'zfm_productmatchid'; OwnershipType = 'OrganizationOwned'; FileColumns = @('zfm_photo')
                Columns = @{ zfm_name = New-Column; zfs_productid = New-Column Lookup }
                Lookups = @{ zfs_productid = @{ Targets = @{ zfs_product = 'zfs_ProductId' }; Deferred = $false; CanCreate = $true; CanUpdate = $true } }
            }
            zfs_tag = @{
                LogicalName = 'zfs_tag'; EntitySetName = 'zfs_tags'; PrimaryIdAttribute = 'zfs_tagid'; OwnershipType = 'OrganizationOwned'; FileColumns = @()
                Columns = @{ zfs_name = New-Column }; Lookups = @{}
            }
        }
        [pscustomobject]@{
            Order = @($tables.Keys)
            Tables = $tables
            ManyToMany = @(@{
                SchemaName = 'zfs_product_zfs_tag'; Entity1 = 'zfs_product'; Entity2 = 'zfs_tag'
                Entity1Attribute = 'zfs_productid'; Entity2Attribute = 'zfs_tagid'; Entity1NavigationProperty = 'zfs_product_zfs_tag'
            })
        }
    }

    function New-Data {
        @{
            Tables = @{
                # The keys can differ in case from the logical names
                ZFS_Product = @(
                    @{ zfs_productid = $product1; zfs_name = 'Widget'; statecode = 0; statuscode = 1; _ownerid_value = $user1; '_ownerid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = 'systemuser'; _zfs_preferredmatchid_value = $match1 }
                    @{ zfs_productid = $product2; zfs_name = 'Gadget'; statecode = 1; statuscode = 2; _ownerid_value = $user1; '_ownerid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = 'systemuser' }
                )
                zfm_productmatch = @(
                    @{ zfm_productmatchid = $match1; zfm_name = 'Match'; _zfs_productid_value = $product1; _ownerid_value = $user1 }
                )
                zfs_tag = @(
                    @{ zfs_tagid = $tag1; zfs_name = 'Red' }
                    @{ zfs_tagid = $tag2; zfs_name = 'Blue' }
                )
            }
            ManyToMany = @{
                zfs_product_zfs_tag = @(
                    @{ zfs_productid = $product1; zfs_tagid = $tag1 }
                    @{ zfs_productid = $product1; zfs_tagid = $tag2 }
                    @{ zfs_productid = $product1.ToUpperInvariant(); zfs_tagid = $tag2 }
                )
            }
        }
    }

    function Invoke-Import {
        param ([hashtable] $Data = (New-Data), [hashtable] $Options = @{ AllowDestructive = $true })
        Import-DataverseTableData -EnvironmentUrl $url -Data $Data -Environment $environment @Options
    }
}

Describe 'Import-DataverseTableData' {

    BeforeEach {
        Mock Write-Warning {}
        Mock Get-DataverseTableLoadOrder { New-Plan }
        # product1 (with another status), tag1 and account1 exist in the target
        $script:inTarget = @{
            $product1 = @{ zfs_productid = $product1; statecode = 0; statuscode = 3 }
            $tag1 = @{ zfs_tagid = $tag1 }
            $account1 = @{ accountid = $account1 }
        }
        Mock _findDataverseRecords {
            $found = @{}
            foreach ($id in $Ids) { if ($script:inTarget.ContainsKey($id)) { $found[$id] = $script:inTarget[$id] } }
            $found
        }
        Mock _resolveDataverseOwners { @{ "systemuser:$user1" = @{ Type = 'systemuser'; Id = 'target-user' } } }
        Mock _getDataverseEntitySets {
            @{
                zfs_product = @{ EntitySetName = 'zfs_products'; PrimaryIdAttribute = 'zfs_productid' }
                zfm_productmatch = @{ EntitySetName = 'zfm_productmatchs'; PrimaryIdAttribute = 'zfm_productmatchid' }
                zfs_tag = @{ EntitySetName = 'zfs_tags'; PrimaryIdAttribute = 'zfs_tagid' }
                account = @{ EntitySetName = 'accounts'; PrimaryIdAttribute = 'accountid' }
            }
        }
        # product1 already has tag1
        Mock _invokeDataverseWebApi { , @(@{ zfs_tagid = $tag1.ToUpperInvariant() }) }
        $script:batches = [System.Collections.Generic.List[object]]::new()
        Mock _invokeDataverseBatch { $script:batches.Add(@($Requests)) }
    }

    Context 'Checks before reading the environment' {

        It 'should throw without tables' {
            { Invoke-Import -Data @{ Tables = @{} } } | Should -Throw "The data to restore has no tables. 'Tables' must map each table's logical name onto its records."
        }

        It 'should throw without AllowDestructive, before it reads anything' {
            { Invoke-Import -Options @{} } |
                Should -Throw "The deployment can't restore table data into the environment 'contoso-test' over the records that have the same IDs unless 'PowerPlatformAllowDestructive' is true*"
            Should -Invoke Get-DataverseTableLoadOrder -Times 0
        }

        It 'should throw for <Case>' -ForEach @(
            @{ Case = 'two tables whose names differ only in case'; Change = { $tables = [System.Collections.Generic.Dictionary[string, object]]::new(); foreach ($key in $data.Tables.Keys) { $tables[$key] = $data.Tables[$key] }; $tables['zfs_product'] = @(); $data.Tables = $tables }; Expected = "The data has the table 'zfs_product' more than once, with names that differ only in case." }
            @{ Case = 'an owner without its type'; Change = { $data.Tables.ZFS_Product[1].Remove('_ownerid_value@Microsoft.Dynamics.CRM.lookuplogicalname') }; Expected = "The record 00000000-0000-0000-0000-c10000000002 of the table 'zfs_product' has an owner, but not whether it's a user or a team. Export the data with the 'Microsoft.Dynamics.CRM.lookuplogicalname' annotations." }
            @{ Case = 'a record without an ID'; Change = { $data.Tables.zfs_tag = @(@{ zfs_name = 'x' }) }; Expected = "A record of the table 'zfs_tag' in the data has no ID in 'zfs_tagid', or an ID that isn't a GUID: ''." }
            @{ Case = 'a record that is not an object'; Change = { $data.Tables.zfs_tag = @('x') }; Expected = "Each record of the table 'zfs_tag' in the data must be an object with the record's columns." }
            @{ Case = 'a record that is there twice'; Change = { $data.Tables.zfs_tag = @(@{ zfs_tagid = $tag1 }, @{ zfs_tagid = $tag1.ToUpperInvariant() }) }; Expected = "The data has the record 00000000-0000-0000-0000-C30000000001 of the table 'zfs_tag' more than once." }
            @{ Case = 'an unknown relationship'; Change = { $data.ManyToMany = @{ zfs_other = @() } }; Expected = "'zfs_other' in the data's 'ManyToMany' isn't a many-to-many relationship between two tables in the data." }
            @{ Case = 'an association without both IDs'; Change = { $data.ManyToMany.zfs_product_zfs_tag = @(@{ zfs_productid = $product1 }) }; Expected = "Each association of the relationship 'zfs_product_zfs_tag' in the data must have the IDs of two records, in 'zfs_productid' and 'zfs_tagid'." }
        ) {
            $data = New-Data
            & $change

            { Invoke-Import -Data $data } | Should -Throw $expected
            Should -Invoke _invokeDataverseBatch -Times 0
        }
    }

    It 'should work out the order of the tables in the data, and warn about file and image columns' {
        $null = Invoke-Import

        Should -Invoke Get-DataverseTableLoadOrder -Times 1 -ParameterFilter { $EnvironmentUrl -eq $url -and @($Tables).Count -eq 3 -and $Tables -contains 'zfs_product' }
        Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -eq "The table 'zfm_productmatch' has file or image columns (zfm_photo), which the restore doesn't copy." }
    }

    It 'should keep the order of the tables in the data' {
        $data = New-Data
        $data.Tables = [ordered]@{ zfs_tag = $data.Tables.zfs_tag; zfm_productmatch = $data.Tables.zfm_productmatch; ZFS_Product = $data.Tables.ZFS_Product }

        $null = Invoke-Import -Data $data

        Should -Invoke Get-DataverseTableLoadOrder -Times 1 -ParameterFilter { ($Tables -join ',') -eq 'zfs_tag,zfm_productmatch,zfs_product' }
    }

    It 'should treat a table without records as empty' {
        $data = New-Data
        $data.Tables.zfs_tag = $null
        $data.Remove('ManyToMany')

        $null = Invoke-Import -Data $data

        $script:batches.Path | Should -Not -Contain "zfs_tags($tag1)"
    }

    It 'should read which records exist, with their states when the table has them' {
        $null = Invoke-Import

        Should -Invoke _findDataverseRecords -Times 1 -ParameterFilter { $EntitySetName -eq 'zfs_products' -and $PrimaryIdAttribute -eq 'zfs_productid' -and ($Select -join ',') -eq 'statecode,statuscode' -and @($Ids).Count -eq 2 }
        Should -Invoke _findDataverseRecords -Times 1 -ParameterFilter { $EntitySetName -eq 'zfs_tags' -and @($Select).Count -eq 0 }
    }

    Context 'Records that the data refers to' {

        It 'should check that the records that the lookups refer to exist, when they are not in the data' {
            $data = New-Data
            $data.Tables.ZFS_Product[1]['_zfs_supplierid_value'] = $account1

            $null = Invoke-Import -Data $data

            Should -Invoke _findDataverseRecords -Times 1 -ParameterFilter { $EntitySetName -eq 'accounts' -and $PrimaryIdAttribute -eq 'accountid' -and ($Ids -join ',') -eq $account1 }
            $script:batches[0][1].Body['zfs_SupplierId@odata.bind'] | Should -Be "/accounts($account1)"
        }

        It 'should throw, before it writes anything, when a record that the data refers to is not in the data or the environment' {
            $data = New-Data
            $data.Tables.ZFS_Product[1]['_zfs_supplierid_value'] = $account2
            $data.ManyToMany.zfs_product_zfs_tag += @{ zfs_productid = $product1; zfs_tagid = $tag2.Replace('c3', 'c4') }

            { Invoke-Import -Data $data } |
                Should -Throw "The data refers to these records, which aren't in the data or in the environment 'contoso-test': account $account2, zfs_tag $($tag2.Replace('c3', 'c4')). Add them to the data, or restore them first."
            Should -Invoke _invokeDataverseBatch -Times 0
        }

        It 'should read the associations of a record that is in the environment but not in the data' {
            $script:inTarget[$product2] = @{ zfs_productid = $product2 }
            $data = New-Data
            $data.Tables.ZFS_Product = @($data.Tables.ZFS_Product[0])
            $data.ManyToMany.zfs_product_zfs_tag = @(@{ zfs_productid = $product2; zfs_tagid = $tag1 })

            $result = Invoke-Import -Data $data -Options @{ AllowDestructive = $true; WhatIfMode = $true }

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like "zfs_products($product2)/*" }
            $result.Changes.Target | Should -Not -Contain "relationship 'zfs_product_zfs_tag' in the environment 'contoso-test'"
        }
    }

    It 'should resolve the owners of the user-owned tables only, with the owner map and the default owner' {
        $null = Invoke-Import -Options @{ AllowDestructive = $true; OwnerMap = @{ a = 'b' }; DefaultOwnerId = 'default-user' }

        Should -Invoke _resolveDataverseOwners -Times 1 -ParameterFilter {
            @($Owners).Count -eq 1 -and $Owners[0].Type -eq 'systemuser' -and $Owners[0].Id -eq $user1 -and $OwnerMap.a -eq 'b' -and $DefaultOwnerId -eq 'default-user' -and $Place -eq "the environment 'contoso-test'"
        }
    }

    Context 'A real run' {

        BeforeEach {
            $result = Invoke-Import
        }

        It 'should create or update the records table by table, in the load order, bypassing custom logic' {
            $script:batches.Count | Should -Be 6
            $script:batches[0].Path | Should -Be @("zfs_products($product1)", "zfs_products($product2)")
            $script:batches[1].Path | Should -Be @("zfm_productmatchs($match1)")
            $script:batches[2].Path | Should -Be @("zfs_tags($tag1)", "zfs_tags($tag2)")
            $first = $script:batches[0][0]
            $first.Method | Should -Be 'PATCH'
            $first.Headers['MSCRM.BypassBusinessLogicExecution'] | Should -Be 'CustomSync,CustomAsync'
            $first.Headers['MSCRM.SuppressCallbackRegistrationExpanderJob'] | Should -Be 'true'
            $first.Headers.ContainsKey('If-Match') | Should -BeFalse
            $first.Body['ownerid@odata.bind'] | Should -Be '/systemusers(target-user)'
            $first.Body.Contains('zfs_PreferredMatchId@odata.bind') | Should -BeFalse
            $script:batches[1][0].Body['zfs_ProductId@odata.bind'] | Should -Be "/zfs_products($product1)"
        }

        It 'should set the lookups that wait for the second pass on records that exist' {
            $second = $script:batches[3]
            $second.Path | Should -Be @("zfs_products($product1)")
            $second[0].Body['zfs_PreferredMatchId@odata.bind'] | Should -Be "/zfm_productmatchs($match1)"
            $second[0].Headers['If-Match'] | Should -Be '*'
            $second[0].Headers['MSCRM.BypassBusinessLogicExecution'] | Should -Be 'CustomSync,CustomAsync'
        }

        It 'should then set the states of the records that need them' {
            # product1 exists, with another status in the target; product2 is new and inactive
            $states = $script:batches[4]
            $states.Path | Should -Be @("zfs_products($product1)", "zfs_products($product2)")
            $states[1].Body.statecode | Should -Be 1
            $states[1].Body.statuscode | Should -Be 2
            $states[1].Headers['If-Match'] | Should -Be '*'
        }

        It 'should activate an inactive record before the first pass, and not set its state again' {
            $script:inTarget[$product1] = @{ zfs_productid = $product1; statecode = 1; statuscode = 2 }
            $script:batches.Clear()

            $null = Invoke-Import

            $script:batches[0].Path | Should -Be @("zfs_products($product1)")
            $script:batches[0][0].Body.statecode | Should -Be 0
            $script:batches[0][0].Body.statuscode | Should -Be 1
            $script:batches[0][0].Headers['If-Match'] | Should -Be '*'
            $script:batches[1].Path | Should -Be @("zfs_products($product1)", "zfs_products($product2)")
            $script:batches[5].Path | Should -Be @("zfs_products($product2)")
        }

        It 'should not set the state of a record that already has it' {
            $script:inTarget[$product1] = @{ zfs_productid = $product1; statecode = 0; statuscode = 1 }
            $script:batches.Clear()

            $null = Invoke-Import

            $script:batches[4].Path | Should -Be @("zfs_products($product2)")
        }

        It 'should add only the associations that the environment does not have, once each' {
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'GET' -and $All -and $Path -eq "zfs_products($product1)/zfs_product_zfs_tag?`$select=zfs_tagid" }
            $associations = $script:batches[5]
            $associations.Count | Should -Be 1
            $associations[0].Method | Should -Be 'POST'
            $associations[0].Path | Should -Be "zfs_products($product1)/zfs_product_zfs_tag/`$ref"
            $associations[0].Body['@odata.id'] | Should -Be "$url/api/data/v9.2/zfs_tags($tag2)"
        }

        It 'should return the order and a change for each table and relationship' {
            $result.Order | Should -Be @('zfs_product', 'zfm_productmatch', 'zfs_tag')
            $result.Changes.Target | Should -Be @(
                "table 'zfs_product' in the environment 'contoso-test'"
                "table 'zfm_productmatch' in the environment 'contoso-test'"
                "table 'zfs_tag' in the environment 'contoso-test'"
                "relationship 'zfs_product_zfs_tag' in the environment 'contoso-test'"
            )
            $result.Changes.Description | Should -Be @('2 records: 1 new, 1 overwritten', '1 records: 1 new, 0 overwritten', '2 records: 1 new, 1 overwritten', '1 associations')
            $result.Changes.Action | Should -Be @('Overwrite', 'Create', 'Overwrite', 'Create')
            $result.Changes.Status | Should -Be @('Changed', 'Changed', 'Changed', 'Changed')
        }
    }

    It 'should not send the bypass headers with RunCustomLogic' {
        $null = Invoke-Import -Options @{ AllowDestructive = $true; RunCustomLogic = $true }

        $script:batches[0][0].Headers.Count | Should -Be 0
        $script:batches[3][0].Headers.Keys | Should -Be @('If-Match')
    }

    It 'should not read the associations of a record that the restore would create' {
        $data = New-Data
        $data.ManyToMany.zfs_product_zfs_tag = @(@{ zfs_productid = $product2; zfs_tagid = $tag1 })

        $result = Invoke-Import -Data $data -Options @{ AllowDestructive = $true; WhatIfMode = $true }

        Should -Invoke _invokeDataverseWebApi -Times 0
        $result.Changes[-1].Description | Should -Be '1 associations'
    }

    Context 'What-if mode' {

        It 'should report the changes, without writing anything' {
            $result = Invoke-Import -Options @{ AllowDestructive = $true; WhatIfMode = $true }

            Should -Invoke _invokeDataverseBatch -Times 0
            $result.Changes.Status | Should -Be @('WouldChange', 'WouldChange', 'WouldChange', 'WouldChange')
            $result.Changes[0].Description | Should -Be '2 records: 1 new, 1 overwritten'
        }

        It 'should warn, and report the changes as stopping a real run, without AllowDestructive' {
            $result = Invoke-Import -Options @{ WhatIfMode = $true }

            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "The deployment can't restore table data*A real run would stop here." }
            Should -Invoke _invokeDataverseBatch -Times 0
            $result.Changes.Status | Should -Be @('WouldStop', 'WouldStop', 'WouldStop', 'WouldStop')
        }
    }

    It 'should attach the changes that it made to the error when a later batch fails, with the table that it was restoring' {
        Mock _invokeDataverseBatch { if ($Requests[0].Path -like 'zfs_tags*') { throw 'The Dataverse Web API returned 400 for change 1.' } }

        $failure = $null
        try { Invoke-Import } catch { $failure = $_ }

        $failure.Exception.Message | Should -Be 'The Dataverse Web API returned 400 for change 1.'
        $changes = $failure.Exception.Data['PowerPlatformChanges']
        $changes.Target | Should -Be @("table 'zfs_product' in the environment 'contoso-test'", "table 'zfm_productmatch' in the environment 'contoso-test'", "table 'zfs_tag' in the environment 'contoso-test'")
        $changes[2].Description | Should -Be '2 records: 1 new, 1 overwritten, stopped by the error. The error says which batches Dataverse saved.'
        $changes.Status | Should -Be @('Changed', 'Changed', 'Changed')
    }

    It 'should add the step that it was running to the changes when a batch fails in the second pass' {
        Mock _invokeDataverseBatch { if ($Requests[0].Headers['If-Match']) { throw 'The Dataverse Web API returned 400 for change 1.' } }

        $failure = $null
        try { Invoke-Import } catch { $failure = $_ }

        $changes = $failure.Exception.Data['PowerPlatformChanges']
        $changes | Should -HaveCount 4
        $changes[3].Action | Should -Be 'Update'
        $changes[3].Target | Should -Be "table 'zfs_product' in the environment 'contoso-test'"
        $changes[3].Description | Should -Be 'the lookups of 1 records, stopped by the error. The error says which batches Dataverse saved.'
    }
}
