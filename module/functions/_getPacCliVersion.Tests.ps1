# <copyright file="_getPacCliVersion.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make the wrapper available for mocking
    function _invokePac { param ($Arguments, [switch] $PassThru) }
}

Describe '_getPacCliVersion' {

    It 'should read the version from the output of pac help' {
        Mock _invokePac {
            'Microsoft PowerPlatform CLI'
            'Version: 2.16.1+gf5bc887 (.NET 10.0.15)'
            'Online documentation: https://aka.ms/PowerPlatformCLI'
        }

        _getPacCliVersion | Should -Be ([version]'2.16.1')
        Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { $Arguments -eq 'help' -and $PassThru }
    }

    It 'should read a four-part version' {
        Mock _invokePac { 'Version: 1.43.6.1 (.NET Framework 4.8)' }

        _getPacCliVersion | Should -Be ([version]'1.43.6.1')
    }

    It 'should throw when the output has no version' {
        Mock _invokePac { 'Microsoft PowerPlatform CLI' }

        { _getPacCliVersion } | Should -Throw "*'pac help' has no version number*Microsoft PowerPlatform CLI*"
    }
}
