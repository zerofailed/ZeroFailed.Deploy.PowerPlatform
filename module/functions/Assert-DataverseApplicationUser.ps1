# <copyright file="Assert-DataverseApplicationUser.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-DataverseApplicationUser {
    <#
    .SYNOPSIS
        Makes sure that a Dataverse application user exists for an Entra ID application, is enabled, and has the security roles in the configuration.
    .DESCRIPTION
        An application user lets a service principal or a managed identity, such as a pipeline or a service that reads or writes data, sign in to a Dataverse environment. Dataverse has one application user for each application. So the function finds the user by the application's client ID, through the Dataverse Web API.

        When there's no application user, the function creates one in the root business unit. Dataverse fills in its name from the application. The service principal must exist in the environment's tenant. When the user is disabled, the function enables it. Both are ordinary changes. The function never deletes or disables an application user.

        When the configuration gives 'roles', the user gets exactly those roles, from its business unit. Adding a role is an ordinary change. Removing a role that the configuration doesn't list needs -AllowDestructive, because it takes access away from the application. When the configuration doesn't give 'roles', the function doesn't change the user's roles. A role that the environment doesn't have stops a real run. In what-if mode, it gives a warning instead, because a solution that the run would import may add the role.

        The function checks every change against the safeguards before it makes any. When a change fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges'].

        In what-if mode, the function doesn't change anything, and returns the changes that it would make. With -NewEnvironment, the environment would be created, so the function reports the user and its roles as changes, without reading anything.

        Returns an object with these properties:

        - Name: the user, as messages name it: the 'name' in the configuration with the client ID, or the client ID.
        - Id: the application user's ID, or nothing when the user would be created in what-if mode.
        - Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Web API. The identity needs the System Administrator role in the environment.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'. It can be empty with -NewEnvironment.
    .PARAMETER ApplicationUser
        One item of 'applicationUsers' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it. It has 'appId', and can have 'name' and 'roles'.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration. The function uses it for the safeguards and its messages.
    .PARAMETER NewEnvironment
        The deployment would create the environment, in what-if mode.
    .PARAMETER AllowDestructive
        Allow removing a role from the user. Pass the value of 'PowerPlatformAllowDestructive'.
    .PARAMETER WhatIfMode
        Don't change anything. Return the changes that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $user = @{ appId = '00000000-0000-0000-0000-000000000000'; name = 'Contoso pipeline'; roles = @('System Customizer') }
        $result = Assert-DataverseApplicationUser -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -ApplicationUser $user -Environment $DeploymentConfig.ppEnvironment
        $result.Changes
        ```

        Creates or enables the application user for the pipeline's application, and gives it the role 'System Customizer' only.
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
        [System.Collections.IDictionary] $ApplicationUser,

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

    $appId = "$($ApplicationUser.appId)".Trim()
    if ($appId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
        throw "Each item of 'applicationUsers' must have 'appId': the client ID of an Entra ID application, which is a GUID. '$appId' isn't one."
    }
    $label = "$($ApplicationUser.name)".Trim()
    $label = $label ? "$label ($appId)" : $appId

    $roleNames = $null
    if ($null -ne $ApplicationUser.roles) {
        $roleNames = [System.Collections.Generic.List[string]]::new()
        foreach ($role in @($ApplicationUser.roles)) {
            $roleName = "$role".Trim()
            if ($roleName -and !($roleNames | Where-Object { $_ -eq $roleName })) {
                $roleNames.Add($roleName)
            }
        }
    }

    $domain = $Environment ? "$($Environment.domain)".Trim() : ''
    $place = $domain ? "the environment '$domain'" : 'the environment'
    $owner = "the application user '$label'"
    $target = "application user '$label' in $place"
    $changes = [System.Collections.Generic.List[object]]::new()
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }

    if ($NewEnvironment) {
        if (!$WhatIfMode) {
            throw "The deployment can't create $owner, because the environment doesn't exist."
        }
        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "create $owner in $place" @modeSettings
        $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description 'application user' -Mode $mode))
        foreach ($roleName in ($null -ne $roleNames ? $roleNames : @())) {
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "add the role '$roleName'" -Mode $mode))
        }
        return [pscustomobject]@{ Name = $label; Id = $null; Changes = $changes.ToArray() }
    }

    $EnvironmentUrl = "$EnvironmentUrl".Trim()
    if (!$EnvironmentUrl) {
        throw "The deployment needs the URL of $place to check $owner."
    }
    $webApi = @{ EnvironmentUrl = $EnvironmentUrl }

    $list = _invokeDataverseWebApi @webApi -Method GET -Path "systemusers?`$select=systemuserid,isdisabled,_businessunitid_value&`$filter=applicationid eq $appId" -All
    $found = @($list | Where-Object { $_ -is [System.Collections.IDictionary] })
    if ($found.Count -gt 1) {
        throw "$($place.Substring(0, 1).ToUpperInvariant() + $place.Substring(1)) has $($found.Count) application users for the application '$appId', so the deployment can't tell which one to use."
    }

    # Read everything, and check every change against the safeguards, before changing anything
    $userId = $null
    $businessUnitId = $null
    $isDisabled = $false
    $currentRoles = @()
    if ($found.Count -eq 1) {
        $userId = "$($found[0]['systemuserid'])"
        $businessUnitId = "$($found[0]['_businessunitid_value'])"
        $isDisabled = $found[0]['isdisabled'] -eq $true
        if ($null -ne $roleNames) {
            $assigned = _invokeDataverseWebApi @webApi -Method GET -Path "systemusers($userId)/systemuserroles_association?`$select=roleid,name" -All
            $currentRoles = @($assigned | Where-Object { $_ -is [System.Collections.IDictionary] })
        }
    }
    else {
        $businessUnitId = _getDataverseRootBusinessUnitId -EnvironmentUrl $EnvironmentUrl -Purpose "create $owner"
    }

    $plan = $null
    if ($null -ne $roleNames) {
        $plan = _getDataverseRoleChanges -EnvironmentUrl $EnvironmentUrl -BusinessUnitId $businessUnitId -RoleNames $roleNames -CurrentRoles $currentRoles -Owner $owner -Place $place -Environment $Environment -AllowDestructive $AllowDestructive.IsPresent -WhatIfMode $WhatIfMode.IsPresent
    }

    try {
        if (!$userId) {
            $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "create $owner in $place" @modeSettings
            if ($mode -eq 'Apply') {
                # The deployment chooses the user's ID, so that it doesn't need to read the new user back. Dataverse fills in the name from the application.
                $userId = [guid]::NewGuid().ToString()
                $body = [ordered]@{
                    systemuserid = $userId
                    applicationid = $appId
                    'businessunitid@odata.bind' = "/businessunits($businessUnitId)"
                }
                $null = _invokeDataverseWebApi @webApi -Method POST -Path 'systemusers' -Body $body
            }
            $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description 'application user' -Mode $mode))
        }
        elseif ($isDisabled) {
            $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "enable $owner in $place" @modeSettings
            if ($mode -eq 'Apply') {
                $null = _invokeDataverseWebApi @webApi -Method PATCH -Path "systemusers($userId)" -Body @{ isdisabled = $false } -Headers @{ 'If-Match' = '*' }
            }
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description 'status: disabled to enabled' -Mode $mode))
        }

        if ($plan) {
            _setDataverseRoles -EnvironmentUrl $EnvironmentUrl -EntitySet systemusers -RecordId $userId -Relationship systemuserroles_association -Plan $plan -Owner $owner -Place $place -Target $target -Changes $changes -Environment $Environment -WhatIfMode $WhatIfMode.IsPresent
        }
    }
    catch {
        # Attach the changes that the function made before the error, so that the run's list of changes has them
        $_.Exception.Data['PowerPlatformChanges'] = $changes.ToArray()
        throw
    }

    return [pscustomobject]@{ Name = $label; Id = $userId; Changes = $changes.ToArray() }
}
