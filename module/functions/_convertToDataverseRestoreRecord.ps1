# <copyright file="_convertToDataverseRestoreRecord.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _convertToDataverseRestoreRecord {
    <#
    .SYNOPSIS
        Turns a record, as the Dataverse Web API returns it, into the bodies of the requests that restore it.
    .DESCRIPTION
        The record has its columns by logical name, and each lookup as '_<column>_value', with the logical name of the table that it refers to in the annotation '_<column>_value@Microsoft.Dynamics.CRM.lookuplogicalname'. Other annotations, such as formatted values, are ignored.

        Returns a hashtable with these keys:

        - Id: the record's ID, in lowercase.
        - Body: the body of the first pass, which creates or updates the record. It has the columns that the restore can write, the lookups that don't wait for the second pass, and the owner.
        - Deferred: the body of the second pass, with the lookups that wait for it, or an empty hashtable.
        - State: a hashtable with statecode and statuscode, to set after the second pass, or $null.
        - References: the records that the lookups refer to, each a hashtable with Table and Id (in lowercase), so that the restore can check that they exist.

        Lookups use the navigation property for the table that they refer to, as '<property>@odata.bind' with '/<entity set>(<id>)'. An empty lookup clears the lookup of a record that exists, and is left out for a new record. Dataverse can't update some lookups, so the function leaves them out of a record that exists, and out of the second pass. The restore can't set the owning business unit, user or team, or columns such as 'createdby', so the function leaves them out. It also leaves out file and image columns, and the other virtual columns, except multi-select choice columns.

        For a new record, 'createdon' becomes 'overriddencreatedon', which Dataverse accepts only when it creates a record. An active new record gets its statuscode in the first pass. The state of any other record is set after the second pass, because Dataverse creates records active.
    .PARAMETER Record
        The record, as the Dataverse Web API returns it.
    .PARAMETER Table
        The table's metadata from Get-DataverseTableLoadOrder.
    .PARAMETER Exists
        The record exists in the target environment.
    .PARAMETER Owner
        The record's owner in the target, a hashtable with Type and Id, or $null to leave the owner out.
    .PARAMETER EntitySetNames
        The entity set of each table, by logical name.
    .EXAMPLE
        _convertToDataverseRestoreRecord -Record $record -Table $plan.Tables['zfs_product'] -Owner $owner -EntitySetNames $sets

        Returns the request bodies that restore the product.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Record,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Table,

        [Parameter()]
        [switch] $Exists,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Owner,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $EntitySetNames
    )

    $tableName = $Table.LogicalName
    $primaryId = $Table.PrimaryIdAttribute
    $id = "$($Record[$primaryId])".ToLowerInvariant()
    $body = [ordered]@{}
    $deferred = [ordered]@{}
    $state = $null
    $references = [System.Collections.Generic.List[hashtable]]::new()
    $guid = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z'
    # Columns that the restore handles on its own, or can't copy
    $skipTypes = @('Lookup', 'Customer', 'Owner', 'PartyList', 'Virtual', 'EntityName', 'Uniqueidentifier', 'CalendarRules', 'ManagedProperty')
    $handled = @($primaryId, 'statecode', 'statuscode', 'createdon', 'overriddencreatedon') + @($Table.FileColumns)

    foreach ($key in @($Record.Keys | Sort-Object)) {
        if ($key -like '*@*') {
            continue
        }
        $value = $Record[$key]

        if ($key -match '^_(.+)_value$') {
            $column = $Matches[1]
            $lookup = $Table.Lookups[$column]
            if (!$lookup) {
                # The owner, and columns that the restore can't write, such as 'createdby'
                continue
            }
            $target = "$($Record["$key@Microsoft.Dynamics.CRM.lookuplogicalname"])"
            if (!$target -and $lookup.Targets.Count -eq 1) {
                $target = @($lookup.Targets.Keys)[0]
            }
            if (!$target -and $null -eq $value) {
                # Any of the navigation properties clears the lookup
                $target = @($lookup.Targets.Keys | Sort-Object)[0]
            }
            if (!$target) {
                throw "The record $id of the table '$tableName' has a value for the lookup '$column', but not the table that it refers to. Export the data with the 'Microsoft.Dynamics.CRM.lookuplogicalname' annotations."
            }
            if (!$lookup.Targets.ContainsKey($target)) {
                throw "The record $id of the table '$tableName' refers to the table '$target' in the lookup '$column', which can only refer to $((@($lookup.Targets.Keys | Sort-Object) | ForEach-Object { "'$_'" }) -join ', ')."
            }
            if (($lookup.Deferred -or $Exists) -and !$lookup.CanUpdate) {
                # Dataverse sets this lookup only when it creates the record
                continue
            }
            $property = $lookup.Targets[$target]
            $destination = $lookup.Deferred ? $deferred : $body
            if ($null -eq $value) {
                if ($Exists) {
                    $destination[$property] = $null
                }
                continue
            }
            if ("$value" -notmatch $guid) {
                throw "The record $id of the table '$tableName' has '$value' in the lookup '$column', which isn't the ID of a record. It must be a GUID."
            }
            $set = $EntitySetNames[$target]
            if (!$set) {
                throw "The environment has no entity set for the table '$target', which the lookup '$column' of the table '$tableName' refers to."
            }
            $destination["$property@odata.bind"] = "/$set($("$value".ToLowerInvariant()))"
            $references.Add(@{ Table = $target; Id = "$value".ToLowerInvariant() })
            continue
        }

        $column = $Table.Columns[$key]
        $multiSelect = $column -and $column.Type -eq 'Virtual' -and $column.TypeName -eq 'MultiSelectPicklistType'
        if (!$column -or $handled -contains $key -or ($column.Type -in $skipTypes -and !$multiSelect)) {
            continue
        }
        if (($Exists -and $column.ValidForUpdate) -or (!$Exists -and $column.ValidForCreate)) {
            $body[$key] = $value
        }
    }

    $overridden = $Table.Columns['overriddencreatedon']
    if (!$Exists -and $null -ne $Record['createdon'] -and $overridden -and $overridden.ValidForCreate) {
        $body['overriddencreatedon'] = $Record['createdon']
    }

    if ($Owner) {
        $ownerSet = $Owner.Type -eq 'team' ? 'teams' : 'systemusers'
        $body['ownerid@odata.bind'] = "/$ownerSet($($Owner.Id))"
    }

    if (@($Record.Keys) -contains 'statecode' -and $null -ne $Record['statecode']) {
        if (!$Exists -and "$($Record['statecode'])" -eq '0') {
            # Dataverse creates the record active, so an active status can go in the first pass
            if ($null -ne $Record['statuscode']) {
                $body['statuscode'] = $Record['statuscode']
            }
        }
        else {
            $state = [ordered]@{ statecode = $Record['statecode'] }
            if ($null -ne $Record['statuscode']) {
                $state['statuscode'] = $Record['statuscode']
            }
        }
    }

    @{ Id = $id; Body = $body; Deferred = $deferred; State = $state; References = $references.ToArray() }
}
