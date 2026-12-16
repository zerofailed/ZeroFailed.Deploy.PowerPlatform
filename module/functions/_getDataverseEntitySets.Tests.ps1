# <copyright file="_getDataverseEntitySets.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }
}

Describe '_getDataverseEntitySets' {

    It 'should return the entity set and primary key of each table that has an entity set, by logical name' {
        Mock _invokeDataverseWebApi {
            , @(
                @{ LogicalName = 'account'; EntitySetName = 'accounts'; PrimaryIdAttribute = 'accountid' }
                @{ LogicalName = 'zfs_product'; EntitySetName = 'zfs_products'; PrimaryIdAttribute = 'zfs_productid' }
                @{ LogicalName = 'internal'; EntitySetName = $null; PrimaryIdAttribute = 'internalid' }
            )
        }

        $sets = _getDataverseEntitySets -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com'

        $sets['account'].EntitySetName | Should -Be 'accounts'
        $sets['account'].PrimaryIdAttribute | Should -Be 'accountid'
        $sets['zfs_product'].EntitySetName | Should -Be 'zfs_products'
        $sets.ContainsKey('internal') | Should -BeFalse
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'GET' -and $All -and $Path -eq 'EntityDefinitions?$select=LogicalName,EntitySetName,PrimaryIdAttribute' }
    }
}
