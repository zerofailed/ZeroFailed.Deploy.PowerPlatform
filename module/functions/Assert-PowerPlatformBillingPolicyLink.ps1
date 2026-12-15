# <copyright file="Assert-PowerPlatformBillingPolicyLink.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-PowerPlatformBillingPolicyLink {
    <#
    .SYNOPSIS
        Makes sure that an environment is linked to a pay-as-you-go billing policy, so that the policy's Azure subscription pays for it.
    .DESCRIPTION
        The function lists the environments that are linked to the billing policy, through the Power Platform API. When the environment isn't in the list, the function checks the tenant's other billing policies. When no policy has the environment, the function adds it to the billing policy.

        When another policy has the environment, the function throws, because moving the environment would change which Azure subscription pays for it. In what-if mode, it writes a warning instead, and reports a change that a real run would stop at. Remove the environment from the other policy first, or use that policy in the configuration.

        In what-if mode, the policy or the environment might not exist yet, because the deployment would create it. The function then reports the link as a change that it would make. When the environment exists, it still checks that no other policy has it. Outside what-if mode, both IDs are required.

        The function never removes an environment from a policy.

        Returns an object with one property, Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Power Platform API. The identity must be able to link environments to the policy, as a Power Platform administrator can.
    .PARAMETER BillingPolicyId
        The billing policy's ID, from 'Assert-PowerPlatformBillingPolicy'. It's $null in what-if mode when the deployment would create the policy.
    .PARAMETER BillingPolicyName
        The billing policy's name, for the messages.
    .PARAMETER EnvironmentId
        The environment's ID, from 'Assert-PowerPlatformEnvironment'. It's $null in what-if mode when the deployment would create the environment.
    .PARAMETER Domain
        The environment's domain, for the messages.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration, for the safeguards.
    .PARAMETER AllowDestructive
        Pass the value of 'PowerPlatformAllowDestructive', for the safeguards.
    .PARAMETER WhatIfMode
        Don't link the environment. Return the change that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $result = Assert-PowerPlatformBillingPolicyLink -BillingPolicyId $policy.Id -BillingPolicyName $policy.Name -EnvironmentId $environment.Id -Domain 'contoso-test'
        $result.Changes
        ```

        Links the environment 'contoso-test' to the billing policy, if it isn't linked yet.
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
        [string] $BillingPolicyId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $BillingPolicyName,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $EnvironmentId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Domain,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $target = "billing policy link of the environment '$Domain'"
    $description = "to the billing policy '$BillingPolicyName'"
    $changes = [System.Collections.Generic.List[object]]::new()
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }
    $operation = "link the environment '$Domain' to the billing policy '$BillingPolicyName'"

    # The deployment would create the policy or the environment, so there's nothing to link yet
    $reportNew = {
        if (!$WhatIfMode) {
            throw "The deployment can't $operation, because it has no ID for the $(!$BillingPolicyId ? 'billing policy' : 'environment')."
        }
        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation $operation @modeSettings
        $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description $description -Mode $mode))
        [pscustomobject]@{ Changes = $changes.ToArray() }
    }
    if (!$EnvironmentId) {
        return & $reportNew
    }

    # Read the configured policy first, because on most runs it already has the environment
    if ($BillingPolicyId -and (_getPowerPlatformBillingPolicyEnvironments -BillingPolicyId $BillingPolicyId) -contains $EnvironmentId) {
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }
    $current = _findPowerPlatformBillingPolicyOfEnvironment -EnvironmentId $EnvironmentId
    if ($current -and $BillingPolicyId -and "$($current['id'])" -eq $BillingPolicyId) {
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }
    if ($current) {
        # An environment that another policy pays for isn't moved, because that changes which subscription pays for it
        $message = _getPowerPlatformBillingPolicyMoveMessage -Domain $Domain -CurrentPolicyName $current['name'] -PolicyName $BillingPolicyName
        if (!$WhatIfMode) { throw $message }
        Write-Warning "$message A real run would stop here."
        $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "from the billing policy '$($current['name'])' $description" -Mode Blocked))
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }
    if (!$BillingPolicyId) {
        return & $reportNew
    }

    $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation $operation @modeSettings
    if ($mode -eq 'Apply') {
        Write-Verbose "Linking the environment '$Domain' to the billing policy '$BillingPolicyName'"
        $null = _invokePowerPlatformApi -Method POST -Path "licensing/billingPolicies/$([uri]::EscapeDataString($BillingPolicyId))/environments/add" -Body @{ environmentIds = @($EnvironmentId) }
    }
    $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description $description -Mode $mode))
    return [pscustomobject]@{ Changes = $changes.ToArray() }
}
