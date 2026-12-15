# <copyright file="Assert-PowerPlatformManagedEnvironment.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-PowerPlatformManagedEnvironment {
    <#
    .SYNOPSIS
        Makes sure that an environment is, or isn't, a Managed Environment, as 'ppEnvironment.managed' says.
    .DESCRIPTION
        When 'managed' isn't set, the function does nothing.

        The function finds the environment by its domain, through the Power Platform API, and reads its protection level. 'Standard' means that the environment is a Managed Environment, and 'Basic' means that it isn't. An environment without a protection level counts as 'Basic'.

        When the protection level differs from the configuration, the function sets it with 'pac admin set-governance-config'. Turning Managed Environments on is an ordinary change. Turning them off needs -AllowDestructive, because the environment loses the governance features that it uses, such as sharing limits and solution checker rules. Microsoft advises checking that no Managed Environment features are in use first. In what-if mode, the function doesn't change anything, and returns the change that it would make.

        The function applies 'managed' even when 'adoptExisting' is true, because the configuration sets it on purpose.

        With -NewEnvironment, the deployment would create the environment in what-if mode. A new environment isn't managed, so the function reports the change to turn it on when 'managed' is true, without reading anything.

        Returns an object with one property, Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Power Platform API, and the 'pac' sign-in from 'connectPowerPlatform'. Only a Power Platform administrator or a Dynamics 365 administrator can change the setting.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it. It must have 'domain'.
    .PARAMETER NewEnvironment
        The deployment would create the environment, in what-if mode.
    .PARAMETER AllowDestructive
        Allow turning Managed Environments off. Pass the value of 'PowerPlatformAllowDestructive'.
    .PARAMETER WhatIfMode
        Don't change the setting. Return the change that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $result = Assert-PowerPlatformManagedEnvironment -Environment $DeploymentConfig.ppEnvironment
        $result.Changes
        ```

        Turns Managed Environments on or off, as 'ppEnvironment.managed' says.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $NewEnvironment,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $changes = [System.Collections.Generic.List[object]]::new()
    if ($null -eq $Environment.managed) {
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }
    $domain = "$($Environment.domain)".Trim()
    if (!$domain) {
        throw "'ppEnvironment' must have 'domain'."
    }
    $managed = $Environment.managed -eq $true
    $target = "environment '$domain'"
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }

    if ($NewEnvironment) {
        if (!$WhatIfMode) {
            throw "The environment '$domain' doesn't exist, so the deployment can't make it a Managed Environment."
        }
        if ($managed) {
            $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "make the environment '$domain' a Managed Environment" @modeSettings
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "Managed Environment: off to on" -Mode $mode))
        }
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }

    $found = _findPowerPlatformEnvironment -Domain $domain
    if (!$found) {
        throw "There's no environment with the domain '$domain' that the deployment can see, so it can't check whether it's a Managed Environment."
    }
    $isManaged = "$($found['protectionLevel'])" -eq 'Standard'
    if ($isManaged -eq $managed) {
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }

    # Turning Managed Environments off removes the governance features that the environment uses
    $kind = $managed ? 'Change' : 'Destructive'
    $operation = $managed ? "make the environment '$domain' a Managed Environment" : "turn Managed Environments off for the environment '$domain'"
    $mode = _resolvePowerPlatformChangeMode -Kind $kind -Operation $operation @modeSettings
    if ($mode -eq 'Apply') {
        $level = $managed ? 'Standard' : 'Basic'
        Write-Verbose "Setting the protection level of the environment '$domain' to '$level'"
        _invokePac admin, set-governance-config, --environment, $found['id'], --protection-level, $level
    }
    $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "Managed Environment: $($isManaged ? 'on to off' : 'off to on')" -Mode $mode))
    return [pscustomobject]@{ Changes = $changes.ToArray() }
}
