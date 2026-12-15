# <copyright file="_writePowerPlatformEnvironmentChanges.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _writePowerPlatformEnvironmentChanges {
    <#
    .SYNOPSIS
        Adds a task's changes to an environment setting to the list at the end of the run, and writes a line for each one.
    .DESCRIPTION
        Writes a green line for each change that the task made, and a yellow line for each change that it would make, or that would stop a real run, in what-if mode. When there are no changes, it writes that the environment already has the settings in the configuration.
    .PARAMETER Changes
        The change records from the function that the task called.
    .PARAMETER What
        What the changes are to, such as 'audit settings'.
    .PARAMETER Domain
        The environment's domain.
    .PARAMETER List
        The list of changes at the end of the run, '$PowerPlatformChanges'.
    .EXAMPLE
        _writePowerPlatformEnvironmentChanges -Changes $result.Changes -What 'audit settings' -Domain contoso-test -List $PowerPlatformChanges

        Adds the changes to the list, and writes, for example, "Updated the audit settings of the environment 'contoso-test': auditing: off to on".
    #>
    [CmdletBinding()]
    param (
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]] $Changes,

        [Parameter(Mandatory)]
        [string] $What,

        [Parameter(Mandatory)]
        [string] $Domain,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]] $List
    )

    $Changes = @($Changes | Where-Object { $null -ne $_ })
    foreach ($change in $Changes) {
        $List.Add($change)
        switch ($change.Status) {
            'Changed' { Write-Build Green "Updated the $What of the environment '$Domain': $($change.Description)" }
            'WouldChange' { Write-Build Yellow "What-if: would update the $What of the environment '$Domain': $($change.Description)" }
            'NotChanged' { Write-Build Yellow "Left the $What of the environment '$Domain' unchanged: $($change.Description)" }
            'WouldStop' { Write-Build Yellow "What-if: a real run would stop before it updates the $What of the environment '$Domain': $($change.Description)" }
        }
    }
    if (!$Changes) {
        Write-Build Green "The environment '$Domain' already has the $What in the configuration"
    }
}
