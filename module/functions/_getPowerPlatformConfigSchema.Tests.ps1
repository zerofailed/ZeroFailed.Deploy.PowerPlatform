# <copyright file="_getPowerPlatformConfigSchema.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_testConfigValue.ps1
    . $PSScriptRoot/_describeConfigValue.ps1
    . $PSScriptRoot/_isConfigNumber.ps1
    . $PSScriptRoot/_resolveAzureBlobLocation.ps1

    function Test-Setting {
        param ([string] $Name, [object] $Value)
        $script:errors = [System.Collections.Generic.List[string]]::new()
        $schema = (_getPowerPlatformConfigSchema)[$Name]
        $script:result = _testConfigValue -Value $Value -Schema $schema -Path $Name -Errors $script:errors
    }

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

    function Test-List {
        param ([string] $Name, [object[]] $Items)
        $script:errors = [System.Collections.Generic.List[string]]::new()
        $schema = (_getPowerPlatformConfigSchema)[$Name]
        $script:result = _testConfigValue -Value $Items -Schema $schema -Path $Name -Errors $script:errors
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

    It 'should cover ppEnvironment, ppBillingPolicy, ppSolutions, entraGroups, dataverseTeams, applicationUsers, rolePrivileges, dataTables, dataStorage, dataRestore and smokeTests' {
        @((_getPowerPlatformConfigSchema).Keys | Sort-Object) | Should -Be @('applicationUsers', 'dataRestore', 'dataStorage', 'dataTables', 'dataverseTeams', 'entraGroups', 'ppBillingPolicy', 'ppEnvironment', 'ppSolutions', 'rolePrivileges', 'smokeTests')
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

    Context 'entraGroups' {
        It 'should accept a group with a name, a description and a mail nickname' {
            Test-List entraGroups @(@{ name = 'Contoso makers'; description = 'Makers'; mailNickname = 'contoso_makers-1' }, @{ name = 'Contoso stewards' })

            $errors | Should -BeNullOrEmpty
            $result | Should -HaveCount 2
        }

        It 'should reject a group without a name, and a mail nickname with <description>' -ForEach @(
            @{ Description = 'a full stop'; Nickname = 'contoso.makers' }
            @{ Description = 'a space'; Nickname = 'contoso makers' }
            @{ Description = '65 characters'; Nickname = ('a' * 65) }
        ) {
            Test-List entraGroups @(@{ name = 'Contoso makers'; mailNickname = $nickname }, @{ description = 'x' })

            $errors | Should -HaveCount 2
            $errors | Should -Contain "'entraGroups[1].name' is required."
            $errors | Where-Object { $_ -like "'entraGroups``[0``].mailNickname'*1 to 64 letters, digits, hyphens and underscores*" } | Should -HaveCount 1
        }

        It 'should reject two groups with the same name, ignoring case and spaces' {
            Test-List entraGroups @(@{ name = 'Contoso makers' }, @{ name = ' contoso MAKERS' })

            $errors | Should -Be @("'entraGroups' has 2 groups named 'Contoso makers'. Each group must have a name that no other group in the list has.")
        }
    }

    Context 'dataverseTeams' {
        It 'should accept a team, and set the membership type to Members' {
            Test-List dataverseTeams @(@{ name = 'Makers'; entraGroup = 'Contoso makers'; roles = @('Environment Maker', 'Basic User') })

            $errors | Should -BeNullOrEmpty
            $result[0].membershipType | Should -BeExactly 'Members'
            $result[0].roles | Should -Be @('Environment Maker', 'Basic User')
        }

        It 'should accept a team without roles, and with an empty list of roles' {
            Test-List dataverseTeams @(@{ name = 'A'; entraGroup = 'G' }, @{ name = 'B'; entraGroup = 'G'; membershipType = 'owners'; roles = @() })

            $errors | Should -BeNullOrEmpty
            $result[0].roles | Should -BeNullOrEmpty
            $result[1].membershipType | Should -BeExactly 'Owners'
            , $result[1].roles | Should -BeOfType [object[]]
        }

        It 'should reject a team without a name or group, an unknown membership type and a blank role' {
            Test-List dataverseTeams @(@{ membershipType = 'Everyone'; roles = @('') })

            $errors | Should -Contain "'dataverseTeams[0].name' is required."
            $errors | Should -Contain "'dataverseTeams[0].entraGroup' is required."
            $errors | Should -Contain "'dataverseTeams[0].membershipType' is 'Everyone'. It must be one of: Members, Owners, Guests, MembersAndGuests."
            $errors | Should -Contain "'dataverseTeams[0].roles[0]' is required."
        }

        It 'should reject two teams with the same name' {
            Test-List dataverseTeams @(@{ name = 'Makers'; entraGroup = 'A' }, @{ name = 'makers'; entraGroup = 'B' })

            $errors | Should -Be @("'dataverseTeams' has 2 teams named 'Makers'. Each team must have a name that no other team in the list has.")
        }

        It 'should reject two teams for the same group and membership type, but accept two membership types' {
            Test-List dataverseTeams @(
                @{ name = 'A'; entraGroup = 'Contoso makers' }
                @{ name = 'B'; entraGroup = 'contoso makers'; membershipType = 'Members' }
                @{ name = 'C'; entraGroup = 'Contoso makers'; membershipType = 'Owners' }
            )

            $errors | Should -Be @("'dataverseTeams' has 2 teams for the group 'Contoso makers' with the membership type 'Members'. A group can have only one team for each membership type.")
        }
    }

    Context 'applicationUsers' {
        It 'should accept a user with a client ID, a name and roles, and a user without roles' {
            Test-List applicationUsers @(
                @{ appId = '00000000-0000-0000-0000-00000000000a'; name = 'Contoso pipeline'; roles = @('System Customizer') }
                @{ appId = '00000000-0000-0000-0000-00000000000B' }
            )

            $errors | Should -BeNullOrEmpty
            $result[0].roles | Should -Be @('System Customizer')
            $result[1].roles | Should -BeNullOrEmpty
        }

        It 'should reject a user without a client ID, a client ID that is not a GUID and a blank role' {
            Test-List applicationUsers @(@{ name = 'A' }, @{ appId = 'contoso-pipeline'; roles = @(' ') })

            $errors | Should -HaveCount 3
            $errors | Should -Contain "'applicationUsers[0].appId' is required."
            $errors | Where-Object { $_ -like "'applicationUsers``[1``].appId' is 'contoso-pipeline'. It must be the client ID of an Entra ID application*" } | Should -HaveCount 1
            $errors | Should -Contain "'applicationUsers[1].roles[0]' is required."
        }

        It 'should reject two users for the same application' {
            $appId = '00000000-0000-0000-0000-00000000000a'
            Test-List applicationUsers @(@{ appId = $appId; name = 'A' }, @{ appId = $appId; name = 'B' })

            $errors | Should -Be @("'applicationUsers' has 2 users for the application '$appId'. Each application can have only one application user.")
        }
    }

    Context 'rolePrivileges' {
        It 'should accept a role with privileges, and give each depth the spelling from the schema' {
            Test-List rolePrivileges @(@{ role = 'Auditor'; privileges = @(@{ name = 'prvReadRecordAuditHistory'; depth = 'global' }, @{ name = 'prvReadAuditSummary'; depth = 'None' }) })

            $errors | Should -BeNullOrEmpty
            $result[0].privileges[0].depth | Should -BeExactly 'Global'
        }

        It 'should reject a role without a name or privileges, and a privilege without a name or with an unknown depth' {
            Test-List rolePrivileges @(@{ privileges = @(@{ depth = 'Organization' }) }, @{ role = 'Auditor' })

            $errors | Should -Contain "'rolePrivileges[0].role' is required."
            $errors | Should -Contain "'rolePrivileges[0].privileges[0].name' is required."
            $errors | Should -Contain "'rolePrivileges[0].privileges[0].depth' is 'Organization'. It must be one of: Basic, Local, Deep, Global, None."
            $errors | Should -Contain "'rolePrivileges[1].privileges' is required."
        }

        It 'should reject a role that is listed twice, and a privilege that is listed twice for a role' {
            Test-List rolePrivileges @(
                @{ role = 'Auditor'; privileges = @(@{ name = 'prvA'; depth = 'Global' }, @{ name = 'prvA'; depth = 'Local' }) }
                @{ role = 'auditor'; privileges = @(@{ name = 'prvB'; depth = 'Global' }) }
                @{ role = 'Reader'; privileges = @(@{ name = 'prvA'; depth = 'Global' }) }
            )

            $errors | Should -HaveCount 2
            $errors | Should -Contain "'rolePrivileges' has 2 items for the role 'Auditor'. List each role once, with all its privileges."
            $errors | Should -Contain "'rolePrivileges' lists the privilege 'prvA' 2 times for the role 'Auditor'. List each privilege once."
        }
    }

    Context 'dataTables' {
        It 'should accept a table as a name, or as a hashtable with a filter' {
            Test-List dataTables @('account', @{ name = 'contoso_product'; filter = 'statecode eq 0' }, @{ name = 'contact' })

            $errors | Should -BeNullOrEmpty
            $result | Should -HaveCount 3
            $result[0].name | Should -BeExactly 'account'
            $result[0].filter | Should -BeNullOrEmpty
            $result[1].filter | Should -BeExactly 'statecode eq 0'
            $result[2].name | Should -BeExactly 'contact'
        }

        It 'should reject a name that is not a logical name, a missing name, and an unknown setting' {
            Test-List dataTables @('Account', @{ filter = 'statecode eq 0' }, @{ name = 'contact'; columns = 'name' })

            $errors | Should -HaveCount 3
            $errors | Where-Object { $_ -like "'dataTables``[0``].name' is 'Account'. It must be a table's logical name*" } | Should -HaveCount 1
            $errors | Should -Contain "'dataTables[1].name' is required."
            $errors | Should -Contain "'dataTables[2].columns' isn't a known setting. The known settings are: filter, name."
        }

        It 'should reject a table that is listed twice, in either form' {
            Test-List dataTables @('account', @{ name = 'account'; filter = 'statecode eq 0' })

            $errors | Should -Be @("'dataTables' lists the table 'account' 2 times. List each table once.")
        }
    }

    Context 'dataStorage' {
        It 'should accept a container URL, with or without a prefix' -ForEach @(
            @{ Prefix = $null }
            @{ Prefix = 'contoso/prod' }
        ) {
            Test-Setting dataStorage @{ containerUrl = 'https://contosodata.blob.core.windows.net/backups'; prefix = $Prefix }

            $errors | Should -BeNullOrEmpty
            $result.containerUrl | Should -BeExactly 'https://contosodata.blob.core.windows.net/backups'
            $result.prefix | Should -Be $Prefix
        }

        It 'should require the container URL' {
            Test-Setting dataStorage @{ prefix = 'prod' }

            $errors | Should -Be @("'dataStorage.containerUrl' is required.")
        }

        It 'should reject <Description>' -ForEach @(
            @{ Description = 'a container URL with a SAS token'; Value = @{ containerUrl = 'https://contosodata.blob.core.windows.net/backups?sig=x' }; Expected = "'dataStorage': The container URL 'https://contosodata.blob.core.windows.net/backups?sig=x' isn't valid.*" }
            @{ Description = 'a prefix that ends with a dot'; Value = @{ containerUrl = 'https://contosodata.blob.core.windows.net/backups'; prefix = 'prod.' }; Expected = "'dataStorage': The prefix 'prod.' isn't valid.*" }
        ) {
            Test-Setting dataStorage $Value

            $errors | Should -HaveCount 1
            $errors[0] | Should -BeLike $Expected
        }
    }

    Context 'dataRestore' {
        It 'should accept sign-in names and client IDs, and leave custom logic off by default' {
            $userId = '00000000-0000-0000-0000-00000000000a'
            Test-Setting dataRestore @{ defaultOwner = ' restore@contoso.com '; ownerMap = @{ $userId = '00000000-0000-0000-0000-00000000000B' } }

            $errors | Should -BeNullOrEmpty
            $result.defaultOwner | Should -BeExactly 'restore@contoso.com'
            $result.ownerMap[$userId].user | Should -BeExactly '00000000-0000-0000-0000-00000000000B'
            $result.ownerMap[$userId].team | Should -BeNullOrEmpty
            $result.runCustomLogic | Should -BeFalse
        }

        It 'should accept a team, or a user as a hashtable' {
            Test-Setting dataRestore @{ ownerMap = @{ '00000000-0000-0000-0000-00000000000a' = @{ team = 'Contoso makers' }; '00000000-0000-0000-0000-00000000000b' = @{ user = 'a@contoso.com' } } }

            $errors | Should -BeNullOrEmpty
            $result.ownerMap['00000000-0000-0000-0000-00000000000a'].team | Should -BeExactly 'Contoso makers'
            $result.ownerMap['00000000-0000-0000-0000-00000000000b'].user | Should -BeExactly 'a@contoso.com'
        }

        It 'should reject an owner that has <Case>' -ForEach @(
            @{ Case = 'both a user and a team'; Owner = @{ user = 'a@contoso.com'; team = 'Makers' } }
            @{ Case = 'neither'; Owner = @{} }
        ) {
            Test-Setting dataRestore @{ ownerMap = @{ '00000000-0000-0000-0000-00000000000a' = $Owner } }

            $errors | Should -Be @("Each owner in 'dataRestore.ownerMap' must be a user, or a hashtable with 'user' or 'team', but not both.")
        }

        It 'should reject an owner that is neither a sign-in name nor a GUID, and a key that is not a GUID' {
            Test-Setting dataRestore @{ defaultOwner = 'Restore User'; ownerMap = @{ 'someone@contoso.com' = 'a@contoso.com'; '00000000-0000-0000-0000-00000000000a' = ' ' }; runCustomLogic = 'yes' }

            $errors | Should -HaveCount 3
            $errors | Where-Object { $_ -like "'dataRestore.defaultOwner' is 'Restore User'. It must be a user's sign-in name*" } | Should -HaveCount 1
            $errors | Where-Object { $_ -like "'dataRestore.ownerMap' has the key 'someone@contoso.com'. Each key must be the ID of a user or team in the data*" } | Should -HaveCount 1
            $errors | Should -Contain "'dataRestore.ownerMap['00000000-0000-0000-0000-00000000000a']' is required."
        }
    }

    Context 'smokeTests' {
        It 'should accept tables as names or hashtables, and apps, and set the minimum to 0' {
            Test-Setting smokeTests @{ tables = @('contoso_product', @{ name = 'contoso_category'; minimumRecords = '3' }); apps = @(' contoso_Products ') }

            $errors | Should -BeNullOrEmpty
            $result.tables[0].name | Should -BeExactly 'contoso_product'
            $result.tables[0].minimumRecords | Should -Be 0
            $result.tables[1].minimumRecords | Should -Be 3
            $result.apps | Should -Be @('contoso_Products')
        }

        It 'should reject a table that is not a logical name, a minimum out of range, and a blank app' {
            Test-Setting smokeTests @{ tables = @('Contoso', @{ name = 'contoso_category'; minimumRecords = 5001 }); apps = @(' ') }

            $errors | Should -HaveCount 3
            $errors | Where-Object { $_ -like "'smokeTests.tables``[0``].name' is 'Contoso'. It must be a table's logical name*" } | Should -HaveCount 1
            $errors | Should -Contain "'smokeTests.tables[1].minimumRecords' is 5001. It must be from 0 to 5000."
            $errors | Should -Contain "'smokeTests.apps[0]' is required."
        }

        It 'should reject a table or an app that is listed twice' {
            Test-Setting smokeTests @{ tables = @('contoso_product', @{ name = 'contoso_product'; minimumRecords = 1 }); apps = @('a', 'a') }

            $errors | Should -HaveCount 2
            $errors | Should -Contain "'smokeTests.tables' lists the table 'contoso_product' 2 times. List each table once."
            $errors | Should -Contain "'smokeTests.apps' lists the app 'a' 2 times. List each app once."
        }
    }
}
