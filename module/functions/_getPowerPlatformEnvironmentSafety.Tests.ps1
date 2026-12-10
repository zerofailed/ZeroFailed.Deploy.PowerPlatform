# <copyright file="_getPowerPlatformEnvironmentSafety.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_getPowerPlatformEnvironmentSafety' {

    It 'should read <description>' -ForEach @(
        @{ Description = 'a production environment'; Environment = @{ isProduction = $true; adoptExisting = $false }; IsProduction = $true; IsAdopted = $false }
        @{ Description = 'an adopted environment'; Environment = @{ isProduction = $false; adoptExisting = $true }; IsProduction = $false; IsAdopted = $true }
        @{ Description = 'an environment that is neither'; Environment = @{ isProduction = $false; adoptExisting = $false }; IsProduction = $false; IsAdopted = $false }
        @{ Description = 'settings that are not set'; Environment = @{}; IsProduction = $false; IsAdopted = $false }
        @{ Description = 'a missing environment section'; Environment = $null; IsProduction = $false; IsAdopted = $false }
        @{ Description = "the type 'Production', when isProduction is false"; Environment = @{ type = 'Production'; isProduction = $false }; IsProduction = $true; IsAdopted = $false }
        @{ Description = "the type 'Sandbox'"; Environment = @{ type = 'Sandbox' }; IsProduction = $false; IsAdopted = $false }
        @{ Description = "the type ' Production ', with spaces"; Environment = @{ type = ' Production ' }; IsProduction = $true; IsAdopted = $false }
    ) {
        $result = _getPowerPlatformEnvironmentSafety -Environment $Environment

        $result.IsProduction | Should -Be $IsProduction
        $result.IsAdopted | Should -Be $IsAdopted
    }

    It 'should find the names in any case, in a case-sensitive dictionary' {
        $environment = '{"IsProduction": true, "AdoptExisting": true}' | ConvertFrom-Json -AsHashtable

        $result = _getPowerPlatformEnvironmentSafety -Environment $environment

        $result.IsProduction | Should -BeTrue
        $result.IsAdopted | Should -BeTrue
    }

    It "should throw for <name> set to '<value>', which the configuration check would have turned into true or false" -ForEach @(
        @{ Name = 'isProduction'; Value = 'yes' }
        @{ Name = 'isProduction'; Value = 1 }
        @{ Name = 'adoptExisting'; Value = 'true' }
    ) {
        { _getPowerPlatformEnvironmentSafety -Environment @{ $Name = $Value } } |
            Should -Throw "'ppEnvironment.$Name' is '$Value', but the deployment's safeguards need `$true or `$false.*"
    }
}
