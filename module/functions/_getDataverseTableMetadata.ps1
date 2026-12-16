# <copyright file="_getDataverseTableMetadata.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseTableMetadata {
    <#
    .SYNOPSIS
        Reads what a data restore needs to know about a Dataverse table: its entity set, its columns, its lookups and its many-to-many relationships.
    .DESCRIPTION
        Reads the table's definition through the Dataverse Web API, in one request. Throws when the environment has no table with the logical name.

        Returns a hashtable with these keys:

        - LogicalName, EntitySetName, PrimaryIdAttribute and OwnershipType, such as 'UserOwned' or 'OrganizationOwned'.
        - Columns: a hashtable of the columns by logical name, each with Type, TypeName, ValidForCreate, ValidForUpdate and RequiredLevel. TypeName tells apart the kinds of virtual column, such as 'MultiSelectPicklistType' for a multi-select choice column.
        - Lookups: a hashtable of the lookup columns that a restore can write, by logical name, each with Targets, Required, CanCreate and CanUpdate. Targets maps each table that the lookup can refer to onto the navigation property that sets it. The owner, the owning business unit, user and team, and columns that can't be written aren't in it.
        - FileColumns: the names of the file and image columns, which the restore can't copy yet.
        - ManyToMany: the table's many-to-many relationships, each with SchemaName, Entity1, Entity2, IntersectEntity, Entity1Attribute, Entity2Attribute and Entity1NavigationProperty.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER LogicalName
        The table's logical name, such as 'zfs_product'.
    .EXAMPLE
        _getDataverseTableMetadata -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -LogicalName 'zfs_product'

        Returns the metadata of the table 'zfs_product'.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [string] $LogicalName
    )

    if ($LogicalName -cnotmatch '^[a-z][a-z0-9_]*\z') {
        throw "'$LogicalName' isn't the logical name of a table. A logical name has lowercase letters, digits and underscores, such as 'zfs_product'."
    }

    $select = 'LogicalName,EntitySetName,PrimaryIdAttribute,OwnershipType'
    $expand = @(
        'Attributes($select=LogicalName,AttributeType,AttributeTypeName,IsValidForCreate,IsValidForUpdate,RequiredLevel)'
        'ManyToOneRelationships($select=ReferencingAttribute,ReferencedEntity,ReferencingEntityNavigationPropertyName)'
        'ManyToManyRelationships($select=SchemaName,Entity1LogicalName,Entity2LogicalName,IntersectEntityName,Entity1IntersectAttribute,Entity2IntersectAttribute,Entity1NavigationPropertyName)'
    ) -join ','
    $path = "EntityDefinitions?`$select=$select&`$filter=LogicalName eq '$LogicalName'&`$expand=$expand"
    $found = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path $path -All
    $definition = @($found | Where-Object { $_ -is [System.Collections.IDictionary] }) | Select-Object -First 1
    if (!$definition) {
        throw "The environment at $EnvironmentUrl has no table with the logical name '$LogicalName'. Check the name, and that the solutions that add the table are imported."
    }

    # Complex values, such as the required level, have their value in 'Value'
    $valueOf = { param ($Item) $Item -is [System.Collections.IDictionary] ? $Item['Value'] : $Item }

    $columns = @{}
    $fileColumns = [System.Collections.Generic.List[string]]::new()
    foreach ($attribute in @($definition['Attributes'] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
        $name = "$($attribute['LogicalName'])"
        $typeName = "$(& $valueOf $attribute['AttributeTypeName'])"
        $columns[$name] = @{
            Type = "$($attribute['AttributeType'])"
            TypeName = $typeName
            ValidForCreate = $attribute['IsValidForCreate'] -eq $true
            ValidForUpdate = $attribute['IsValidForUpdate'] -eq $true
            RequiredLevel = "$(& $valueOf $attribute['RequiredLevel'])"
        }
        if ($typeName -in 'FileType', 'ImageType') {
            $fileColumns.Add($name)
        }
    }

    $lookups = @{}
    foreach ($relationship in @($definition['ManyToOneRelationships'] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
        $name = "$($relationship['ReferencingAttribute'])"
        $column = $columns[$name]
        # The restore sets the owner on its own, and the owning business unit, user and team follow the owner. It can't write columns such as 'createdby'.
        if (!$column -or $column.Type -in 'Owner', 'PartyList' -or $name -in 'owningbusinessunit', 'owninguser', 'owningteam' -or (!$column.ValidForCreate -and !$column.ValidForUpdate)) {
            continue
        }
        if (!$lookups.ContainsKey($name)) {
            $lookups[$name] = @{ Targets = @{}; Required = $column.RequiredLevel -eq 'SystemRequired'; CanCreate = $column.ValidForCreate; CanUpdate = $column.ValidForUpdate }
        }
        $lookups[$name].Targets["$($relationship['ReferencedEntity'])"] = "$($relationship['ReferencingEntityNavigationPropertyName'])"
    }

    $manyToMany = @(
        foreach ($relationship in @($definition['ManyToManyRelationships'] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            @{
                SchemaName = "$($relationship['SchemaName'])"
                Entity1 = "$($relationship['Entity1LogicalName'])"
                Entity2 = "$($relationship['Entity2LogicalName'])"
                IntersectEntity = "$($relationship['IntersectEntityName'])"
                Entity1Attribute = "$($relationship['Entity1IntersectAttribute'])"
                Entity2Attribute = "$($relationship['Entity2IntersectAttribute'])"
                Entity1NavigationProperty = "$($relationship['Entity1NavigationPropertyName'])"
            }
        }
    )

    @{
        LogicalName = "$($definition['LogicalName'])"
        EntitySetName = "$($definition['EntitySetName'])"
        PrimaryIdAttribute = "$($definition['PrimaryIdAttribute'])"
        OwnershipType = "$(& $valueOf $definition['OwnershipType'])"
        Columns = $columns
        Lookups = $lookups
        FileColumns = $fileColumns.ToArray()
        ManyToMany = $manyToMany
    }
}
