# <copyright file="_findPowerPlatformEnvironment.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokePowerPlatformApi { param ($Method, $Path, $Body, $ApiVersion, [switch] $All) }
}

Describe '_findPowerPlatformEnvironment' {

    It 'should list the environments, and return the one with the domain, ignoring case' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'e1'; domainName = 'Contoso-Test' }) }

        $result = _findPowerPlatformEnvironment -Domain contoso-test

        $result['id'] | Should -Be 'e1'
        Should -Invoke _invokePowerPlatformApi -Times 1 -ParameterFilter { $Method -eq 'GET' -and $All -and $Path -eq 'environmentmanagement/environments' }
    }

    It 'should ignore environments with another domain' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'e1'; domainName = 'contoso-dev' }, @{ id = 'e2'; domainName = 'contoso-test' }, 'not an environment') }

        (_findPowerPlatformEnvironment -Domain contoso-test)['id'] | Should -Be 'e2'
    }

    It 'should return $null when there is no environment with the domain' {
        Mock _invokePowerPlatformApi { , @() }

        _findPowerPlatformEnvironment -Domain contoso-test | Should -BeNullOrEmpty
    }

    It 'should return the environments whose domain is the domain followed by a number' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'e1'; domainName = 'contoso-test' }, @{ id = 'e2'; domainName = 'contoso-test1' }, @{ id = 'e3'; domainName = 'Contoso-Test12' }, @{ id = 'e4'; domainName = 'contoso-test-1' }, @{ id = 'e5'; domainName = 'xcontoso-test1' }) }

        $result = _findPowerPlatformEnvironment -Domain contoso-test -NumberedCopies

        $result | ForEach-Object { $_['id'] } | Should -Be @('e2', 'e3')
    }

    It 'should return an empty list when there are no numbered copies' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'e1'; domainName = 'contoso-test' }) }

        $result = _findPowerPlatformEnvironment -Domain contoso-test -NumberedCopies

        , $result | Should -BeOfType [object[]]
        $result.Count | Should -Be 0
    }

    It 'should throw when more than one environment has the domain' {
        Mock _invokePowerPlatformApi { , @(@{ id = 'e1'; domainName = 'contoso-test' }, @{ id = 'e2'; domainName = 'CONTOSO-TEST' }) }

        { _findPowerPlatformEnvironment -Domain contoso-test } | Should -Throw "The Power Platform API lists 2 environments with the domain 'contoso-test': 'e1', 'e2'. The deployment can't tell which one to use."
    }
}
