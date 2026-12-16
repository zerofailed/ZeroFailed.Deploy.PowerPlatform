# <copyright file="_getDataverseRootBusinessUnitId.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseRootBusinessUnitId {
    <#
    .SYNOPSIS
        Returns the ID of the environment's root business unit: the one without a parent.
    .DESCRIPTION
        The deployment creates teams and application users in the root business unit, and changes the privileges of roles in it. Throws when the Web API returns no root business unit.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER Purpose
        What the deployment needs the business unit for, for the error message, such as "create the team 'Makers'".
    .EXAMPLE
        _getDataverseRootBusinessUnitId -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Purpose "create the team 'Makers'"

        Returns the ID of the root business unit.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [string] $Purpose
    )

    $units = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "businessunits?`$select=businessunitid&`$filter=_parentbusinessunitid_value eq null" -All
    $rootUnit = @($units | Where-Object { $_ -is [System.Collections.IDictionary] }) | Select-Object -First 1
    if (!$rootUnit -or !"$($rootUnit['businessunitid'])") {
        throw "The Dataverse Web API of $EnvironmentUrl returned no root business unit, so the deployment can't $Purpose."
    }
    "$($rootUnit['businessunitid'])"
}
