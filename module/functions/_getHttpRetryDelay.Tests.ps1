# <copyright file="_getHttpRetryDelay.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_getHttpRetryDelay' {

    It 'should use a Retry-After header in seconds, as <Description>' -ForEach @(
        @{ Description = 'a list'; Headers = @{ 'Retry-After' = @('30') } }
        @{ Description = 'a string'; Headers = @{ 'Retry-After' = '30' } }
        @{ Description = 'a header name in another case'; Headers = @{ 'retry-after' = @('30') } }
    ) {
        _getHttpRetryDelay -Headers $Headers -Attempt 1 -MaximumSeconds 300 | Should -Be 30
    }

    It 'should round up a fraction of a second' {
        _getHttpRetryDelay -Headers @{ 'Retry-After' = @('2.1') } -Attempt 1 -MaximumSeconds 300 | Should -Be 3
    }

    It 'should use a Retry-After header that is an HTTP date' {
        $date = [DateTimeOffset]::UtcNow.AddSeconds(20).ToString('r', [cultureinfo]::InvariantCulture)

        $delay = _getHttpRetryDelay -Headers @{ 'Retry-After' = @($date) } -Attempt 1 -MaximumSeconds 300

        $delay | Should -BeGreaterOrEqual 18
        $delay | Should -BeLessOrEqual 21
    }

    It 'should wait at least 1 second, even for a date in the past or a delay of 0' -ForEach @(
        @{ Value = '0' }
        @{ Value = 'Thu, 01 Jan 2026 00:00:00 GMT' }
    ) {
        _getHttpRetryDelay -Headers @{ 'Retry-After' = @($Value) } -Attempt 1 -MaximumSeconds 300 | Should -Be 1
    }

    It 'should not wait longer than the maximum' {
        _getHttpRetryDelay -Headers @{ 'Retry-After' = @('900') } -Attempt 1 -MaximumSeconds 300 | Should -Be 300
    }

    It 'should double the delay with each attempt when there is no usable header: attempt <Attempt> waits <Expected>' -ForEach @(
        @{ Attempt = 1; Headers = $null; Expected = 2 }
        @{ Attempt = 2; Headers = @{}; Expected = 4 }
        @{ Attempt = 3; Headers = @{ 'Retry-After' = @('soon') }; Expected = 8 }
        @{ Attempt = 1; Headers = @{ 'Retry-After' = @('NaN') }; Expected = 2 }
        @{ Attempt = 1; Headers = @{ 'Retry-After' = @('Infinity') }; Expected = 2 }
        @{ Attempt = 10; Headers = @{}; Expected = 300 }
        @{ Attempt = 1000; Headers = @{}; Expected = 300 }
    ) {
        _getHttpRetryDelay -Headers $Headers -Attempt $Attempt -MaximumSeconds 300 | Should -Be $Expected
    }
}
