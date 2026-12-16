# <copyright file="Get-DataverseTableLoadOrder.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _getDataverseTableMetadata { param ($EnvironmentUrl, $LogicalName) }

    $url = 'https://contoso-test.crm11.dynamics.com'

    # Invented tables: each lookup lists the tables that it can refer to. A lookup named in -Required is SystemRequired.
    function Set-Tables {
        param ([hashtable] $Lookups, [string[]] $Required = @(), [hashtable] $ManyToMany = @{}, [string[]] $CreateOnly = @(), [string[]] $UpdateOnly = @())
        $script:metadata = @{}
        foreach ($table in $Lookups.Keys) {
            $tableLookups = @{}
            foreach ($lookupName in $Lookups[$table].Keys) {
                $targets = @{}
                foreach ($target in $Lookups[$table][$lookupName]) { $targets[$target] = "${lookupName}_$target" }
                $key = "$table.$lookupName"
                $tableLookups[$lookupName] = @{ Targets = $targets; Required = $Required -contains $key; CanCreate = $UpdateOnly -notcontains $key; CanUpdate = $CreateOnly -notcontains $key }
            }
            $script:metadata[$table] = @{
                LogicalName = $table
                EntitySetName = "${table}s"
                Lookups = $tableLookups
                ManyToMany = @($ManyToMany[$table] | Where-Object { $_ })
            }
        }
    }

    function Get-Order {
        param ([string[]] $Tables)
        Get-DataverseTableLoadOrder -EnvironmentUrl $url -Tables $Tables
    }
}

Describe 'Get-DataverseTableLoadOrder' {

    BeforeEach {
        Mock _getDataverseTableMetadata { $script:metadata[$LogicalName] }
    }

    It 'should read the metadata of each table once, ignoring case and spaces' {
        Set-Tables @{ zfs_product = @{} }

        $plan = Get-Order 'zfs_product', ' ZFS_Product'

        $plan.Order | Should -Be @('zfs_product')
        Should -Invoke _getDataverseTableMetadata -Times 1 -ParameterFilter { $EnvironmentUrl -eq $url -and $LogicalName -eq 'zfs_product' }
    }

    It 'should throw for a name that is not a logical name' {
        { Get-Order 'Product (Matching)' } |
            Should -Throw "'Product (Matching)' isn't the logical name of a table. A logical name has lowercase letters, digits and underscores, such as 'zfs_product'."
    }

    It 'should load a table after the tables that its lookups refer to' {
        Set-Tables @{
            zfs_productmatching = @{ zfs_productid = @('zfs_product') }
            zfs_product = @{ transactioncurrencyid = @('transactioncurrency') }
        }

        $plan = Get-Order 'zfs_productmatching', 'zfs_product'

        $plan.Order | Should -Be @('zfs_product', 'zfs_productmatching')
        @($plan.Tables.Keys) | Should -Be @('zfs_product', 'zfs_productmatching')
        $plan.Tables['zfs_productmatching'].Lookups['zfs_productid'].Deferred | Should -BeFalse
        $plan.Tables['zfs_product'].Lookups['transactioncurrencyid'].Deferred | Should -BeFalse
        $plan.Tables['zfs_product'].Lookups['transactioncurrencyid'].ContainsKey('MustBeSetOnCreate') | Should -BeFalse
    }

    It 'should keep the order of the list for tables that could load in either order' {
        Set-Tables @{ c = @{}; a = @{}; b = @{ x = @('c') } }

        (Get-Order 'b', 'a', 'c').Order | Should -Be @('a', 'c', 'b')
    }

    It 'should set a lookup from a table to itself in the second pass' {
        Set-Tables @{ zfs_product = @{ zfs_parentproductid = @('zfs_product') } }

        $plan = Get-Order 'zfs_product'

        $plan.Order | Should -Be @('zfs_product')
        $plan.Tables['zfs_product'].Lookups['zfs_parentproductid'].Deferred | Should -BeTrue
    }

    It 'should throw for a lookup from a table to itself that Dataverse requires' {
        Set-Tables @{ zfs_product = @{ zfs_parentproductid = @('zfs_product') } } -Required 'zfs_product.zfs_parentproductid'

        { Get-Order 'zfs_product' } |
            Should -Throw "The lookup 'zfs_parentproductid' of the table 'zfs_product' refers to the same table, and must be set when a record is created, because Dataverse requires it or can't update it. So the restore can't create the records in any order."
    }

    It 'should throw for a lookup from a table to itself that Dataverse can only set on create' {
        Set-Tables @{ zfs_product = @{ zfs_parentproductid = @('zfs_product') } } -CreateOnly 'zfs_product.zfs_parentproductid'

        { Get-Order 'zfs_product' } | Should -Throw "The lookup 'zfs_parentproductid' of the table 'zfs_product' refers to the same table, and must be set when a record is created*"
    }

    It 'should set a lookup that Dataverse can only update in the second pass, and not wait for its table' {
        Set-Tables @{ a = @{ x = @('b') }; b = @{} } -UpdateOnly 'a.x'

        $plan = Get-Order 'a', 'b'

        $plan.Order | Should -Be @('a', 'b')
        $plan.Tables['a'].Lookups['x'].Deferred | Should -BeTrue
    }

    It 'should break a cycle between two tables by moving one lookup to the second pass' {
        Set-Tables @{
            zfs_product = @{ zfm_productmatchid = @('zfm_productmatch') }
            zfm_productmatch = @{ zfs_productid = @('zfs_product') }
        }

        $plan = Get-Order 'zfs_product', 'zfm_productmatch'

        $plan.Order | Should -Be @('zfs_product', 'zfm_productmatch')
        $plan.Tables['zfs_product'].Lookups['zfm_productmatchid'].Deferred | Should -BeTrue
        $plan.Tables['zfm_productmatch'].Lookups['zfs_productid'].Deferred | Should -BeFalse
    }

    It 'should not move a lookup that Dataverse requires, when another lookup can break the cycle' {
        Set-Tables @{
            zfs_product = @{ zfm_productmatchid = @('zfm_productmatch') }
            zfm_productmatch = @{ zfs_productid = @('zfs_product') }
        } -Required 'zfs_product.zfm_productmatchid'

        $plan = Get-Order 'zfs_product', 'zfm_productmatch'

        $plan.Order | Should -Be @('zfm_productmatch', 'zfs_product')
        $plan.Tables['zfm_productmatch'].Lookups['zfs_productid'].Deferred | Should -BeTrue
        $plan.Tables['zfs_product'].Lookups['zfm_productmatchid'].Deferred | Should -BeFalse
    }

    It 'should throw, naming only the tables on the cycle, when every lookup that could break it must be set on create' {
        # d waits for the cycle, but isn't on it
        Set-Tables @{ d = @{ x = @('a') }; a = @{ b = @('b') }; b = @{ a = @('a') }; c = @{} } -Required 'a.b' -CreateOnly 'b.a'

        { Get-Order 'd', 'a', 'b', 'c' } |
            Should -Throw "The lookups between the tables 'a', 'b' form one or more cycles. Each lookup that could break them must be set when a record is created, because Dataverse requires it or can't update it. So the restore can't create the records in any order."
    }

    It 'should not move a lookup of a table that only waits for a cycle' {
        # d waits for a once, and a and b wait for each other twice, so d has the fewest lookups but isn't on the cycle
        Set-Tables @{ d = @{ x = @('a') }; a = @{ p = @('b'); q = @('b') }; b = @{ r = @('a'); s = @('a') } }

        $plan = Get-Order 'd', 'a', 'b'

        $plan.Tables['d'].Lookups['x'].Deferred | Should -BeFalse
        $plan.Order | Should -Be @('a', 'd', 'b')
        @($plan.Tables.Values | ForEach-Object { $_.Lookups.Values } | Where-Object Deferred) | Should -HaveCount 2
    }

    It 'should move the lookups of the table that the most other tables wait for, rather than the first in the list' {
        # c waits for a, and a and b wait for each other. Loading a first moves one lookup, and lets b and c load.
        Set-Tables @{ c = @{ x = @('a') }; a = @{ y = @('b') }; b = @{ z = @('a') } }

        $plan = Get-Order 'c', 'b', 'a'

        $plan.Order | Should -Be @('a', 'c', 'b')
        @($plan.Tables.Values | ForEach-Object { $_.Lookups.Values } | Where-Object Deferred) | Should -HaveCount 1
        $plan.Tables['a'].Lookups['y'].Deferred | Should -BeTrue
    }

    It 'should move the fewest lookups' {
        # a waits for b twice, and b waits for a once, so loading b first moves one lookup
        Set-Tables @{ a = @{ p = @('b'); q = @('b') }; b = @{ r = @('a') } }

        $plan = Get-Order 'a', 'b'

        $plan.Order | Should -Be @('b', 'a')
        $plan.Tables['b'].Lookups['r'].Deferred | Should -BeTrue
    }

    It 'should wait for every table in the list that a lookup with several targets can refer to' {
        Set-Tables @{ zfs_note = @{ regardingid = @('zfs_product', 'zfs_supplier', 'account') }; zfs_supplier = @{}; zfs_product = @{} }

        (Get-Order 'zfs_note', 'zfs_supplier', 'zfs_product').Order | Should -Be @('zfs_supplier', 'zfs_product', 'zfs_note')
    }

    It 'should list each many-to-many relationship between tables in the list once' {
        $relationship = @{ SchemaName = 'zfs_product_zfs_tag'; Entity1 = 'zfs_product'; Entity2 = 'zfs_tag' }
        $toUsers = @{ SchemaName = 'zfs_product_systemuser'; Entity1 = 'zfs_product'; Entity2 = 'systemuser' }
        Set-Tables @{ zfs_product = @{}; zfs_tag = @{} } -ManyToMany @{ zfs_product = @($relationship, $toUsers); zfs_tag = @($relationship) }

        $plan = Get-Order 'zfs_product', 'zfs_tag'

        $plan.ManyToMany | Should -HaveCount 1
        $plan.ManyToMany[0].SchemaName | Should -Be 'zfs_product_zfs_tag'
    }
}
