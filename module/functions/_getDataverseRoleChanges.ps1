# <copyright file="_getDataverseRoleChanges.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseRoleChanges {
    <#
    .SYNOPSIS
        Works out which security roles to add to a team or user, and which to remove, so that it has exactly the roles in the configuration.
    .DESCRIPTION
        Finds each role by its name in the business unit of the team or user, because each business unit has its own copy of a role. The names ignore case. A role that the business unit doesn't have stops a real run. In what-if mode, it gives a warning instead, because a solution that the run would import may add the role. It's then in ToAdd, without an ID.

        Each role to remove is checked against the safeguards straight away, as a destructive change, because removing a role takes access away. So a removal that the run can't make stops it before the caller changes anything. The mode of each removal is in its Mode.

        Returns an object with two properties, ToAdd and ToRemove. Each is a list of hashtables with Id and Name.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER BusinessUnitId
        The ID of the business unit of the team or user.
    .PARAMETER RoleNames
        The names of the roles in the configuration.
    .PARAMETER CurrentRoles
        The roles that the team or user has, as the Web API returns them, with 'roleid' and 'name'.
    .PARAMETER Owner
        The team or user, as messages name it, such as "the team 'Makers'".
    .PARAMETER Place
        The environment, as messages name it, such as "the environment 'contoso-test'".
    .PARAMETER Environment
        The 'ppEnvironment' section of the configuration, for the safeguards.
    .PARAMETER AllowDestructive
        Allow removing roles.
    .PARAMETER WhatIfMode
        The run is in what-if mode.
    .EXAMPLE
        $plan = _getDataverseRoleChanges -EnvironmentUrl $url -BusinessUnitId $unitId -RoleNames @('Basic User') -CurrentRoles @() -Owner "the team 'Makers'" -Place "the environment 'contoso-test'" -Environment $environment -AllowDestructive $false -WhatIfMode $false

        Returns the role 'Basic User' in ToAdd.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [string] $BusinessUnitId,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $RoleNames,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]] $CurrentRoles,

        [Parameter(Mandatory)]
        [string] $Owner,

        [Parameter(Mandatory)]
        [string] $Place,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter(Mandatory)]
        [bool] $AllowDestructive,

        [Parameter(Mandatory)]
        [bool] $WhatIfMode
    )

    $placeAtStart = $Place.Substring(0, 1).ToUpperInvariant() + $Place.Substring(1)
    $toAdd = [System.Collections.Generic.List[object]]::new()
    $toRemove = [System.Collections.Generic.List[object]]::new()
    $CurrentRoles = @($CurrentRoles | Where-Object { $_ -is [System.Collections.IDictionary] })

    # Each business unit has its own copy of each role, and a team or user can only have the roles of its business unit
    $available = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "roles?`$select=roleid,name&`$filter=_businessunitid_value eq $BusinessUnitId" -All
    $available = @($available | Where-Object { $_ -is [System.Collections.IDictionary] })
    $currentIds = @($CurrentRoles | ForEach-Object { "$($_['roleid'])" })
    $wantedIds = [System.Collections.Generic.List[string]]::new()
    foreach ($roleName in $RoleNames) {
        $candidates = @($available | Where-Object { "$($_['name'])" -eq $roleName })
        if ($candidates.Count -gt 1) {
            throw "$placeAtStart has $($candidates.Count) security roles named '$roleName' in the business unit of $Owner, so the deployment can't tell which one to give it."
        }
        if ($candidates.Count -eq 0) {
            $message = "$placeAtStart has no security role named '$roleName' in the business unit of $Owner. Check the name, and that a solution that the deployment imports adds the role."
            if (!$WhatIfMode) {
                throw $message
            }
            Write-Warning "$message A real run would stop here if the role still doesn't exist."
            $toAdd.Add(@{ Id = $null; Name = $roleName })
            continue
        }
        $roleId = "$($candidates[0]['roleid'])"
        $wantedIds.Add($roleId)
        if ($currentIds -notcontains $roleId) {
            $toAdd.Add(@{ Id = $roleId; Name = "$($candidates[0]['name'])" })
        }
    }

    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive; WhatIfMode = $WhatIfMode }
    foreach ($role in $CurrentRoles) {
        if ($wantedIds -notcontains "$($role['roleid'])") {
            # Removing a role takes access away
            $mode = _resolvePowerPlatformChangeMode -Kind Destructive -Operation "remove the role '$($role['name'])' from $Owner in $Place" @modeSettings
            $toRemove.Add(@{ Id = "$($role['roleid'])"; Name = "$($role['name'])"; Mode = $mode })
        }
    }

    [pscustomobject]@{ ToAdd = $toAdd.ToArray(); ToRemove = $toRemove.ToArray() }
}
