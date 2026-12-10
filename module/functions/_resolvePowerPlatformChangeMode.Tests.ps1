# <copyright file="_resolvePowerPlatformChangeMode.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1

    function Resolve-TestMode {
        param ($Kind, $Environment = @{ isProduction = $false; adoptExisting = $false }, [bool] $AllowDestructive = $false, [bool] $WhatIfMode = $false)
        _resolvePowerPlatformChangeMode -Kind $Kind -Operation 'do the thing' -Environment $Environment -AllowDestructive $AllowDestructive -WhatIfMode $WhatIfMode
    }
}

Describe '_resolvePowerPlatformChangeMode' {

    BeforeEach {
        Mock Write-Warning {}
    }

    Context 'Without a safeguard that applies' {
        It "should return '<expected>' for a <kind> when what-if mode is <whatIf>" -ForEach @(
            @{ Kind = 'Change'; WhatIf = $false; Expected = 'Apply' }
            @{ Kind = 'Change'; WhatIf = $true; Expected = 'WhatIf' }
            @{ Kind = 'EnvironmentSetting'; WhatIf = $false; Expected = 'Apply' }
            @{ Kind = 'EnvironmentSetting'; WhatIf = $true; Expected = 'WhatIf' }
        ) {
            Resolve-TestMode -Kind $Kind -WhatIfMode $WhatIf | Should -BeExactly $Expected
        }

        It 'should treat a missing environment section as neither production nor adopted' {
            _resolvePowerPlatformChangeMode -Kind EnvironmentSetting -Operation 'create it' -Environment $null -AllowDestructive $false -WhatIfMode $false |
                Should -BeExactly 'Apply'
            _resolvePowerPlatformChangeMode -Kind OverwriteEnvironment -Operation 'copy over it' -Environment $null -AllowDestructive $true -WhatIfMode $false |
                Should -BeExactly 'Apply'
        }
    }

    Context 'An adopted environment' {
        BeforeAll {
            $adopted = @{ isProduction = $false; adoptExisting = $true }
        }

        It "should only report a change to the environment's own settings, when what-if mode is <whatIf>" -ForEach @(
            @{ WhatIf = $false }
            @{ WhatIf = $true }
        ) {
            Resolve-TestMode -Kind EnvironmentSetting -Environment $adopted -WhatIfMode $WhatIf | Should -BeExactly 'Report'
        }

        It 'should apply other changes' {
            Resolve-TestMode -Kind Change -Environment $adopted | Should -BeExactly 'Apply'
        }
    }

    Context 'An operation that cannot be undone' {
        It 'should throw for a <kind> without AllowDestructive' -ForEach @(
            @{ Kind = 'Destructive' }
            @{ Kind = 'OverwriteEnvironment' }
        ) {
            { Resolve-TestMode -Kind $Kind } |
                Should -Throw "The deployment can't do the thing unless 'PowerPlatformAllowDestructive' is true, because the change can't be undone."
        }

        It 'should warn, and return Blocked, for a <kind> without AllowDestructive in what-if mode' -ForEach @(
            @{ Kind = 'Destructive' }
            @{ Kind = 'OverwriteEnvironment' }
        ) {
            Resolve-TestMode -Kind $Kind -WhatIfMode $true | Should -BeExactly 'Blocked'

            Should -Invoke Write-Warning -Exactly -Times 1 -ParameterFilter { $Message -like "*unless 'PowerPlatformAllowDestructive' is true*A real run would stop here." }
        }

        It "should return '<expected>' for a <kind> with AllowDestructive when what-if mode is <whatIf>" -ForEach @(
            @{ Kind = 'Destructive'; WhatIf = $false; Expected = 'Apply' }
            @{ Kind = 'Destructive'; WhatIf = $true; Expected = 'WhatIf' }
            @{ Kind = 'OverwriteEnvironment'; WhatIf = $false; Expected = 'Apply' }
        ) {
            Resolve-TestMode -Kind $Kind -AllowDestructive $true -WhatIfMode $WhatIf | Should -BeExactly $Expected
            Should -Invoke Write-Warning -Exactly -Times 0
        }
    }

    Context 'A production environment' {
        BeforeAll {
            $production = @{ isProduction = $true; adoptExisting = $false }
        }

        It 'should never overwrite it, even with AllowDestructive and in what-if mode <whatIf>' -ForEach @(
            @{ WhatIf = $false }
            @{ WhatIf = $true }
        ) {
            { Resolve-TestMode -Kind OverwriteEnvironment -Environment $production -AllowDestructive $true -WhatIfMode $WhatIf } |
                Should -Throw "The deployment can't do the thing, because it never overwrites a production environment ('ppEnvironment.isProduction' is true, or 'ppEnvironment.type' is 'Production')."
        }

        It "should never overwrite an environment whose type is 'Production', even when isProduction is false" {
            { Resolve-TestMode -Kind OverwriteEnvironment -Environment @{ type = 'Production'; isProduction = $false } -AllowDestructive $true } |
                Should -Throw "*never overwrites a production environment*"
        }

        It 'should throw, rather than guess, when isProduction is not true or false' {
            { Resolve-TestMode -Kind OverwriteEnvironment -Environment @{ isProduction = 'yes' } -AllowDestructive $true } |
                Should -Throw "*'ppEnvironment.isProduction' is 'yes'*"
        }

        It 'should allow a destructive operation inside it, with AllowDestructive' {
            Resolve-TestMode -Kind Destructive -Environment $production -AllowDestructive $true | Should -BeExactly 'Apply'
        }

        It 'should still need AllowDestructive for a destructive operation inside it' {
            { Resolve-TestMode -Kind Destructive -Environment $production } | Should -Throw "*unless 'PowerPlatformAllowDestructive' is true*"
        }
    }
}
