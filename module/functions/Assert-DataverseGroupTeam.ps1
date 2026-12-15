# <copyright file="Assert-DataverseGroupTeam.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-DataverseGroupTeam {
    <#
    .SYNOPSIS
        Makes sure that a Dataverse group team exists for an Entra ID security group, with the name and security roles in the configuration.
    .DESCRIPTION
        A group team gives the members of an Entra ID security group access to a Dataverse environment, through the team's security roles. One group can have a team for each membership type: 'Members', 'Owners', 'Guests' and 'MembersAndGuests'. So the function finds the team by its group and membership type, through the Dataverse Web API. A team's membership type can't change after the team is created.

        When there's no team, the function creates one in the root business unit, with the name in the configuration. When the team's name differs, the function renames it. Both are ordinary changes.

        When the configuration gives 'roles', the team gets exactly those roles. The function finds each role by its name in the team's business unit, because each business unit has its own copy of a role. Adding a role is an ordinary change. Removing a role that the configuration doesn't list needs -AllowDestructive, because it takes access away from the group's members. When the configuration doesn't give 'roles', the function doesn't change the team's roles.

        When a change fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges'].

        A role that the environment doesn't have stops a real run. In what-if mode, it gives a warning instead, because a solution that the run would import may add the role.

        In what-if mode, the function doesn't change anything, and returns the changes that it would make. With -NewEnvironment, or without -GroupId, the environment or the group would be created, so the function reports the team and its roles as changes, without reading anything.

        Returns an object with these properties:

        - Name: the team's name.
        - Id: the team's ID, or nothing when the team would be created in what-if mode.
        - Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Web API. The identity needs the System Administrator role in the environment.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'. It can be empty with -NewEnvironment.
    .PARAMETER Team
        One item of 'dataverseTeams' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it. It has 'name', 'entraGroup' and 'membershipType', and can have 'roles'.
    .PARAMETER GroupId
        The object ID of the team's Entra ID security group. It can be empty in what-if mode, when the group would be created.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration. The function uses it for the safeguards and its messages.
    .PARAMETER NewEnvironment
        The deployment would create the environment, in what-if mode.
    .PARAMETER AllowDestructive
        Allow removing a role from the team. Pass the value of 'PowerPlatformAllowDestructive'.
    .PARAMETER WhatIfMode
        Don't change anything. Return the changes that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $team = @{ name = 'Makers'; entraGroup = 'Contoso test makers'; membershipType = 'Members'; roles = @('Environment Maker') }
        $result = Assert-DataverseGroupTeam -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Team $team -GroupId $groupId -Environment $DeploymentConfig.ppEnvironment
        $result.Changes
        ```

        Creates or renames the team 'Makers' for the members of the group, and gives it the role 'Environment Maker' only.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Team,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $GroupId,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $NewEnvironment,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    # The values of the team's 'membershiptype' column
    $membershipTypes = [ordered]@{ Members = 1; Owners = 2; Guests = 3; MembersAndGuests = 0 }

    $name = "$($Team.name)".Trim()
    $groupName = "$($Team.entraGroup)".Trim()
    $membershipType = $Team.membershipType ? "$($Team.membershipType)".Trim() : 'Members'
    $membershipKey = @($membershipTypes.Keys) | Where-Object { $_ -eq $membershipType } | Select-Object -First 1
    if (!$name -or !$groupName) {
        throw "Each item of 'dataverseTeams' must have 'name' and 'entraGroup'."
    }
    if (!$membershipKey) {
        throw "The team '$name' has the membership type '$membershipType'. It must be one of: $($membershipTypes.Keys -join ', ')."
    }

    $roleNames = $null
    if ($null -ne $Team.roles) {
        $roleNames = [System.Collections.Generic.List[string]]::new()
        foreach ($role in @($Team.roles)) {
            $roleName = "$role".Trim()
            if ($roleName -and !($roleNames | Where-Object { $_ -eq $roleName })) {
                $roleNames.Add($roleName)
            }
        }
    }

    $domain = $Environment ? "$($Environment.domain)".Trim() : ''
    $place = $domain ? "the environment '$domain'" : 'the environment'
    $placeAtStart = $domain ? "The environment '$domain'" : 'The environment'
    $target = "team '$name' in $place"
    $changes = [System.Collections.Generic.List[object]]::new()
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }
    $GroupId = "$GroupId".Trim()

    if ($NewEnvironment -or !$GroupId) {
        if (!$WhatIfMode) {
            $missing = $NewEnvironment ? "the environment doesn't exist" : "the security group '$groupName' doesn't exist"
            throw "The deployment can't create the team '$name', because $missing."
        }
        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "create the team '$name' in $place" @modeSettings
        $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description "group team for '$groupName' ($membershipKey)" -Mode $mode))
        foreach ($roleName in ($null -ne $roleNames ? $roleNames : @())) {
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "add the role '$roleName'" -Mode $mode))
        }
        return [pscustomobject]@{ Name = $name; Id = $null; Changes = $changes.ToArray() }
    }

    if ($GroupId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
        throw "The object ID of the security group '$groupName' is '$GroupId', which isn't a GUID."
    }
    $EnvironmentUrl = "$EnvironmentUrl".Trim()
    if (!$EnvironmentUrl) {
        throw "The deployment needs the URL of $place to check the team '$name'."
    }
    $webApi = @{ EnvironmentUrl = $EnvironmentUrl }

    # Group teams have the team type 2, 'Security Group'
    $filter = [uri]::EscapeDataString("azureactivedirectoryobjectid eq $GroupId and teamtype eq 2 and membershiptype eq $($membershipTypes[$membershipKey])")
    $list = _invokeDataverseWebApi @webApi -Method GET -Path "teams?`$select=teamid,name,_businessunitid_value&`$filter=$filter" -All
    $found = @($list | Where-Object { $_ -is [System.Collections.IDictionary] })
    if ($found.Count -gt 1) {
        throw "$placeAtStart has $($found.Count) group teams for the security group '$groupName' with the membership type '$membershipKey', so the deployment can't tell which one is the team '$name'."
    }

    # Read everything, and check every change against the safeguards, before changing anything
    $teamId = $null
    $businessUnitId = $null
    $currentName = $null
    $currentRoles = @()
    if ($found.Count -eq 1) {
        $teamId = "$($found[0]['teamid'])"
        $businessUnitId = "$($found[0]['_businessunitid_value'])"
        $currentName = "$($found[0]['name'])"
        if ($null -ne $roleNames) {
            $assigned = _invokeDataverseWebApi @webApi -Method GET -Path "teams($teamId)/teamroles_association?`$select=roleid,name" -All
            $currentRoles = @($assigned | Where-Object { $_ -is [System.Collections.IDictionary] })
        }
    }
    else {
        $units = _invokeDataverseWebApi @webApi -Method GET -Path "businessunits?`$select=businessunitid&`$filter=_parentbusinessunitid_value eq null" -All
        $rootUnit = @($units | Where-Object { $_ -is [System.Collections.IDictionary] }) | Select-Object -First 1
        if (!$rootUnit -or !"$($rootUnit['businessunitid'])") {
            throw "The Dataverse Web API of $EnvironmentUrl returned no root business unit, so the deployment can't create the team '$name'."
        }
        $businessUnitId = "$($rootUnit['businessunitid'])"
    }

    $toAdd = [System.Collections.Generic.List[object]]::new()
    $toRemove = [System.Collections.Generic.List[object]]::new()
    if ($null -ne $roleNames) {
        # Each business unit has its own copy of each role, and a team can only have the roles of its business unit
        $available = _invokeDataverseWebApi @webApi -Method GET -Path "roles?`$select=roleid,name&`$filter=_businessunitid_value eq $businessUnitId" -All
        $available = @($available | Where-Object { $_ -is [System.Collections.IDictionary] })
        $currentIds = @($currentRoles | ForEach-Object { "$($_['roleid'])" })
        $wantedIds = [System.Collections.Generic.List[string]]::new()
        foreach ($roleName in $roleNames) {
            $candidates = @($available | Where-Object { "$($_['name'])" -eq $roleName })
            if ($candidates.Count -gt 1) {
                throw "$placeAtStart has $($candidates.Count) security roles named '$roleName' in the team's business unit, so the deployment can't tell which one to give the team '$name'."
            }
            if ($candidates.Count -eq 0) {
                $message = "$placeAtStart has no security role named '$roleName' in the business unit of the team '$name'. Check the name, and that a solution that the deployment imports adds the role."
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
        foreach ($role in $currentRoles) {
            if ($wantedIds -notcontains "$($role['roleid'])") {
                $toRemove.Add(@{ Id = "$($role['roleid'])"; Name = "$($role['name'])" })
            }
        }
    }
    foreach ($role in $toRemove) {
        # Removing a role takes access away from the group's members
        $role.Mode = _resolvePowerPlatformChangeMode -Kind Destructive -Operation "remove the role '$($role.Name)' from the team '$name' in $place" @modeSettings
    }

    try {
        if (!$teamId) {
            $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "create the team '$name' in $place" @modeSettings
            if ($mode -eq 'Apply') {
                # The deployment chooses the team's ID, so that it doesn't need to read the new team back
                $teamId = [guid]::NewGuid().ToString()
                $body = [ordered]@{
                    teamid = $teamId
                    name = $name
                    teamtype = 2
                    membershiptype = $membershipTypes[$membershipKey]
                    azureactivedirectoryobjectid = $GroupId
                    'businessunitid@odata.bind' = "/businessunits($businessUnitId)"
                }
                $null = _invokeDataverseWebApi @webApi -Method POST -Path 'teams' -Body $body
            }
            $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description "group team for '$groupName' ($membershipKey)" -Mode $mode))
        }
        elseif ($currentName -cne $name) {
            $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "rename the team '$currentName' in $place" @modeSettings
            if ($mode -eq 'Apply') {
                $null = _invokeDataverseWebApi @webApi -Method PATCH -Path "teams($teamId)" -Body @{ name = $name } -Headers @{ 'If-Match' = '*' }
            }
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "name: '$currentName' to '$name'" -Mode $mode))
        }

        $environmentRoot = $toAdd.Count -gt 0 ? (_getDataverseEnvironmentRoot -EnvironmentUrl $EnvironmentUrl) : $null
        foreach ($role in $toAdd) {
            $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "add the role '$($role.Name)' to the team '$name' in $place" @modeSettings
            if ($mode -eq 'Apply') {
                $null = _invokeDataverseWebApi @webApi -Method POST -Path "teams($teamId)/teamroles_association/`$ref" -Body @{ '@odata.id' = "$environmentRoot/api/data/v9.2/roles($($role.Id))" }
            }
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "add the role '$($role.Name)'" -Mode $mode))
        }
        foreach ($role in $toRemove) {
            if ($role.Mode -eq 'Apply') {
                $null = _invokeDataverseWebApi @webApi -Method DELETE -Path "teams($teamId)/teamroles_association($($role.Id))/`$ref"
            }
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "remove the role '$($role.Name)'" -Mode $role.Mode))
        }
    }
    catch {
        # Attach the changes that the function made before the error, so that the run's list of changes has them
        $_.Exception.Data['PowerPlatformChanges'] = $changes.ToArray()
        throw
    }

    return [pscustomobject]@{ Name = $name; Id = $teamId; Changes = $changes.ToArray() }
}
