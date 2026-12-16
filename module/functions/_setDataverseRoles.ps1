# <copyright file="_setDataverseRoles.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _setDataverseRoles {
    <#
    .SYNOPSIS
        Adds and removes the security roles of a team or user, as _getDataverseRoleChanges worked them out, and records each change.
    .DESCRIPTION
        Adds each role in the plan's ToAdd, as an ordinary change, then removes each role in ToRemove, with the mode that _getDataverseRoleChanges gave it. Each change goes into -Changes as it's made, so that the caller still has it when a later change fails.

        Without -RecordId, the team or user doesn't exist yet, in what-if mode, so the function only records the changes.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER EntitySet
        The Web API entity set of the team or user: 'teams' or 'systemusers'.
    .PARAMETER RecordId
        The ID of the team or user.
    .PARAMETER Relationship
        The relationship between the team or user and its roles: 'teamroles_association' or 'systemuserroles_association'.
    .PARAMETER Plan
        The object that _getDataverseRoleChanges returned.
    .PARAMETER Owner
        The team or user, as messages name it, such as "the team 'Makers'".
    .PARAMETER Place
        The environment, as messages name it.
    .PARAMETER Target
        The target of each change record.
    .PARAMETER Changes
        The list that the change records go into.
    .PARAMETER Environment
        The 'ppEnvironment' section of the configuration, for the safeguards.
    .PARAMETER WhatIfMode
        The run is in what-if mode.
    .EXAMPLE
        _setDataverseRoles -EnvironmentUrl $url -EntitySet teams -RecordId $teamId -Relationship teamroles_association -Plan $plan -Owner "the team 'Makers'" -Place "the environment 'contoso-test'" -Target $target -Changes $changes -Environment $environment -WhatIfMode $false

        Adds and removes the team's roles.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [ValidateSet('teams', 'systemusers')]
        [string] $EntitySet,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $RecordId,

        [Parameter(Mandatory)]
        [ValidateSet('teamroles_association', 'systemuserroles_association')]
        [string] $Relationship,

        [Parameter(Mandatory)]
        [psobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Owner,

        [Parameter(Mandatory)]
        [string] $Place,

        [Parameter(Mandatory)]
        [string] $Target,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]] $Changes,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter(Mandatory)]
        [bool] $WhatIfMode
    )

    $modeSettings = @{ Environment = $Environment; AllowDestructive = $false; WhatIfMode = $WhatIfMode }
    $environmentRoot = @($Plan.ToAdd).Count -gt 0 -and $RecordId ? (_getDataverseEnvironmentRoot -EnvironmentUrl $EnvironmentUrl) : $null
    foreach ($role in @($Plan.ToAdd)) {
        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "add the role '$($role.Name)' to $Owner in $Place" @modeSettings
        if ($mode -eq 'Apply') {
            $null = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method POST -Path "$EntitySet($RecordId)/$Relationship/`$ref" -Body @{ '@odata.id' = "$environmentRoot/api/data/v9.2/roles($($role.Id))" }
        }
        $Changes.Add((_newPowerPlatformChange -Action Update -Target $Target -Description "add the role '$($role.Name)'" -Mode $mode))
    }
    foreach ($role in @($Plan.ToRemove)) {
        if ($role.Mode -eq 'Apply') {
            $null = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method DELETE -Path "$EntitySet($RecordId)/$Relationship($($role.Id))/`$ref"
        }
        $Changes.Add((_newPowerPlatformChange -Action Update -Target $Target -Description "remove the role '$($role.Name)'" -Mode $role.Mode))
    }
}
