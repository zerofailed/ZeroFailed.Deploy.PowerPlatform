# <copyright file="properties.helpers.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # Stand-in for the InvokeBuild 'property' command: returns $script:propertyValue when the test sets it, otherwise the default
    function Get-TestProperty {
        param ($Name, $Default)
        $script:propertyName = $Name
        $script:hasValue ? $script:propertyValue : $Default
    }

    # InvokeBuild defines 'property' as an alias when these tests run as part of a build.
    # Aliases take precedence over functions, so use a local alias to replace it.
    Set-Alias -Name property -Value Get-TestProperty -Scope Local

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_getBooleanProperty' {

    BeforeEach {
        $script:hasValue = $false
        $script:propertyValue = $null
    }

    It 'should read the property with its name' {
        _getBooleanProperty ZF_TEST_FLAG $false | Out-Null

        $script:propertyName | Should -Be 'ZF_TEST_FLAG'
    }

    It 'should give the default <default> when the property is not set' -ForEach @(
        @{ Default = $true }
        @{ Default = $false }
    ) {
        _getBooleanProperty ZF_TEST_FLAG $Default | Should -Be $Default
    }

    It "should give <expected> for '<value>'" -ForEach @(
        @{ Value = $true; Expected = $true }
        @{ Value = $false; Expected = $false }
        @{ Value = 'true'; Expected = $true }
        @{ Value = 'True'; Expected = $true }
        @{ Value = ' TRUE '; Expected = $true }
        @{ Value = '1'; Expected = $true }
        @{ Value = 'yes'; Expected = $true }
        @{ Value = 'On'; Expected = $true }
        @{ Value = 'false'; Expected = $false }
        @{ Value = 'False'; Expected = $false }
        @{ Value = '0'; Expected = $false }
        @{ Value = 'NO'; Expected = $false }
        @{ Value = 'off'; Expected = $false }
        @{ Value = 0; Expected = $false }
        @{ Value = 2; Expected = $true }
        @{ Value = -1L; Expected = $true }
        @{ Value = 0.5; Expected = $true }
        @{ Value = 0d; Expected = $false }
    ) {
        $script:hasValue = $true
        $script:propertyValue = $Value

        $result = _getBooleanProperty ZF_TEST_FLAG (!$Expected)

        $result | Should -BeOfType [bool]
        $result | Should -Be $Expected
    }

    It "should give the default <default> for a blank value" -ForEach @(
        @{ Default = $true }
        @{ Default = $false }
    ) {
        $script:hasValue = $true
        $script:propertyValue = '  '

        _getBooleanProperty ZF_TEST_FLAG $Default | Should -Be $Default
    }

    It "should throw, naming the property, for '<value>'" -ForEach @(
        @{ Value = 'maybe' }
        @{ Value = '2' }
        @{ Value = 'y' }
    ) {
        $script:hasValue = $true
        $script:propertyValue = $Value

        { _getBooleanProperty ZF_TEST_FLAG $false } | Should -Throw "The property 'ZF_TEST_FLAG' is '$Value'. It must be true or false, 1 or 0, yes or no, or on or off."
    }
}
