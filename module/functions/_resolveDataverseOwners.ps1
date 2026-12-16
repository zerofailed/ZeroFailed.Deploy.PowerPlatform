# <copyright file="_resolveDataverseOwners.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _resolveDataverseOwners {
    <#
    .SYNOPSIS
        Works out who owns each restored record in the target environment, from the owners in the data, an owner map and a default owner.
    .DESCRIPTION
        For each owner in the data, the function uses the owner map first, if it has the owner's ID. The mapped owner is the same kind as the original: a user maps to a user, and a team to a team. Then it checks, through the Dataverse Web API, which of the owners exist in the target environment. A disabled user and an access team don't count, because Dataverse can't give records to them.

        An owner that doesn't exist is replaced by the default owner, a user. An owner that the map changes must exist, so the function throws an error for a mistake in the map. Without a default owner, the function throws an error that lists the missing owners, so the restore stops before it writes anything. The function also throws when the default owner doesn't exist, or is disabled.

        Returns a hashtable that maps each owner in the data, as '<kind>:<id>' in lowercase, onto a hashtable with Type ('systemuser' or 'team') and Id.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER Owners
        The owners in the data, each a hashtable with Type ('systemuser' or 'team') and Id.
    .PARAMETER OwnerMap
        Maps the ID of an owner in the data onto the ID of an owner in the target environment.
    .PARAMETER DefaultOwnerId
        The ID of the user that owns the records whose owners don't exist in the target environment.
    .PARAMETER Place
        The environment, as messages name it.
    .EXAMPLE
        _resolveDataverseOwners -EnvironmentUrl $url -Owners @(@{ Type = 'systemuser'; Id = $id }) -OwnerMap @{} -DefaultOwnerId $defaultId -Place "the environment 'contoso-test'"

        Returns the owner to use for each owner in the data.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Owners,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $OwnerMap,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $DefaultOwnerId,

        [Parameter(Mandatory)]
        [string] $Place
    )

    $guid = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z'
    $sets = @{
        systemuser = @{ EntitySetName = 'systemusers'; PrimaryIdAttribute = 'systemuserid'; Filter = 'isdisabled eq false' }
        team = @{ EntitySetName = 'teams'; PrimaryIdAttribute = 'teamid'; Filter = 'teamtype ne 1' }
    }

    # The owner map's IDs ignore case
    $map = @{}
    if ($OwnerMap) {
        foreach ($key in $OwnerMap.Keys) {
            $to = "$($OwnerMap[$key])".Trim()
            if ($to -notmatch $guid) {
                throw "The owner map maps '$key' onto '$to', which isn't the ID of a user or team. Each value must be a GUID."
            }
            $map["$key".Trim().ToLowerInvariant()] = $to.ToLowerInvariant()
        }
    }

    # The owners to use before the check, by the owner in the data
    $wanted = @{}
    foreach ($owner in $Owners) {
        $type = "$($owner.Type)"
        if (!$sets.ContainsKey($type)) {
            throw "A record in the data is owned by a '$type', but Dataverse records can only be owned by a user ('systemuser') or a team."
        }
        $id = "$($owner.Id)".ToLowerInvariant()
        if ($id -notmatch $guid) {
            throw "A record in the data has the owner '$($owner.Id)', which isn't the ID of a user or team. Each owner ID must be a GUID."
        }
        $wanted["${type}:$id"] = @{ Type = $type; Id = $map.ContainsKey($id) ? $map[$id] : $id }
    }

    $existing = @{}
    foreach ($type in $sets.Keys) {
        $ids = @($wanted.Values | Where-Object { $_.Type -eq $type } | ForEach-Object { $_.Id })
        if ($ids.Count -gt 0) {
            $set = $sets[$type]
            $existing[$type] = _findDataverseRecords -EnvironmentUrl $EnvironmentUrl -EntitySetName $set.EntitySetName -PrimaryIdAttribute $set.PrimaryIdAttribute -Ids $ids -Filter $set.Filter
        }
    }

    $missing = @($wanted.Keys | Sort-Object | Where-Object { !$existing[$wanted[$_].Type].Contains($wanted[$_].Id) })
    if ($missing.Count -eq 0) {
        return $wanted
    }

    # A mapped owner that doesn't exist is a mistake in the map, so the default owner doesn't replace it
    $badMappings = @($missing | ForEach-Object { $_.Split(':')[1] } | Where-Object { $map.ContainsKey($_) } | Sort-Object -Unique)
    if ($badMappings.Count -gt 0) {
        $list = ($badMappings | ForEach-Object { "'$_' onto '$($map[$_])'" }) -join ', '
        throw "The owner map maps owners onto IDs that aren't enabled users, or teams that can own records, in ${Place}: $list. Correct the owner map."
    }

    $DefaultOwnerId = "$DefaultOwnerId".Trim().ToLowerInvariant()
    if (!$DefaultOwnerId) {
        $list = ($missing | Select-Object -First 10 | ForEach-Object { "$($wanted[$_].Type) $($wanted[$_].Id)" }) -join ', '
        $more = $missing.Count -gt 10 ? ", and $($missing.Count - 10) more" : ''
        throw "These owners of the records aren't enabled users, or teams that can own records, in $Place, so the restore can't give them the records: $list$more. Map them onto owners in the target, or give a default owner."
    }
    if ($DefaultOwnerId -notmatch $guid) {
        throw "The default owner '$DefaultOwnerId' isn't the ID of a user. It must be a GUID."
    }
    $defaultFound = _findDataverseRecords -EnvironmentUrl $EnvironmentUrl -EntitySetName 'systemusers' -PrimaryIdAttribute 'systemuserid' -Ids @($DefaultOwnerId) -Filter 'isdisabled eq false'
    if (!$defaultFound.Contains($DefaultOwnerId)) {
        throw "The default owner '$DefaultOwnerId' isn't an enabled user in $Place."
    }
    foreach ($key in $missing) {
        Write-Verbose "The owner $key doesn't exist in $Place, so its records go to the default owner."
        $wanted[$key] = @{ Type = 'systemuser'; Id = $DefaultOwnerId }
    }
    $wanted
}
