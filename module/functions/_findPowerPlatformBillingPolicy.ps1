# <copyright file="_findPowerPlatformBillingPolicy.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _findPowerPlatformBillingPolicy {
    <#
    .SYNOPSIS
        Finds the billing policy with a name, through the Power Platform API.
    .DESCRIPTION
        Lists the tenant's billing policies, and returns the one with the name, as a dictionary with the API's properties, such as 'id', 'name', 'location', 'status' and 'billingInstrument'. It returns $null when there is none. It ignores case, and throws when it finds more than one.

        With -All, the function returns every billing policy, as a list.
    .PARAMETER Name
        The billing policy's name.
    .PARAMETER All
        Return every billing policy, as a list.
    .EXAMPLE
        _findPowerPlatformBillingPolicy -Name 'Contoso pay-as-you-go'

        Returns the billing policy 'Contoso pay-as-you-go', or $null.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Name')]
    [OutputType([System.Collections.IDictionary])]
    param (
        [Parameter(Mandatory, ParameterSetName = 'Name')]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [Parameter(Mandatory, ParameterSetName = 'All')]
        [switch] $All
    )

    # The API returns the list as one array, so assign it before filtering it
    $list = _invokePowerPlatformApi -Method GET -Path 'licensing/billingPolicies' -All
    $policies = @($list | Where-Object { $_ -is [System.Collections.IDictionary] })
    if ($All) {
        return , $policies
    }

    $found = @($policies | Where-Object { "$($_['name'])" -eq $Name })
    if ($found.Count -gt 1) {
        throw "The Power Platform API lists $($found.Count) billing policies called '$Name': $(($found | ForEach-Object { "'$($_['id'])'" }) -join ', '). The deployment can't tell which one to use. Rename all but one of them."
    }
    return $found ? $found[0] : $null
}
