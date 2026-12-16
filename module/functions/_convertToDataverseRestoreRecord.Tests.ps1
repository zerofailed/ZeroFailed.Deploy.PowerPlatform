# <copyright file="_convertToDataverseRestoreRecord.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    $productId = '00000000-0000-0000-0000-0000000000c1'
    $matchId = '00000000-0000-0000-0000-0000000000c2'
    $accountId = '00000000-0000-0000-0000-0000000000c3'
    $currencyId = '00000000-0000-0000-0000-0000000000c4'
    $categoryId = '00000000-0000-0000-0000-0000000000c5'
    $sets = @{ zfm_productmatch = 'zfm_productmatchs'; account = 'accounts'; contact = 'contacts'; transactioncurrency = 'transactioncurrencies'; zfs_category = 'zfs_categories' }

    function New-Column { param ([string] $Type = 'String', [bool] $Create = $true, [bool] $Update = $true, [string] $TypeName) @{ Type = $Type; TypeName = $TypeName ? $TypeName : "${Type}Type"; ValidForCreate = $Create; ValidForUpdate = $Update } }

    $table = @{
        LogicalName = 'zfs_product'
        PrimaryIdAttribute = 'zfs_productid'
        FileColumns = @('zfs_photo')
        Columns = @{
            zfs_productid = New-Column Uniqueidentifier -Update $false
            zfs_name = New-Column
            zfs_price = New-Column Money
            zfs_code = New-Column -Update $false
            zfs_preferredmatchid = New-Column Lookup
            zfs_supplierid = New-Column Customer
            transactioncurrencyid = New-Column Lookup
            ownerid = New-Column Owner
            owneridtype = New-Column EntityName
            createdby = New-Column Lookup -Create $false -Update $false
            createdon = New-Column DateTime -Create $false -Update $false
            overriddencreatedon = New-Column DateTime -Update $false
            versionnumber = New-Column BigInt -Create $false -Update $false
            statecode = New-Column State
            statuscode = New-Column Status
            zfs_photo = New-Column Virtual -TypeName ImageType
            zfs_regions = New-Column Virtual -TypeName MultiSelectPicklistType
            zfs_searchtext = New-Column Virtual
            zfs_categoryid = New-Column Lookup -Update $false
        }
        Lookups = @{
            zfs_preferredmatchid = @{ Targets = @{ zfm_productmatch = 'zfs_PreferredMatchId' }; Deferred = $true; CanCreate = $true; CanUpdate = $true }
            zfs_supplierid = @{ Targets = @{ account = 'zfs_SupplierId_account'; contact = 'zfs_SupplierId_contact' }; Deferred = $false; CanCreate = $true; CanUpdate = $true }
            transactioncurrencyid = @{ Targets = @{ transactioncurrency = 'TransactionCurrencyId' }; Deferred = $false; CanCreate = $true; CanUpdate = $true }
            zfs_categoryid = @{ Targets = @{ zfs_category = 'zfs_CategoryId' }; Deferred = $false; CanCreate = $true; CanUpdate = $false }
        }
    }

    function New-Record {
        param ([hashtable] $Settings = @{})
        $record = [System.Collections.Generic.Dictionary[string, object]]::new()
        $values = @{
            zfs_productid = $productId.ToUpperInvariant()
            zfs_name = 'Widget'
            'zfs_name@OData.Community.Display.V1.FormattedValue' = 'Widget'
            zfs_price = 9.5
            zfs_code = 'W-1'
            _zfs_preferredmatchid_value = $matchId
            '_zfs_preferredmatchid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = 'zfm_productmatch'
            _zfs_supplierid_value = $accountId
            '_zfs_supplierid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = 'account'
            _ownerid_value = '00000000-0000-0000-0000-0000000000a1'
            _createdby_value = '00000000-0000-0000-0000-0000000000a1'
            createdon = '2026-01-02T03:04:05Z'
            versionnumber = 1234
            statecode = 0
            statuscode = 1
            zfs_photo = 'abc'
            zfs_regions = '1,3'
            zfs_searchtext = 'widget'
            _zfs_categoryid_value = $categoryId
        }
        foreach ($key in $Settings.Keys) { $values[$key] = $Settings[$key] }
        foreach ($key in $values.Keys) { $record[$key] = $values[$key] }
        $record
    }

    function Convert-Record {
        param ($Record = (New-Record), [switch] $Exists, $Owner)
        _convertToDataverseRestoreRecord -Record $Record -Table $table -Exists:$Exists -Owner $Owner -EntitySetNames $sets
    }
}

Describe '_convertToDataverseRestoreRecord' {

    Context 'A new record' {

        BeforeAll {
            $result = Convert-Record -Owner @{ Type = 'team'; Id = 'team-1' }
        }

        It 'should return the ID in lowercase' {
            $result.Id | Should -Be $productId
        }

        It 'should put the columns that Dataverse can set on create in the first pass, and leave out annotations and columns that it handles on its own' {
            @($result.Body.Keys | Sort-Object) | Should -Be @('overriddencreatedon', 'ownerid@odata.bind', 'statuscode', 'zfs_CategoryId@odata.bind', 'zfs_code', 'zfs_name', 'zfs_price', 'zfs_regions', 'zfs_SupplierId_account@odata.bind')
            $result.Body['zfs_price'] | Should -Be 9.5
        }

        It 'should keep a multi-select choice column, and leave out the other virtual columns' {
            $result.Body['zfs_regions'] | Should -Be '1,3'
        }

        It 'should return the records that the lookups refer to' {
            @($result.References | ForEach-Object { "$($_.Table):$($_.Id)" } | Sort-Object) | Should -Be @("account:$accountId", "zfm_productmatch:$matchId", "zfs_category:$categoryId")
        }

        It 'should keep the creation date through overriddencreatedon' {
            $result.Body['overriddencreatedon'] | Should -Be '2026-01-02T03:04:05Z'
        }

        It 'should bind a lookup with the navigation property for the table that it refers to' {
            $result.Body['zfs_SupplierId_account@odata.bind'] | Should -Be "/accounts($accountId)"
        }

        It 'should put a lookup that waits for the second pass in Deferred' {
            @($result.Deferred.Keys) | Should -Be @('zfs_PreferredMatchId@odata.bind')
            $result.Deferred['zfs_PreferredMatchId@odata.bind'] | Should -Be "/zfm_productmatchs($matchId)"
        }

        It 'should set the owner' {
            $result.Body['ownerid@odata.bind'] | Should -Be '/teams(team-1)'
        }

        It 'should put the status of an active record in the first pass, with no state to set later' {
            $result.Body['statuscode'] | Should -Be 1
            $result.State | Should -BeNullOrEmpty
        }
    }

    Context 'A record that exists' {

        It 'should put only the columns and lookups that Dataverse can update in the first pass, and set the state later' {
            $result = Convert-Record -Exists

            @($result.Body.Keys | Sort-Object) | Should -Be @('zfs_name', 'zfs_price', 'zfs_regions', 'zfs_SupplierId_account@odata.bind')
            @($result.References | Where-Object Table -eq 'zfs_category') | Should -HaveCount 0
            $result.State.statecode | Should -Be 0
            $result.State.statuscode | Should -Be 1
        }

        It 'should clear an empty lookup, in the pass that it belongs to' {
            $record = New-Record @{ _zfs_supplierid_value = $null; '_zfs_supplierid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = $null; _zfs_preferredmatchid_value = $null }

            $result = Convert-Record -Record $record -Exists

            $result.Body.Contains('zfs_SupplierId_account') | Should -BeTrue
            $result.Body['zfs_SupplierId_account'] | Should -BeNullOrEmpty
            $result.Deferred.Contains('zfs_PreferredMatchId') | Should -BeTrue
        }
    }

    It 'should leave an empty lookup out of a new record' {
        $result = Convert-Record -Record (New-Record @{ _zfs_supplierid_value = $null; _zfs_preferredmatchid_value = $null })

        @($result.Body.Keys | Where-Object { $_ -like 'zfs_SupplierId*' }) | Should -HaveCount 0
        $result.Deferred.Count | Should -Be 0
    }

    It 'should set the state of an inactive new record after the second pass' {
        $result = Convert-Record -Record (New-Record @{ statecode = 1; statuscode = 2 })

        $result.Body.Contains('statuscode') | Should -BeFalse
        $result.State.statecode | Should -Be 1
        $result.State.statuscode | Should -Be 2
    }

    It 'should use the only table that a lookup can refer to when the annotation is missing' {
        $result = Convert-Record -Record (New-Record @{ _transactioncurrencyid_value = $currencyId })

        $result.Body['TransactionCurrencyId@odata.bind'] | Should -Be "/transactioncurrencies($currencyId)"
    }

    It 'should leave out a lookup that waits for the second pass when Dataverse cannot update it' {
        $table.Lookups['zfs_preferredmatchid'].CanUpdate = $false
        try {
            (Convert-Record).Deferred.Count | Should -Be 0
        }
        finally {
            $table.Lookups['zfs_preferredmatchid'].CanUpdate = $true
        }
    }

    It 'should throw when a lookup value is not a GUID' {
        { Convert-Record -Record (New-Record @{ _zfs_supplierid_value = "x') or (1 eq 1" }) } |
            Should -Throw "The record $productId of the table 'zfs_product' has 'x') or (1 eq 1' in the lookup 'zfs_supplierid', which isn't the ID of a record. It must be a GUID."
    }

    It 'should leave out the owner when there is none' {
        (Convert-Record).Body.Contains('ownerid@odata.bind') | Should -BeFalse
    }

    It 'should throw when a lookup that can refer to several tables has no annotation' {
        { Convert-Record -Record (New-Record @{ '_zfs_supplierid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = $null }) } |
            Should -Throw "The record $productId of the table 'zfs_product' has a value for the lookup 'zfs_supplierid', but not the table that it refers to. Export the data with the 'Microsoft.Dynamics.CRM.lookuplogicalname' annotations."
    }

    It 'should throw when a lookup refers to a table that it cannot' {
        { Convert-Record -Record (New-Record @{ '_zfs_supplierid_value@Microsoft.Dynamics.CRM.lookuplogicalname' = 'lead' }) } |
            Should -Throw "The record $productId of the table 'zfs_product' refers to the table 'lead' in the lookup 'zfs_supplierid', which can only refer to 'account', 'contact'."
    }

    It 'should throw when the environment has no entity set for the table' {
        { _convertToDataverseRestoreRecord -Record (New-Record) -Table $table -EntitySetNames @{ zfm_productmatch = 'x'; zfs_category = 'y' } } |
            Should -Throw "The environment has no entity set for the table 'account', which the lookup 'zfs_supplierid' of the table 'zfs_product' refers to."
    }
}
