# <copyright file="_writePowerPlatformEnvironmentChanges.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function Write-Build { param ($Color, $Text) }

    function New-Change {
        param ([string] $Status)
        [pscustomobject]@{ Action = 'Update'; Target = 'target'; Description = "auditing: $Status"; Status = $Status }
    }
}

Describe '_writePowerPlatformEnvironmentChanges' {

    BeforeEach {
        Mock Write-Build {}
        $list = [System.Collections.Generic.List[object]]::new()
    }

    It 'should add each change to the list, and write a line for it' {
        _writePowerPlatformEnvironmentChanges -Changes @((New-Change Changed), (New-Change WouldChange), (New-Change WouldStop), (New-Change NotChanged)) -What 'audit settings' -Domain 'contoso-test' -List $list

        $list.Count | Should -Be 4
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Green' -and $Text -eq "Updated the audit settings of the environment 'contoso-test': auditing: Changed" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "What-if: would update the audit settings of the environment 'contoso-test': auditing: WouldChange" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "What-if: a real run would stop before it updates the audit settings of the environment 'contoso-test': auditing: WouldStop" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "Left the audit settings of the environment 'contoso-test' unchanged: auditing: NotChanged" }
        Should -Invoke Write-Build -Times 4
    }

    It 'should say that the environment already has the settings when there are no changes, because <description>' -ForEach @(
        @{ Description = 'the list is empty'; Changes = @() }
        @{ Description = 'there is no list'; Changes = $null }
    ) {
        _writePowerPlatformEnvironmentChanges -Changes $changes -What 'audit settings' -Domain 'contoso-test' -List $list

        $list.Count | Should -Be 0
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "The environment 'contoso-test' already has the audit settings in the configuration" }
    }
}
