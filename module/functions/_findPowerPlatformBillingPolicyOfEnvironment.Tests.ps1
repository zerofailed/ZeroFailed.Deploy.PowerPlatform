# <copyright file="_findPowerPlatformBillingPolicyOfEnvironment.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _findPowerPlatformBillingPolicy { param ($Name, [switch] $All) }
    function _getPowerPlatformBillingPolicyEnvironments { param ($BillingPolicyId) }
}

Describe '_findPowerPlatformBillingPolicyOfEnvironment' {

    BeforeEach {
        Mock _findPowerPlatformBillingPolicy { , @(@{ id = 'policy-1'; name = 'One' }, @{ name = 'No ID' }, @{ id = 'policy-2'; name = 'Two' }) }
        Mock _getPowerPlatformBillingPolicyEnvironments { , [string[]] @() }
    }

    It 'should return the policy that has the environment, ignoring case' {
        Mock _getPowerPlatformBillingPolicyEnvironments -ParameterFilter { $BillingPolicyId -eq 'policy-2' } { , [string[]] @('env-0', 'ENV-1') }

        $result = _findPowerPlatformBillingPolicyOfEnvironment -EnvironmentId 'env-1'

        $result['name'] | Should -Be 'Two'
        Should -Invoke _findPowerPlatformBillingPolicy -Times 1 -ParameterFilter { $All }
    }

    It 'should return $null when no policy has the environment, and skip policies without an ID' {
        _findPowerPlatformBillingPolicyOfEnvironment -EnvironmentId 'env-1' | Should -BeNullOrEmpty

        Should -Invoke _getPowerPlatformBillingPolicyEnvironments -Times 2
    }

    It 'should stop at the first policy that has the environment' {
        Mock _getPowerPlatformBillingPolicyEnvironments { , [string[]] @('env-1') }

        (_findPowerPlatformBillingPolicyOfEnvironment -EnvironmentId 'env-1')['name'] | Should -Be 'One'
        Should -Invoke _getPowerPlatformBillingPolicyEnvironments -Times 1
    }
}
