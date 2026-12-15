# <copyright file="_getPowerPlatformBillingPolicyMoveMessage.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformBillingPolicyMoveMessage {
    <#
    .SYNOPSIS
        Returns the error message for an environment that another billing policy pays for.
    .DESCRIPTION
        The deployment doesn't move an environment to another billing policy, because that changes which Azure subscription pays for it. 'Assert-PowerPlatformBillingPolicy' and 'Assert-PowerPlatformBillingPolicyLink' both stop with this message.
    .PARAMETER Domain
        The environment's domain.
    .PARAMETER CurrentPolicyName
        The name of the billing policy that the environment is linked to.
    .PARAMETER PolicyName
        The name of the billing policy in the configuration.
    .EXAMPLE
        _getPowerPlatformBillingPolicyMoveMessage -Domain contoso-test -CurrentPolicyName 'Fabrikam' -PolicyName 'Contoso'

        Returns the message.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [string] $Domain,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $CurrentPolicyName,

        [Parameter(Mandatory)]
        [string] $PolicyName
    )

    "The environment '$Domain' is linked to the billing policy '$CurrentPolicyName', not to '$PolicyName'. The deployment doesn't move an environment to another billing policy, because that changes which Azure subscription pays for it. Remove the environment from '$CurrentPolicyName', or set 'ppBillingPolicy' to that policy's settings."
}
