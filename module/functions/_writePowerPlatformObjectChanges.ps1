# <copyright file="_writePowerPlatformObjectChanges.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _writePowerPlatformObjectChanges {
    <#
    .SYNOPSIS
        Adds the changes to one object, such as a security group or a team, to the run's list of changes, and writes a line for each one.
    .DESCRIPTION
        The tasks that ensure groups and teams use this function, so that their output has one form. Each line names the object, the change and its status. With no changes, the function writes the -Unchanged message.
    .PARAMETER Changes
        The change records that an 'Assert-*' function returned.
    .PARAMETER Subject
        The object, as the lines name it, such as "the team 'Makers' in the environment 'contoso-test'".
    .PARAMETER Unchanged
        The line to write when there are no changes. Without it, the function writes nothing then.
    .PARAMETER List
        The run's list of changes, '$PowerPlatformChanges'.
    .EXAMPLE
        _writePowerPlatformObjectChanges -Changes $result.Changes -Subject "the team 'Makers'" -Unchanged "The team 'Makers' matches the configuration" -List $PowerPlatformChanges

        Adds the changes to the list, and writes a line for each one.
    #>
    [CmdletBinding()]
    param (
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]] $Changes,

        [Parameter(Mandatory)]
        [string] $Subject,

        [Parameter()]
        [string] $Unchanged,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]] $List
    )

    $Changes = @($Changes | Where-Object { $null -ne $_ })
    foreach ($change in $Changes) {
        $List.Add($change)
        $verb = $change.Action -eq 'Create' ? 'create' : 'update'
        $detail = $change.Description ? ": $($change.Description)" : ''
        switch ($change.Status) {
            'Changed' { Write-Build Green "$($verb -eq 'create' ? 'Created' : 'Updated') $Subject$detail" }
            'WouldChange' { Write-Build Yellow "What-if: would $verb $Subject$detail" }
            'WouldStop' { Write-Build Yellow "What-if: a real run would stop at $Subject$detail" }
            'NotChanged' { Write-Build Yellow "Left $Subject unchanged$detail" }
        }
    }
    if (!$Changes -and $Unchanged) {
        Write-Build Green $Unchanged
    }
}
