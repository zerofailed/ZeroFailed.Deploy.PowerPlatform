# <copyright file="Assert-PowerPlatformBillingPolicy.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-PowerPlatformBillingPolicy {
    <#
    .SYNOPSIS
        Makes sure that a pay-as-you-go billing policy exists, with the location, Azure subscription and resource group in the configuration, and that it's enabled.
    .DESCRIPTION
        A billing policy links Power Platform environments to an Azure subscription, which pays for what the environments use. The function finds the policy by its name, through the Power Platform API. It ignores case, and throws when it finds more than one policy with the name.

        When there is no such policy, the function creates it, enabled, with the location, subscription and resource group in the configuration. Azure then has a Power Platform account resource, with the policy's name, in the resource group. The resource group must exist. With -EnvironmentId, before it creates or enables a policy, the function checks that no other policy has the environment. It throws if one does, so that it doesn't change a policy that the environment can't be linked to.

        When the policy exists, the function compares it with the configuration:

        - A difference in the location, subscription or resource group throws, with every difference listed, because the Power Platform API can't change these after it creates a policy. In what-if mode, the function writes a warning instead, and reports each difference as a change that a real run would stop at.
        - A policy whose status is 'Disabled' is enabled.

        The function follows the deployment's safeguards. In what-if mode it doesn't create or enable the policy, and returns the changes that it would make.

        Returns an object with these properties:

        - Id: the policy's ID, or $null when it doesn't exist yet in what-if mode.
        - Name: the policy's name.
        - Exists: $false only in what-if mode, when the function would create the policy.
        - Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Power Platform API. The identity must be able to create billing policies, as a Power Platform administrator can. It also needs permission to create resources in the resource group, and to register resource providers in the subscription.
    .PARAMETER BillingPolicy
        The 'ppBillingPolicy' section of the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it, with 'subscriptionId' set. It must have 'name', 'location', 'subscriptionId' and 'resourceGroup'.
    .PARAMETER EnvironmentId
        The ID of the environment that the deployment links to the policy, when the environment exists.
    .PARAMETER Domain
        The environment's domain, for the messages.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration, for the safeguards.
    .PARAMETER AllowDestructive
        Pass the value of 'PowerPlatformAllowDestructive', for the safeguards.
    .PARAMETER WhatIfMode
        Don't create or enable the policy. Return the changes that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $policy = @{ name = 'Contoso pay-as-you-go'; location = 'unitedkingdom'; subscriptionId = '00000000-0000-0000-0000-000000000000'; resourceGroup = 'contoso-billing' }
        $result = Assert-PowerPlatformBillingPolicy -BillingPolicy $policy -Environment $DeploymentConfig.ppEnvironment
        $result.Id
        ```

        Creates the billing policy if it doesn't exist, checks its settings, and returns its ID.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $BillingPolicy,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $EnvironmentId,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $Domain,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $settings = [ordered]@{}
    foreach ($name in 'name', 'location', 'subscriptionId', 'resourceGroup') {
        $settings[$name] = "$($BillingPolicy[$name])".Trim()
        if (!$settings[$name]) {
            throw "'ppBillingPolicy' must have 'name', 'location', 'subscriptionId' and 'resourceGroup'. It has no '$name'."
        }
    }
    $policyName = $settings.name
    $target = "billing policy '$policyName'"
    $changes = [System.Collections.Generic.List[object]]::new()
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }

    # Don't create or enable a policy that the environment can't be linked to. In what-if mode, 'Assert-PowerPlatformBillingPolicyLink' reports this.
    $checkEnvironment = {
        param ($PolicyId)
        if ($EnvironmentId) {
            $current = _findPowerPlatformBillingPolicyOfEnvironment -EnvironmentId $EnvironmentId
            if ($current -and "$($current['id'])" -ne "$PolicyId") {
                throw (_getPowerPlatformBillingPolicyMoveMessage -Domain ($Domain ? $Domain : $EnvironmentId) -CurrentPolicyName $current['name'] -PolicyName $policyName)
            }
        }
    }

    $found = _findPowerPlatformBillingPolicy -Name $policyName
    if (!$found) {
        $description = "location '$($settings.location)', subscription '$($settings.subscriptionId)', resource group '$($settings.resourceGroup)'"
        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "create the $target" @modeSettings
        if ($mode -ne 'Apply') {
            $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description $description -Mode $mode))
            return [pscustomobject]@{ Id = $null; Name = $policyName; Exists = $false; Changes = $changes.ToArray() }
        }

        & $checkEnvironment $null
        Write-Verbose "Creating the $target"
        $body = @{
            name = $policyName
            location = $settings.location
            status = 'Enabled'
            billingInstrument = @{ subscriptionId = $settings.subscriptionId; resourceGroup = $settings.resourceGroup }
        }
        $created = _invokePowerPlatformApi -Method POST -Path 'licensing/billingPolicies' -Body $body
        if ($created -isnot [System.Collections.IDictionary] -or !"$($created['id'])") {
            throw "The Power Platform API created the $target, but didn't return its ID."
        }
        $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description $description -Mode Apply))
        return [pscustomobject]@{ Id = $created['id']; Name = $policyName; Exists = $true; Changes = $changes.ToArray() }
    }

    # The API can't change these after it creates a policy
    $instrument = $found['billingInstrument'] -is [System.Collections.IDictionary] ? $found['billingInstrument'] : @{}
    $actual = [ordered]@{
        location = "$($found['location'])"
        subscriptionId = "$($instrument['subscriptionId'])"
        resourceGroup = "$($instrument['resourceGroup'])"
    }
    $differences = @(foreach ($name in $actual.Keys) {
        if ($actual[$name] -ne $settings[$name]) {
            [pscustomobject]@{ Name = $name; Actual = $actual[$name]; Expected = $settings[$name] }
        }
    })
    if ($differences.Count -gt 0) {
        $list = ($differences | ForEach-Object { "- $($_.Name): the policy has '$($_.Actual)', and the configuration has '$($_.Expected)'" }) -join "`n"
        $message = "The $target doesn't have the settings in the configuration, and the deployment can't change them:`n$list`nCorrect the configuration, or give the policy another name so that the deployment creates a new one."
        if (!$WhatIfMode) { throw $message }
        Write-Warning "$message A real run would stop here."
        foreach ($difference in $differences) {
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "$($difference.Name) '$($difference.Actual)' to '$($difference.Expected)'" -Mode Blocked))
        }
    }

    if ("$($found['status'])" -ne 'Enabled') {
        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "enable the $target" @modeSettings
        if ($mode -eq 'Apply') {
            & $checkEnvironment $found['id']
            Write-Verbose "Enabling the $target"
            # The update takes the name and the status, and nothing else
            $null = _invokePowerPlatformApi -Method PUT -Path "licensing/billingPolicies/$([uri]::EscapeDataString($found['id']))" -Body @{ name = $found['name']; status = 'Enabled' }
        }
        $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "status '$($found['status'])' to 'Enabled'" -Mode $mode))
    }

    return [pscustomobject]@{
        Id = $found['id']
        Name = $found['name']
        Exists = $true
        Changes = $changes.ToArray()
    }
}
