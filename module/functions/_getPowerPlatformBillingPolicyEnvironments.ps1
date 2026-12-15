# <copyright file="_getPowerPlatformBillingPolicyEnvironments.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformBillingPolicyEnvironments {
    <#
    .SYNOPSIS
        Returns the IDs of the environments that are linked to a billing policy.
    .DESCRIPTION
        Lists the environments of the billing policy through the Power Platform API, and returns their IDs, as a list of strings.
    .PARAMETER BillingPolicyId
        The billing policy's ID.
    .EXAMPLE
        _getPowerPlatformBillingPolicyEnvironments -BillingPolicyId $policy.Id

        Returns the IDs of the environments that the policy pays for.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $BillingPolicyId
    )

    $list = _invokePowerPlatformApi -Method GET -Path "licensing/billingPolicies/$([uri]::EscapeDataString($BillingPolicyId))/environments" -All
    , [string[]] @($list | Where-Object { $_ -is [System.Collections.IDictionary] -and "$($_['environmentId'])" } | ForEach-Object { "$($_['environmentId'])" })
}
