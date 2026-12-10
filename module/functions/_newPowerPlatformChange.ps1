# <copyright file="_newPowerPlatformChange.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _newPowerPlatformChange {
    <#
    .SYNOPSIS
        Creates a record of one change that the deployment made, would make, or left as it is.
    .DESCRIPTION
        The functions that change Power Platform return one record for each change, so that the deployment can list the changes at the end of the run, in what-if mode and in a real run. Each record has these properties:

        - Action: 'Create', 'Update', 'Delete' or 'Overwrite'.
        - Target: what the change is to, such as "environment 'contoso-test'".
        - Description: details of the change, or an empty string.
        - Status: 'Changed', 'WouldChange', 'NotChanged' or 'WouldStop', from the mode that _resolvePowerPlatformChangeMode returned ('Apply', 'WhatIf', 'Report' or 'Blocked').

        Create the record with -Mode Apply only after the change succeeds.
    .PARAMETER Action
        The kind of change.
    .PARAMETER Target
        What the change is to.
    .PARAMETER Description
        Details of the change, such as "region 'europe' to 'unitedkingdom'".
    .PARAMETER Mode
        The mode that _resolvePowerPlatformChangeMode returned for the change.
    .EXAMPLE
        _newPowerPlatformChange -Action Create -Target "environment 'contoso-test'" -Description 'Sandbox, unitedkingdom' -Mode WhatIf

        Returns a record with the status 'WouldChange'.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('Create', 'Update', 'Delete', 'Overwrite')]
        [string] $Action,

        [Parameter(Mandatory)]
        [string] $Target,

        [Parameter()]
        [string] $Description = '',

        [Parameter(Mandatory)]
        [ValidateSet('Apply', 'WhatIf', 'Report', 'Blocked')]
        [string] $Mode
    )

    $status = @{ Apply = 'Changed'; WhatIf = 'WouldChange'; Report = 'NotChanged'; Blocked = 'WouldStop' }

    [pscustomobject]@{
        Action = $Action
        Target = $Target
        Description = $Description
        Status = $status[$Mode]
    }
}
