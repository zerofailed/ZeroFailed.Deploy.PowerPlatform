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

    function Test-Solutions {
        param ([object[]] $Solutions)
        $script:errors = [System.Collections.Generic.List[string]]::new()
        $schema = (_getPowerPlatformConfigSchema).ppSolutions
        $script:result = _testConfigValue -Value $Solutions -Schema $schema -Path 'ppSolutions' -Errors $script:errors
    }

    function Test-BillingPolicy {
        param ([hashtable] $Policy)
        $script:errors = [System.Collections.Generic.List[string]]::new()
        $schema = (_getPowerPlatformConfigSchema).ppBillingPolicy
        $script:result = _testConfigValue -Value $Policy -Schema $schema -Path 'ppBillingPolicy' -Errors $script:errors
    }

    function New-BillingPolicy {
        @{ name = 'Contoso PAYG'; location = 'unitedkingdom'; resourceGroup = 'contoso-billing' }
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

    It 'should cover only ppEnvironment, ppBillingPolicy and ppSolutions so far' {
        @((_getPowerPlatformConfigSchema).Keys | Sort-Object) | Should -Be @('ppBillingPolicy', 'ppEnvironment', 'ppSolutions')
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

        Context 'url' {
            It 'should accept the URL <Value>' -ForEach @(
                @{ Value = 'https://contoso-dev.crm11.dynamics.com' }
                @{ Value = 'https://contoso-dev.crm11.dynamics.com/' }
                @{ Value = 'https://contoso-dev.crm.microsoftdynamics.us' }
                @{ Value = 'https://Contoso-Dev.CRM11.dynamics.com' }
            ) {
                $environment = New-Environment
                $environment.url = $Value

                Test-Environment $environment

                $errors | Should -BeNullOrEmpty
                $result.url | Should -Be $Value
            }

            It 'should reject the URL <Value>' -ForEach @(
                @{ Value = 'http://contoso-dev.crm11.dynamics.com' }
                @{ Value = 'contoso-dev.crm11.dynamics.com' }
                @{ Value = 'https://contoso-dev.crm11.dynamics.com/main.aspx' }
                @{ Value = 'https://contoso-dev' }
            ) {
                $environment = New-Environment
                $environment.url = $Value

                Test-Environment $environment

                $errors | Should -Be @("'ppEnvironment.url' is '$Value'. It must be the https URL of the environment, with no path, such as 'https://contoso-test.crm11.dynamics.com'.")
            }

            It "should reject a URL that doesn't match the domain" {
                $environment = New-Environment
                $environment.url = 'https://contoso-test.crm11.dynamics.com'

                Test-Environment $environment

                $errors | Should -Be @("'ppEnvironment.url' must start with 'https://contoso-dev.', because 'ppEnvironment.domain' is 'contoso-dev'.")
            }

            It "should reject a URL whose first part only starts with the domain" {
                $environment = New-Environment
                $environment.url = 'https://contoso-dev2.crm11.dynamics.com'

                Test-Environment $environment

                $errors | Should -HaveCount 1
                $errors[0] | Should -BeLike "'ppEnvironment.url' must start with 'https://contoso-dev.'*"
            }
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

    Context 'ppEnvironment audit settings' {
        It 'should accept the retention <value>' -ForEach @(
            @{ Value = -1 }
            @{ Value = 1 }
            @{ Value = '365000' }
        ) {
            $environment = New-Environment
            $environment.auditRetentionDays = $value

            Test-Environment $environment

            $errors | Should -BeNullOrEmpty
            $result.auditRetentionDays | Should -Be ([int] $value)
        }

        It 'should reject the retention <value>' -ForEach @(
            @{ Value = -2; Expected = "'ppEnvironment.auditRetentionDays'*" }
            @{ Value = 365001; Expected = "'ppEnvironment.auditRetentionDays'*" }
            @{ Value = 0; Expected = "'ppEnvironment.auditRetentionDays' can't be 0. Give a number of days from 1 to 365000, or -1 to keep the audit logs forever." }
        ) {
            $environment = New-Environment
            $environment.auditRetentionDays = $value

            Test-Environment $environment

            $errors | Should -HaveCount 1
            $errors[0] | Should -BeLike $expected
        }

        It 'should reject user access logging when auditing is off' {
            $environment = New-Environment
            $environment.auditEnabled = 'false'
            $environment.auditUserAccess = 'true'

            Test-Environment $environment

            $errors | Should -Be @("'ppEnvironment.auditUserAccess' can't be true when 'ppEnvironment.auditEnabled' is false, because Dataverse logs user access only when auditing is on.")
        }

        It 'should accept user access logging when auditing is on, or not set' -ForEach @(
            @{ AuditEnabled = $true }
            @{ AuditEnabled = $null }
        ) {
            $environment = New-Environment
            $environment.auditEnabled = $auditEnabled
            $environment.auditUserAccess = $true

            Test-Environment $environment

            $errors | Should -BeNullOrEmpty
        }
    }

    Context 'ppBillingPolicy' {
        It 'should accept a policy without a subscription ID' {
            Test-BillingPolicy (New-BillingPolicy)

            $errors | Should -BeNullOrEmpty
            $result.name | Should -Be 'Contoso PAYG'
            $result.subscriptionId | Should -BeNullOrEmpty
        }

        It 'should require the name, location and resource group' {
            Test-BillingPolicy @{}

            $errors | Should -Be @("'ppBillingPolicy.location' is required.", "'ppBillingPolicy.name' is required.", "'ppBillingPolicy.resourceGroup' is required.")
        }

        It 'should accept the subscription ID <Value>' -ForEach @(
            @{ Value = '00000000-0000-0000-0000-000000000001' }
            @{ Value = 'ABCDEF01-2345-6789-abcd-ef0123456789' }
        ) {
            $policy = New-BillingPolicy
            $policy.subscriptionId = $value

            Test-BillingPolicy $policy

            $errors | Should -BeNullOrEmpty
        }

        It "should reject the subscription ID '<value>'" -ForEach @(
            @{ Value = 'contoso' }
            @{ Value = '00000000-0000-0000-0000-00000000000' }
            @{ Value = '{00000000-0000-0000-0000-000000000001}' }
        ) {
            $policy = New-BillingPolicy
            $policy.subscriptionId = $value

            Test-BillingPolicy $policy

            $errors | Should -HaveCount 1
            $errors[0] | Should -BeLike "'ppBillingPolicy.subscriptionId'*an Azure subscription ID*"
        }

        It "should accept the resource group '<value>'" -ForEach @(
            @{ Value = 'r' }
            @{ Value = 'Contoso_Billing-rg.(uk)' }
            @{ Value = 'a' * 90 }
        ) {
            $policy = New-BillingPolicy
            $policy.resourceGroup = $value

            Test-BillingPolicy $policy

            $errors | Should -BeNullOrEmpty
        }

        It "should reject the resource group '<value>'" -ForEach @(
            @{ Value = 'contoso.' }
            @{ Value = 'contoso billing' }
            @{ Value = 'a' * 91 }
        ) {
            $policy = New-BillingPolicy
            $policy.resourceGroup = $value

            Test-BillingPolicy $policy

            $errors | Should -HaveCount 1
            $errors[0] | Should -BeLike "'ppBillingPolicy.resourceGroup'*an Azure resource group name*"
        }

        It "should reject the location '<value>'" -ForEach @(
            @{ Value = 'UK South' }
            @{ Value = 'UnitedKingdom' }
        ) {
            $policy = New-BillingPolicy
            $policy.location = $value

            Test-BillingPolicy $policy

            $errors | Should -HaveCount 1
            $errors[0] | Should -BeLike "'ppBillingPolicy.location'*a region name in lowercase letters*"
        }
    }

    Context 'ppSolutions' {
        It 'should accept a solution with only a name, and set the defaults' {
            Test-Solutions @(@{ name = 'Contoso' })

            $errors | Should -BeNullOrEmpty
            $result | Should -HaveCount 1
            $result[0].name | Should -Be 'Contoso'
            $result[0].packageType | Should -BeNullOrEmpty
            $result[0].upgrade | Should -BeTrue
            $result[0].skipLowerVersion | Should -BeTrue
            $result[0].activatePlugins | Should -BeTrue
            $result[0].publishChanges | Should -BeNullOrEmpty
            $result[0].forceOverwrite | Should -BeFalse
        }

        It 'should accept every setting, and convert true/false text from environment variables' {
            Test-Solutions @(@{ name = 'Contoso'; packageType = 'unmanaged'; upgrade = 'false'; skipLowerVersion = 'no'; activatePlugins = '0'; publishChanges = 'yes'; forceOverwrite = 'on' })

            $errors | Should -BeNullOrEmpty
            $result[0].packageType | Should -BeExactly 'Unmanaged'
            $result[0].upgrade | Should -BeFalse
            $result[0].skipLowerVersion | Should -BeFalse
            $result[0].activatePlugins | Should -BeFalse
            $result[0].publishChanges | Should -BeTrue
            $result[0].forceOverwrite | Should -BeTrue
        }

        It 'should require a name for each solution, and report its position' {
            Test-Solutions @(@{ name = 'Contoso' }, @{ packageType = 'Managed' })

            $errors | Should -Be @("'ppSolutions[1].name' is required.")
        }

        It 'should report an empty item' {
            Test-Solutions @(@{ name = 'Contoso' }, $null)

            $errors | Should -Be @("'ppSolutions[1]' is required.")
        }

        It 'should reject a package type of Both, and an unknown setting' {
            Test-Solutions @(@{ name = 'Contoso'; packageType = 'Both'; overwrite = $true })

            $errors | Should -HaveCount 2
            $errors | Should -Contain "'ppSolutions[0].packageType' is 'Both'. It must be one of: Managed, Unmanaged."
        }
    }
}
