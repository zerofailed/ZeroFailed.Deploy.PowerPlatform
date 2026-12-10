# <copyright file="_readDataverseError.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_convertJsonElement.ps1
}

Describe '_readDataverseError' {

    It 'should read the code and the message of a Dataverse error' {
        $result = _readDataverseError -Content '{"error":{"code":"0x80040217","message":"account With Id = 1 Does Not Exist"}}'

        $result.Code | Should -BeExactly '0x80040217'
        $result.Message | Should -BeExactly 'account With Id = 1 Does Not Exist (code 0x80040217)'
    }

    It 'should return the message alone when there is no code' {
        $result = _readDataverseError -Content '{"error":{"message":"Bad request"}}'

        $result.Code | Should -BeNullOrEmpty
        $result.Message | Should -BeExactly 'Bad request'
    }

    It 'should keep the code of an error with no message, and use the body as the message' {
        $result = _readDataverseError -Content '{"error":{"code":"0x1"}}'

        $result.Code | Should -BeExactly '0x1'
        $result.Message | Should -BeExactly '{"error":{"code":"0x1"}}'
    }

    It 'should use a body that is not a Dataverse error as the message, <Description>' -ForEach @(
        @{ Description = 'trimmed'; Content = "  Service Unavailable `r`n"; Expected = 'Service Unavailable' }
        @{ Description = 'shortened to 500 characters'; Content = ('x' * 501); Expected = ('x' * 500) + '...' }
        @{ Description = 'empty for no body'; Content = ''; Expected = '' }
        @{ Description = 'JSON that is not an error'; Content = '[1]'; Expected = '[1]' }
    ) {
        $result = _readDataverseError -Content $Content

        $result.Code | Should -BeNullOrEmpty
        $result.Message | Should -BeExactly $Expected
    }

    It 'should accept $null' {
        (_readDataverseError -Content $null).Message | Should -BeExactly ''
    }
}
