# <copyright file="_findPowerPlatformBillingPolicyOfEnvironment.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _findPowerPlatformBillingPolicyOfEnvironment {
    <#
    .SYNOPSIS
        Finds the billing policy that an environment is linked to.
    .DESCRIPTION
        Lists the tenant's billing policies, and the environments of each one, through the Power Platform API. Returns the first policy that has the environment, as a dictionary with the API's properties, such as 'id' and 'name'. Returns $null when no policy has it. It ignores a policy without an ID.
    .PARAMETER EnvironmentId
        The environment's ID.
    .EXAMPLE
        _findPowerPlatformBillingPolicyOfEnvironment -EnvironmentId $environment.Id

        Returns the billing policy that pays for the environment, or $null.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $EnvironmentId
    )

    $policies = _findPowerPlatformBillingPolicy -All
    foreach ($policy in $policies | Where-Object { "$($_['id'])" }) {
        if ((_getPowerPlatformBillingPolicyEnvironments -BillingPolicyId $policy['id']) -contains $EnvironmentId) {
            return $policy
        }
    }
    return $null
}
