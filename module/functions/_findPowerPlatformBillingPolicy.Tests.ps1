# <copyright file="_findPowerPlatformBillingPolicy.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokePowerPlatformApi { param ($Method, $Path, $Body, $ApiVersion, [switch] $All) }
}

Describe '_findPowerPlatformBillingPolicy' {

    It 'should list the billing policies, and return the one with the name, ignoring case' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'p1'; name = 'Contoso Pay-As-You-Go' }) }

        $result = _findPowerPlatformBillingPolicy -Name 'contoso pay-as-you-go'

        $result['id'] | Should -Be 'p1'
        Should -Invoke _invokePowerPlatformApi -Times 1 -ParameterFilter { $Method -eq 'GET' -and $All -and $Path -eq 'licensing/billingPolicies' }
    }

    It 'should ignore policies with another name, and items that are not policies' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'p1'; name = 'Other' }, 'not a policy', @{ id = 'p2'; name = 'Contoso' }) }

        (_findPowerPlatformBillingPolicy -Name 'Contoso')['id'] | Should -Be 'p2'
    }

    It 'should return $null when there is no policy with the name' {
        Mock _invokePowerPlatformApi { , @() }

        _findPowerPlatformBillingPolicy -Name 'Contoso' | Should -BeNullOrEmpty
    }

    It 'should throw when more than one policy has the name' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'p1'; name = 'Contoso' }, @{ id = 'p2'; name = 'CONTOSO' }) }

        { _findPowerPlatformBillingPolicy -Name 'Contoso' } | Should -Throw "The Power Platform API lists 2 billing policies called 'Contoso': 'p1', 'p2'. The deployment can't tell which one to use. Rename all but one of them."
    }

    It 'should return every policy with -All, as a list' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'p1'; name = 'One' }, 'not a policy', @{ id = 'p2'; name = 'Two' }) }

        $result = _findPowerPlatformBillingPolicy -All

        , $result | Should -BeOfType [object[]]
        $result.Count | Should -Be 2
        $result[1]['id'] | Should -Be 'p2'
    }

    It 'should return an empty list with -All when there are no policies' {
        Mock _invokePowerPlatformApi { , @() }

        $result = _findPowerPlatformBillingPolicy -All

        , $result | Should -BeOfType [object[]]
        $result.Count | Should -Be 0
    }
}
