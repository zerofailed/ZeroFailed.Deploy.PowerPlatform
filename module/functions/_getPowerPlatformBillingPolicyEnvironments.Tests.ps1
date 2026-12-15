# <copyright file="_getPowerPlatformBillingPolicyEnvironments.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokePowerPlatformApi { param ($Method, $Path, $Body, $ApiVersion, [switch] $All) }
}

Describe '_getPowerPlatformBillingPolicyEnvironments' {

    It "should list the policy's environments, and return their IDs" {
        # The property names are from BillingPolicyEnvironmentResponseModelV1 in
        # https://learn.microsoft.com/rest/api/power-platform/licensing/billing-policy-environment/list-billing-policy-environments
        Mock _invokePowerPlatformApi { , @(@{ billingPolicyId = 'p 1'; environmentId = 'env-1' }, @{ billingPolicyId = 'p 1'; environmentId = 'env-2' }) }

        $result = _getPowerPlatformBillingPolicyEnvironments -BillingPolicyId 'p 1'

        , $result | Should -BeOfType [string[]]
        $result | Should -Be @('env-1', 'env-2')
        Should -Invoke _invokePowerPlatformApi -Times 1 -ParameterFilter { $Method -eq 'GET' -and $All -and $Path -eq 'licensing/billingPolicies/p%201/environments' }
    }

    It 'should ignore items without an environment ID' {
        Mock _invokePowerPlatformApi { , @(@{ billingPolicyId = 'p1' }, 'not an item', @{ environmentId = 'env-2' }) }

        _getPowerPlatformBillingPolicyEnvironments -BillingPolicyId 'p1' | Should -Be 'env-2'
    }

    It 'should return an empty list when the policy has no environments' {
        Mock _invokePowerPlatformApi { , @() }

        $result = _getPowerPlatformBillingPolicyEnvironments -BillingPolicyId 'p1'

        , $result | Should -BeOfType [string[]]
        $result.Count | Should -Be 0
    }
}
