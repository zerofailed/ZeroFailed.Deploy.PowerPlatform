# <copyright file="_getPowerPlatformChangeSummary.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_newPowerPlatformChange.ps1
}

Describe '_getPowerPlatformChangeSummary' {

    It 'should say that there are no changes' {
        _getPowerPlatformChangeSummary -Changes @() | Should -BeExactly 'Power Platform changes: none.'
    }

    It 'should count the changes of each status, and list them in order' {
        $changes = @(
            _newPowerPlatformChange -Action Create -Target "environment 'contoso-test'" -Description 'Sandbox, unitedkingdom' -Mode Apply
            _newPowerPlatformChange -Action Update -Target "team 'Makers'" -Description "add role 'Basic User'" -Mode WhatIf
            _newPowerPlatformChange -Action Update -Target "environment 'contoso-test'" -Description "region 'europe' to 'unitedkingdom'" -Mode Report
            _newPowerPlatformChange -Action Delete -Target "application user 'old-app'" -Mode Apply
        )

        $lines = _getPowerPlatformChangeSummary -Changes $changes

        $lines | Should -BeExactly @(
            'Power Platform changes: 2 made, 1 that a real run would make, 1 left unchanged.'
            "  Created environment 'contoso-test' (Sandbox, unitedkingdom)"
            "  What if: would update team 'Makers' (add role 'Basic User')"
            "  Left unchanged: would update environment 'contoso-test' (region 'europe' to 'unitedkingdom')"
            "  Deleted application user 'old-app'"
        )
    }

    It 'should use the past tense of <action>' -ForEach @(
        @{ Action = 'Create'; Expected = 'Created' }
        @{ Action = 'Update'; Expected = 'Updated' }
        @{ Action = 'Delete'; Expected = 'Deleted' }
        @{ Action = 'Overwrite'; Expected = 'Overwrote' }
    ) {
        $lines = _getPowerPlatformChangeSummary -Changes @(_newPowerPlatformChange -Action $Action -Target 'x' -Mode Apply)

        $lines | Should -BeExactly @('Power Platform changes: 1 made.', "  $Expected x")
    }

    It 'should count, and mark, a change that would stop a real run' {
        $changes = @(
            _newPowerPlatformChange -Action Update -Target "team 'Makers'" -Mode WhatIf
            _newPowerPlatformChange -Action Overwrite -Target "table 'account'" -Mode Blocked
        )

        $lines = _getPowerPlatformChangeSummary -Changes $changes

        $lines | Should -BeExactly @(
            'Power Platform changes: 1 that a real run would make, 1 that would stop a real run.'
            "  What if: would update team 'Makers'"
            "  A real run would stop here, unless 'PowerPlatformAllowDestructive' is true: would overwrite table 'account'"
        )
    }

    It 'should read an array of records that a task added to the list as one item' {
        $list = [System.Collections.Generic.List[object]]::new()
        $list.Add(@(
            _newPowerPlatformChange -Action Create -Target 'a' -Mode Apply
            _newPowerPlatformChange -Action Create -Target 'b' -Mode Apply
        ))

        $lines = _getPowerPlatformChangeSummary -Changes $list.ToArray()

        $lines | Should -BeExactly @('Power Platform changes: 2 made.', '  Created a', '  Created b')
    }

    It 'should ignore a $null item, which a task adds when a function returns nothing' {
        $list = [System.Collections.Generic.List[object]]::new()
        $list.Add((_newPowerPlatformChange -Action Create -Target 'a' -Mode Apply))
        $list.Add($null)

        _getPowerPlatformChangeSummary -Changes $list.ToArray() | Should -BeExactly @('Power Platform changes: 1 made.', '  Created a')
        _getPowerPlatformChangeSummary -Changes @($null) | Should -BeExactly 'Power Platform changes: none.'
    }

    It 'should throw for a status that it does not know' {
        $change = [pscustomobject]@{ Action = 'Create'; Target = "team 'Makers'"; Description = ''; Status = 'Unknown' }

        { _getPowerPlatformChangeSummary -Changes @($change) } | Should -Throw "*team 'Makers' has the status 'Unknown'*"
    }

    It 'should leave out the statuses that no change has' {
        $lines = _getPowerPlatformChangeSummary -Changes @(_newPowerPlatformChange -Action Overwrite -Target "table 'account'" -Mode WhatIf)

        $lines | Should -BeExactly @('Power Platform changes: 1 that a real run would make.', "  What if: would overwrite table 'account'")
    }
}
