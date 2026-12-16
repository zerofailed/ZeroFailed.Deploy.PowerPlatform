# <copyright file="_getDataverseTableMetadata.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'

    function New-Attribute {
        param ([string] $Name, [string] $Type = 'String', [bool] $Create = $true, [bool] $Update = $true, [string] $Required = 'None', [string] $TypeName)
        @{
            LogicalName = $Name; AttributeType = $Type; IsValidForCreate = $Create; IsValidForUpdate = $Update
            RequiredLevel = @{ Value = $Required; CanBeChanged = $true }
            AttributeTypeName = @{ Value = $TypeName ? $TypeName : "${Type}Type" }
        }
    }

    $definition = @{
        LogicalName = 'zfs_productmatching'
        EntitySetName = 'zfs_productmatchings'
        PrimaryIdAttribute = 'zfs_productmatchingid'
        OwnershipType = 'UserOwned'
        Attributes = @(
            New-Attribute 'zfs_productmatchingid' -Type Uniqueidentifier -Update $false
            New-Attribute 'zfs_name' -Required ApplicationRequired
            New-Attribute 'zfs_productid' -Type Lookup -Required SystemRequired
            New-Attribute 'zfs_relatedid' -Type Customer
            New-Attribute 'ownerid' -Type Owner
            New-Attribute 'createdby' -Type Lookup -Create $false -Update $false
            New-Attribute 'owningbusinessunit' -Type Lookup
            New-Attribute 'zfs_datasheet' -Type Virtual -TypeName FileType
            New-Attribute 'zfs_photo' -Type Virtual -TypeName ImageType
        )
        ManyToOneRelationships = @(
            @{ ReferencingAttribute = 'zfs_productid'; ReferencedEntity = 'zfs_product'; ReferencingEntityNavigationPropertyName = 'zfs_ProductId' }
            @{ ReferencingAttribute = 'zfs_relatedid'; ReferencedEntity = 'account'; ReferencingEntityNavigationPropertyName = 'zfs_RelatedId_account' }
            @{ ReferencingAttribute = 'zfs_relatedid'; ReferencedEntity = 'contact'; ReferencingEntityNavigationPropertyName = 'zfs_RelatedId_contact' }
            @{ ReferencingAttribute = 'ownerid'; ReferencedEntity = 'owner'; ReferencingEntityNavigationPropertyName = 'ownerid' }
            @{ ReferencingAttribute = 'createdby'; ReferencedEntity = 'systemuser'; ReferencingEntityNavigationPropertyName = 'createdby' }
            @{ ReferencingAttribute = 'owningbusinessunit'; ReferencedEntity = 'businessunit'; ReferencingEntityNavigationPropertyName = 'owningbusinessunit' }
        )
        ManyToManyRelationships = @(
            @{
                SchemaName = 'zfs_productmatching_zfs_tag'; Entity1LogicalName = 'zfs_productmatching'; Entity2LogicalName = 'zfs_tag'; IntersectEntityName = 'zfs_productmatching_zfs_tag'
                Entity1IntersectAttribute = 'zfs_productmatchingid'; Entity2IntersectAttribute = 'zfs_tagid'; Entity1NavigationPropertyName = 'zfs_productmatching_zfs_tag'
            }
        )
    }
}

Describe '_getDataverseTableMetadata' {

    It 'should read the definition, its columns and its relationships in one request' {
        Mock _invokeDataverseWebApi { , @($definition) }

        $null = _getDataverseTableMetadata -EnvironmentUrl $url -LogicalName 'zfs_productmatching'

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
            $Path -eq ("EntityDefinitions?`$select=LogicalName,EntitySetName,PrimaryIdAttribute,OwnershipType&`$filter=LogicalName eq 'zfs_productmatching'&`$expand=" +
                'Attributes($select=LogicalName,AttributeType,AttributeTypeName,IsValidForCreate,IsValidForUpdate,RequiredLevel),' +
                'ManyToOneRelationships($select=ReferencingAttribute,ReferencedEntity,ReferencingEntityNavigationPropertyName),' +
                'ManyToManyRelationships($select=SchemaName,Entity1LogicalName,Entity2LogicalName,IntersectEntityName,Entity1IntersectAttribute,Entity2IntersectAttribute,Entity1NavigationPropertyName)')
        }
    }

    Context 'A table that exists' {

        BeforeAll {
            Mock _invokeDataverseWebApi { , @($definition) }
            $result = _getDataverseTableMetadata -EnvironmentUrl $url -LogicalName 'zfs_productmatching'
        }

        It 'should return the names, and the ownership type' {
            $result.LogicalName | Should -Be 'zfs_productmatching'
            $result.EntitySetName | Should -Be 'zfs_productmatchings'
            $result.PrimaryIdAttribute | Should -Be 'zfs_productmatchingid'
            $result.OwnershipType | Should -Be 'UserOwned'
        }

        It 'should return each column, with whether a restore can write it and its required level' {
            $result.Columns.Count | Should -Be 9
            $result.Columns['zfs_productmatchingid'].ValidForCreate | Should -BeTrue
            $result.Columns['zfs_productmatchingid'].ValidForUpdate | Should -BeFalse
            $result.Columns['zfs_name'].RequiredLevel | Should -Be 'ApplicationRequired'
            $result.Columns['zfs_productid'].Type | Should -Be 'Lookup'
            $result.Columns['zfs_photo'].TypeName | Should -Be 'ImageType'
        }

        It 'should return the lookups that a restore can write, with the navigation property for each target' {
            @($result.Lookups.Keys | Sort-Object) | Should -Be @('zfs_productid', 'zfs_relatedid')
            $result.Lookups['zfs_productid'].Targets['zfs_product'] | Should -Be 'zfs_ProductId'
            $result.Lookups['zfs_productid'].Required | Should -BeTrue
            $result.Lookups['zfs_productid'].CanCreate | Should -BeTrue
            $result.Lookups['zfs_productid'].CanUpdate | Should -BeTrue
            $result.Lookups['zfs_relatedid'].Targets.Count | Should -Be 2
            $result.Lookups['zfs_relatedid'].Targets['contact'] | Should -Be 'zfs_RelatedId_contact'
            $result.Lookups['zfs_relatedid'].Required | Should -BeFalse
        }

        It 'should list the file and image columns' {
            $result.FileColumns | Should -Be @('zfs_datasheet', 'zfs_photo')
        }

        It 'should return the many-to-many relationships' {
            $result.ManyToMany | Should -HaveCount 1
            $result.ManyToMany[0].Entity2 | Should -Be 'zfs_tag'
            $result.ManyToMany[0].IntersectEntity | Should -Be 'zfs_productmatching_zfs_tag'
            $result.ManyToMany[0].Entity2Attribute | Should -Be 'zfs_tagid'
            $result.ManyToMany[0].Entity1NavigationProperty | Should -Be 'zfs_productmatching_zfs_tag'
        }
    }

    It 'should throw for a name that is not a logical name, without calling the Web API' {
        Mock _invokeDataverseWebApi {}

        { _getDataverseTableMetadata -EnvironmentUrl $url -LogicalName "zfs_x' or LogicalName eq 'account" } | Should -Throw "*isn't the logical name of a table*"
        { _getDataverseTableMetadata -EnvironmentUrl $url -LogicalName "zfs_product`n" } | Should -Throw "*isn't the logical name of a table*"
        Should -Invoke _invokeDataverseWebApi -Times 0
    }

    It 'should throw when the environment has no table with the name' {
        Mock _invokeDataverseWebApi { , @() }

        { _getDataverseTableMetadata -EnvironmentUrl $url -LogicalName 'zfs_missing' } |
            Should -Throw "The environment at $url has no table with the logical name 'zfs_missing'. Check the name, and that the solutions that add the table are imported."
    }
}
