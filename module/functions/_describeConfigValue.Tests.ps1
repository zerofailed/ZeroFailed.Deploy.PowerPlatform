# <copyright file="_describeConfigValue.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_describeConfigValue' {
    It 'should describe <Description>' -ForEach @(
        @{ Description = '$null'; Value = $null; Expected = 'empty' }
        @{ Description = 'text'; Value = 'abc'; Expected = "the text 'abc'" }
        @{ Description = 'true'; Value = $true; Expected = '$true' }
        @{ Description = 'false'; Value = $false; Expected = '$false' }
        @{ Description = 'a hashtable'; Value = @{ a = 1 }; Expected = 'a hashtable' }
        @{ Description = 'an ordered hashtable'; Value = [ordered]@{ a = 1 }; Expected = 'a hashtable' }
        @{ Description = 'a list'; Value = @(1, 2); Expected = 'a list' }
        @{ Description = 'an int'; Value = 42; Expected = 'the number 42' }
        @{ Description = 'a decimal number'; Value = 10.5; Expected = 'the number 10.5' }
        @{ Description = 'another type'; Value = [datetime]'2026-12-09'; Expected = 'a value of type DateTime' }
    ) {
        _describeConfigValue $Value | Should -BeExactly $Expected
    }

    It 'should use a full stop for decimals, whatever the culture' {
        $culture = [cultureinfo]::CurrentCulture
        try {
            [cultureinfo]::CurrentCulture = 'de-DE'
            _describeConfigValue 10.5 | Should -BeExactly 'the number 10.5'
        }
        finally {
            [cultureinfo]::CurrentCulture = $culture
        }
    }
}
