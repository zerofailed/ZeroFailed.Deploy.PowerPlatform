# <copyright file="_newPowerPlatformChange.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_newPowerPlatformChange' {

    It "should give the status '<status>' for the mode '<mode>'" -ForEach @(
        @{ Mode = 'Apply'; Status = 'Changed' }
        @{ Mode = 'WhatIf'; Status = 'WouldChange' }
        @{ Mode = 'Report'; Status = 'NotChanged' }
        @{ Mode = 'Blocked'; Status = 'WouldStop' }
    ) {
        $change = _newPowerPlatformChange -Action Update -Target "team 'Makers'" -Description "add role 'Basic User'" -Mode $Mode

        $change.Action | Should -BeExactly 'Update'
        $change.Target | Should -BeExactly "team 'Makers'"
        $change.Description | Should -BeExactly "add role 'Basic User'"
        $change.Status | Should -BeExactly $Status
    }

    It 'should default the description to an empty string' {
        (_newPowerPlatformChange -Action Delete -Target "team 'Makers'" -Mode Apply).Description | Should -BeExactly ''
    }

    It 'should refuse an action or a mode that it does not know' {
        { _newPowerPlatformChange -Action Rename -Target 'x' -Mode Apply } | Should -Throw
        { _newPowerPlatformChange -Action Create -Target 'x' -Mode Maybe } | Should -Throw
    }
}
