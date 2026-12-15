# <copyright file="_getPowerPlatformChangeSummary.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformChangeSummary {
    <#
    .SYNOPSIS
        Describes the changes that the deployment made, would make, or left as it is, as lines of text.
    .DESCRIPTION
        Returns a heading line with the number of changes of each status, followed by one line for each change, in the order of the records. For example:

        ```
        Power Platform changes: 1 made, 1 that a real run would make, 1 left unchanged.
          Created environment 'contoso-test' (Sandbox, unitedkingdom)
          What if: would update team 'Makers' (add role 'Basic User')
          Left unchanged: would update environment 'contoso-test' (region 'europe' to 'unitedkingdom')
        ```

        A change that a real run would stop at has its own count and the prefix 'A real run would stop here (see the warnings for why):'. A real run stops for several reasons, such as an operation that needs 'PowerPlatformAllowDestructive', or a setting that the deployment can't change, so the warning that the run wrote at that change gives the reason.

        The records come from _newPowerPlatformChange. An item of -Changes can also be an array of records, or $null, as when a task adds the whole output of a function to the list with Add. When there are no records, the function returns one line that says so.
    .PARAMETER Changes
        The change records.
    .EXAMPLE
        _getPowerPlatformChangeSummary -Changes $PowerPlatformChanges | ForEach-Object { Write-Build White $_ }

        Writes the summary to the deployment log.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]] $Changes
    )

    # Flatten any arrays of records, and drop the $null that a task adds when a function returns nothing
    $Changes = @($Changes | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
    if ($Changes.Count -eq 0) {
        return 'Power Platform changes: none.'
    }

    $pastTense = @{ Create = 'Created'; Update = 'Updated'; Delete = 'Deleted'; Overwrite = 'Overwrote' }

    $counts = [ordered]@{ Changed = 0; WouldChange = 0; NotChanged = 0; WouldStop = 0 }
    $lines = foreach ($change in $Changes) {
        $counts[$change.Status]++
        $verb = $change.Action.ToLowerInvariant()
        $text = switch ($change.Status) {
            'Changed' { "$($pastTense[$change.Action]) $($change.Target)" }
            'WouldChange' { "What if: would $verb $($change.Target)" }
            'NotChanged' { "Left unchanged: would $verb $($change.Target)" }
            'WouldStop' { "A real run would stop here (see the warnings for why): would $verb $($change.Target)" }
            default { throw "The change to $($change.Target) has the status '$($change.Status)', which isn't one that _newPowerPlatformChange gives." }
        }
        if ($change.Description) { $text += " ($($change.Description))" }
        "  $text"
    }

    $parts = @(
        if ($counts.Changed) { "$($counts.Changed) made" }
        if ($counts.WouldChange) { "$($counts.WouldChange) that a real run would make" }
        if ($counts.NotChanged) { "$($counts.NotChanged) left unchanged" }
        if ($counts.WouldStop) { "$($counts.WouldStop) that would stop a real run" }
    )
    @("Power Platform changes: $($parts -join ', ').") + @($lines)
}
