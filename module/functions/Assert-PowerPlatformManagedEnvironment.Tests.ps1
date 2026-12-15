# <copyright file="Assert-PowerPlatformManagedEnvironment.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1

    # Make other functions available for mocking
    function _findPowerPlatformEnvironment { param ($Domain, [switch] $NumberedCopies) }
    function _invokePac { param ([Parameter(ValueFromRemainingArguments)] $Arguments) }

    function New-Config {
        param ([hashtable] $Settings = @{})
        $config = @{ domain = 'contoso-test'; type = 'Sandbox'; managed = $true; isProduction = $false; adoptExisting = $false }
        foreach ($key in $Settings.Keys) { $config[$key] = $Settings[$key] }
        $config
    }
}

Describe 'Assert-PowerPlatformManagedEnvironment' {

    BeforeEach {
        Mock Write-Warning {}
        Mock _invokePac {}
        # 'protectionLevel' is from the EnvironmentResponse in
        # https://learn.microsoft.com/rest/api/power-platform/environmentmanagement/environments/list-environments-for-user
        Mock _findPowerPlatformEnvironment { @{ id = 'env-1'; domainName = 'contoso-test'; protectionLevel = 'Basic' } }
    }

    It 'should do nothing, without reading the environment, when managed is not set' {
        $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ managed = $null })

        $result.Changes | Should -HaveCount 0
        Should -Invoke _findPowerPlatformEnvironment -Times 0
    }

    It 'should do nothing when the environment already has the configured setting, <description>' -ForEach @(
        @{ Description = 'managed'; Managed = $true; Level = 'Standard' }
        @{ Description = 'not managed'; Managed = $false; Level = 'Basic' }
        @{ Description = 'not managed, with no protection level'; Managed = $false; Level = $null }
        @{ Description = 'managed, ignoring case'; Managed = $true; Level = 'standard' }
    ) {
        Mock _findPowerPlatformEnvironment { @{ id = 'env-1'; domainName = 'contoso-test'; protectionLevel = $level } }

        $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ managed = $managed })

        $result.Changes | Should -HaveCount 0
        Should -Invoke _invokePac -Times 0
    }

    It 'should make the environment a Managed Environment with pac' {
        $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ domain = ' contoso-test ' })

        Should -Invoke _findPowerPlatformEnvironment -Times 1 -ParameterFilter { $Domain -eq 'contoso-test' }
        Should -Invoke _invokePac -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'admin set-governance-config --environment env-1 --protection-level Standard' }
        $result.Changes | Should -HaveCount 1
        $result.Changes[0].Action | Should -Be 'Update'
        $result.Changes[0].Target | Should -Be "environment 'contoso-test'"
        $result.Changes[0].Description | Should -Be 'Managed Environment: off to on'
        $result.Changes[0].Status | Should -Be 'Changed'
    }

    It 'should make an adopted environment a Managed Environment too' {
        $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ adoptExisting = $true })

        Should -Invoke _invokePac -Times 1
        $result.Changes[0].Status | Should -Be 'Changed'
    }

    It 'should report the change in what-if mode, without making it' {
        $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config) -WhatIfMode

        Should -Invoke _invokePac -Times 0
        $result.Changes[0].Status | Should -Be 'WouldChange'
    }

    Context 'Turning Managed Environments off' {

        BeforeEach {
            Mock _findPowerPlatformEnvironment { @{ id = 'env-1'; domainName = 'contoso-test'; protectionLevel = 'Standard' } }
        }

        It 'should turn them off with AllowDestructive' {
            $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ managed = $false }) -AllowDestructive

            Should -Invoke _invokePac -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'admin set-governance-config --environment env-1 --protection-level Basic' }
            $result.Changes[0].Description | Should -Be 'Managed Environment: on to off'
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should throw without AllowDestructive' {
            { Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ managed = $false }) } |
                Should -Throw "*turn Managed Environments off for the environment 'contoso-test'*PowerPlatformAllowDestructive*"
            Should -Invoke _invokePac -Times 0
        }

        It 'should report a change that would stop a real run in what-if mode without AllowDestructive' {
            $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ managed = $false }) -WhatIfMode

            Should -Invoke _invokePac -Times 0
            Should -Invoke Write-Warning -Times 1
            $result.Changes[0].Status | Should -Be 'WouldStop'
        }
    }

    Context 'An environment that the deployment would create' {

        It 'should report the change to make it a Managed Environment, without reading anything' {
            $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config) -NewEnvironment -WhatIfMode

            Should -Invoke _findPowerPlatformEnvironment -Times 0
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Description | Should -Be 'Managed Environment: off to on'
            $result.Changes[0].Status | Should -Be 'WouldChange'
        }

        It 'should report nothing when managed is false, because a new environment is not managed' {
            $result = Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ managed = $false }) -NewEnvironment -WhatIfMode

            $result.Changes | Should -HaveCount 0
        }

        It 'should throw outside what-if mode' {
            { Assert-PowerPlatformManagedEnvironment -Environment (New-Config) -NewEnvironment } |
                Should -Throw "The environment 'contoso-test' doesn't exist, so the deployment can't make it a Managed Environment."
        }
    }

    It 'should throw when the deployment can not see the environment' {
        Mock _findPowerPlatformEnvironment { $null }

        { Assert-PowerPlatformManagedEnvironment -Environment (New-Config) } |
            Should -Throw "There's no environment with the domain 'contoso-test' that the deployment can see, so it can't check whether it's a Managed Environment."
    }

    It 'should throw without a domain' {
        { Assert-PowerPlatformManagedEnvironment -Environment (New-Config @{ domain = ' ' }) } | Should -Throw "'ppEnvironment' must have 'domain'."
    }
}
