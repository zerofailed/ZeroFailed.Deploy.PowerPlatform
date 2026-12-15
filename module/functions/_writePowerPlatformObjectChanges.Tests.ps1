# <copyright file="_writePowerPlatformObjectChanges.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function Write-Build { param ($Color, $Text) }

    function New-Change {
        param ([string] $Action, [string] $Status, [string] $Description = 'add the role ''Basic User''')
        [pscustomobject]@{ Action = $Action; Target = 'x'; Description = $Description; Status = $Status }
    }
}

Describe '_writePowerPlatformObjectChanges' {

    BeforeEach {
        Mock Write-Build {}
        $list = [System.Collections.Generic.List[object]]::new()
        $subject = "the team 'Makers'"
    }

    It 'should add each change to the list, and write a line for it' {
        $changes = @(
            (New-Change Create Changed -Description '')
            (New-Change Create WouldChange -Description '')
            (New-Change Update Changed)
            (New-Change Update WouldChange)
            (New-Change Update WouldStop)
            (New-Change Update NotChanged)
        )

        _writePowerPlatformObjectChanges -Changes $changes -Subject $subject -Unchanged 'unchanged' -List $list

        $list.Count | Should -Be 6
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Green' -and $Text -eq "Created the team 'Makers'" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "What-if: would create the team 'Makers'" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Green' -and $Text -eq "Updated the team 'Makers': add the role 'Basic User'" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "What-if: would update the team 'Makers': add the role 'Basic User'" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "What-if: a real run would stop at the team 'Makers': add the role 'Basic User'" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "Left the team 'Makers' unchanged: add the role 'Basic User'" }
        Should -Invoke Write-Build -Times 6
    }

    It 'should write the unchanged message when there are no changes, because <description>' -ForEach @(
        @{ Description = 'the list is empty'; Changes = @() }
        @{ Description = 'there is no list'; Changes = $null }
    ) {
        _writePowerPlatformObjectChanges -Changes $changes -Subject $subject -Unchanged "The team 'Makers' matches the configuration" -List $list

        $list.Count | Should -Be 0
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Green' -and $Text -eq "The team 'Makers' matches the configuration" }
    }

    It 'should write nothing when there are no changes and no unchanged message' {
        _writePowerPlatformObjectChanges -Changes @() -Subject $subject -List $list

        Should -Invoke Write-Build -Times 0
    }
}
