# <copyright file="_getPowerPlatformConfigSchema.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_testConfigValue.ps1
    . $PSScriptRoot/_describeConfigValue.ps1
    . $PSScriptRoot/_isConfigNumber.ps1

    function Test-Environment {
        param ([hashtable] $Environment)
        $script:errors = [System.Collections.Generic.List[string]]::new()
        $schema = (_getPowerPlatformConfigSchema).ppEnvironment
        $script:result = _testConfigValue -Value $Environment -Schema $schema -Path 'ppEnvironment' -Errors $script:errors
    }

    function New-Environment {
        @{
            displayName = 'Contoso Dev'
            domain = 'contoso-dev'
            type = 'Sandbox'
            region = 'unitedkingdom'
            language = 1033
            currency = 'GBP'
        }
    }
}

Describe '_getPowerPlatformConfigSchema' {

    It 'should cover only ppEnvironment so far' {
        @((_getPowerPlatformConfigSchema).Keys) | Should -Be @('ppEnvironment')
    }

    Context 'ppEnvironment' {
        It 'should accept a complete environment, and set the defaults' {
            Test-Environment (New-Environment)

            $errors | Should -BeNullOrEmpty
            $result.isProduction | Should -BeFalse
            $result.adoptExisting | Should -BeFalse
            $result.managed | Should -BeNullOrEmpty
            $result.auditEnabled | Should -BeNullOrEmpty
        }

        It 'should require the domain and type' {
            Test-Environment @{ adoptExisting = $true }

            $errors | Should -Be @("'ppEnvironment.domain' is required.", "'ppEnvironment.type' is required.")
        }

        It 'should accept a domain of <Value>' -ForEach @(
            @{ Value = 'a' }
            @{ Value = 'contoso-dev-2' }
            @{ Value = 'x' * 63 }
        ) {
            $environment = New-Environment
            $environment.domain = $Value

            Test-Environment $environment

            $errors | Should -BeNullOrEmpty
        }

        It 'should reject a domain of <Value>' -ForEach @(
            @{ Value = 'Contoso' }
            @{ Value = '-contoso' }
            @{ Value = 'contoso-' }
            @{ Value = 'contoso.dev' }
            @{ Value = 'x' * 64 }
        ) {
            $environment = New-Environment
            $environment.domain = $Value

            Test-Environment $environment

            $errors | Should -Be @("'ppEnvironment.domain' is '$Value'. It must be 1 to 63 lowercase letters, digits and hyphens, with no hyphen at the start or end, such as 'contoso-dev'.")
        }

        It 'should accept the type <Value>' -ForEach @(
            @{ Value = 'Sandbox' }
            @{ Value = 'Developer' }
            @{ Value = 'Trial' }
        ) {
            $environment = New-Environment
            $environment.type = $Value.ToLowerInvariant()

            Test-Environment $environment

            $errors | Should -BeNullOrEmpty
            $result.type | Should -BeExactly $Value
        }

        It 'should reject the type Teams' {
            $environment = New-Environment
            $environment.type = 'Teams'

            Test-Environment $environment

            $errors | Should -Be @("'ppEnvironment.type' is 'Teams'. It must be one of: Sandbox, Production, Developer, Trial.")
        }

        It 'should reject a region of <Value>' -ForEach @(
            @{ Value = 'UK South' }
            @{ Value = 'UnitedKingdom' }
        ) {
            $environment = New-Environment
            $environment.region = $Value

            Test-Environment $environment

            $errors | Should -Be @("'ppEnvironment.region' is '$Value'. It must be a region name in lowercase letters, such as 'unitedstates', 'europe' or 'unitedkingdom'.")
        }

        It 'should reject a currency of <Value>' -ForEach @(
            @{ Value = 'gbp' }
            @{ Value = 'POUND' }
        ) {
            $environment = New-Environment
            $environment.currency = $Value

            Test-Environment $environment

            $errors | Should -Be @("'ppEnvironment.currency' is '$Value'. It must be a three-letter currency code in capitals, such as 'USD', 'EUR' or 'GBP'.")
        }

        It 'should reject a language name' {
            $environment = New-Environment
            $environment.language = 'English'

            Test-Environment $environment

            $errors | Should -Be @("'ppEnvironment.language' must be a whole number, but it's the text 'English'.")
        }

        It 'should convert true/false text from environment variables' {
            $environment = New-Environment
            $environment.managed = 'yes'
            $environment.auditEnabled = '0'

            Test-Environment $environment

            $errors | Should -BeNullOrEmpty
            $result.managed | Should -BeTrue
            $result.auditEnabled | Should -BeFalse
        }

        Context 'Production' {
            It 'should require isProduction for a production environment' {
                $environment = New-Environment
                $environment.type = 'Production'

                Test-Environment $environment

                $errors | Should -Be @("'ppEnvironment.isProduction' must be true, because 'ppEnvironment.type' is 'Production'. The deployment's production safeguards depend on it.")
            }

            It 'should accept a production environment with isProduction' {
                $environment = New-Environment
                $environment.type = 'Production'
                $environment.isProduction = 'true'

                Test-Environment $environment

                $errors | Should -BeNullOrEmpty
                $result.isProduction | Should -BeTrue
            }

            It 'should accept isProduction for another type' {
                $environment = New-Environment
                $environment.isProduction = $true

                Test-Environment $environment

                $errors | Should -BeNullOrEmpty
            }
        }

        Context 'Creating or adopting' {
            It 'should require <Name> when the deployment can create the environment' -ForEach @(
                @{ Name = 'displayName' }
                @{ Name = 'region' }
                @{ Name = 'language' }
                @{ Name = 'currency' }
            ) {
                $environment = New-Environment
                $environment.Remove($Name)

                Test-Environment $environment

                $errors | Should -Be @("'ppEnvironment.$Name' is required, because the deployment creates the environment if it doesn't exist. Set it, or set 'ppEnvironment.adoptExisting' to true to use an environment that already exists.")
            }

            It 'should not require them when adopting an existing environment' {
                Test-Environment @{ domain = 'contoso-dev'; type = 'Sandbox'; adoptExisting = 'on' }

                $errors | Should -BeNullOrEmpty
                $result.adoptExisting | Should -BeTrue
            }

            It 'should report both rules together' {
                Test-Environment @{ domain = 'contoso'; type = 'Production' }

                $errors | Should -HaveCount 5
                $errors[0] | Should -BeLike "'ppEnvironment.isProduction' must be true*"
            }
        }
    }
}
