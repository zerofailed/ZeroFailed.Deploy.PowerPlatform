# <copyright file="Assert-PowerPlatformEnvironment.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1

    # Make other functions available for mocking
    function _findPowerPlatformEnvironment { param ($Domain, [switch] $NumberedCopies) }
    function _getDataverseEnvironmentLocale { param ($EnvironmentUrl) }
    function _invokePac { param ([Parameter(ValueFromRemainingArguments)] $Arguments) }

    function New-Config {
        param ([hashtable] $Settings = @{})
        $config = @{
            displayName = 'Contoso Test'
            domain = 'contoso-test'
            type = 'Sandbox'
            region = 'unitedkingdom'
            language = 2057
            currency = 'GBP'
            isProduction = $false
            adoptExisting = $false
        }
        foreach ($key in $Settings.Keys) { $config[$key] = $Settings[$key] }
        $config
    }

    # An environment as the Power Platform API returns it. The property names are from the EnvironmentResponse in
    # https://learn.microsoft.com/rest/api/power-platform/environmentmanagement/environments/list-environments-for-user
    function New-Found {
        param ([hashtable] $Settings = @{})
        $found = @{
            id = 'env-1'
            displayName = 'Contoso Test'
            domainName = 'contoso-test'
            type = 'Sandbox'
            geo = 'unitedkingdom'
            url = 'https://contoso-test.crm11.dynamics.com/'
        }
        foreach ($key in $Settings.Keys) { $found[$key] = $Settings[$key] }
        $found
    }
}

Describe 'Assert-PowerPlatformEnvironment' {

    BeforeEach {
        Mock _invokePac {}
        Mock _getDataverseEnvironmentLocale { @{ Language = 2057; Currency = 'GBP' } }
        Mock Write-Warning {}
        Mock Start-Sleep {}
        Mock _findPowerPlatformEnvironment -ParameterFilter { $NumberedCopies } { , @() }
    }

    Context 'An environment that exists' {
        It 'should return the environment, with no changes, when it matches the configuration' {
            Mock _findPowerPlatformEnvironment { New-Found }

            $result = Assert-PowerPlatformEnvironment -Environment (New-Config)

            $result.Id | Should -Be 'env-1'
            $result.Url | Should -Be 'https://contoso-test.crm11.dynamics.com'
            $result.DisplayName | Should -Be 'Contoso Test'
            $result.Exists | Should -BeTrue
            $result.Changes | Should -HaveCount 0
            Should -Invoke _findPowerPlatformEnvironment -Times 1 -ParameterFilter { $Domain -eq 'contoso-test' }
            Should -Invoke _getDataverseEnvironmentLocale -Times 1 -ParameterFilter { $EnvironmentUrl -eq 'https://contoso-test.crm11.dynamics.com' }
            Should -Invoke _invokePac -Times 0
        }

        It 'should ignore case in the type and region' {
            Mock _findPowerPlatformEnvironment { New-Found @{ type = 'SANDBOX'; geo = 'UnitedKingdom' } }

            (Assert-PowerPlatformEnvironment -Environment (New-Config)).Changes | Should -HaveCount 0
        }

        It 'should accept a region that is the Azure region' {
            Mock _findPowerPlatformEnvironment { New-Found @{ geo = 'uk'; azureRegion = 'uksouth' } }

            (Assert-PowerPlatformEnvironment -Environment (New-Config @{ region = 'uksouth' })).Changes | Should -HaveCount 0
        }

        It 'should not retry reading the language of an environment that already existed' {
            Mock _findPowerPlatformEnvironment { New-Found }
            Mock _getDataverseEnvironmentLocale { throw 'Forbidden' }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } | Should -Throw 'Forbidden'
            Should -Invoke _getDataverseEnvironmentLocale -Times 1
        }

        It 'should warn, and report the differences as changes that would stop a real run, in what-if mode' {
            Mock _findPowerPlatformEnvironment { New-Found @{ geo = 'europe' } }

            $result = Assert-PowerPlatformEnvironment -Environment (New-Config) -WhatIfMode

            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Status | Should -Be 'WouldStop'
            $result.Changes[0].Description | Should -Be "region 'europe' to 'unitedkingdom'"
            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "The environment 'contoso-test' doesn't have the settings*A real run would stop here." }
        }

        It 'should compare only the settings that the configuration gives, and not read Dataverse without a language or currency' {
            Mock _findPowerPlatformEnvironment { New-Found @{ geo = 'europe' } }
            $config = New-Config @{ adoptExisting = $true }
            $config.Remove('region')
            $config.Remove('language')
            $config.Remove('currency')
            $config.Remove('displayName')

            (Assert-PowerPlatformEnvironment -Environment $config).Changes | Should -HaveCount 0
            Should -Invoke _getDataverseEnvironmentLocale -Times 0
        }

        It 'should throw, with every difference, when the environment is not adopted' {
            Mock _findPowerPlatformEnvironment { New-Found @{ type = 'Production'; geo = 'europe' } }
            Mock _getDataverseEnvironmentLocale { @{ Language = 1033; Currency = 'EUR' } }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } | Should -Throw ("The environment 'contoso-test' doesn't have the settings in the configuration, and the deployment can't change them:`n" +
                "- type: the environment has 'Production', and the configuration has 'Sandbox'`n" +
                "- region: the environment has 'europe', and the configuration has 'unitedkingdom'`n" +
                "- language: the environment has '1033', and the configuration has '2057'`n" +
                "- currency: the environment has 'EUR', and the configuration has 'GBP'`n" +
                "Correct the configuration, or set 'ppEnvironment.adoptExisting' to true to use the environment as it is.")
        }

        It 'should report the differences as changes it left as they are, when the environment is adopted' {
            Mock _findPowerPlatformEnvironment { New-Found @{ type = 'Developer' } }
            Mock _getDataverseEnvironmentLocale { @{ Language = 1033; Currency = 'GBP' } }

            $result = Assert-PowerPlatformEnvironment -Environment (New-Config @{ adoptExisting = $true })

            $result.Changes | Should -HaveCount 2
            $result.Changes.Status | Should -Be @('NotChanged', 'NotChanged')
            $result.Changes.Action | Should -Be @('Update', 'Update')
            $result.Changes.Target | Should -Be @("environment 'contoso-test'", "environment 'contoso-test'")
            $result.Changes.Description | Should -Be @("type 'Developer' to 'Sandbox'", "language '1033' to '2057'")
        }

        It 'should report a different display name as a change it left as it is' {
            Mock _findPowerPlatformEnvironment { New-Found @{ displayName = 'contoso test' } }

            $result = Assert-PowerPlatformEnvironment -Environment (New-Config)

            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Status | Should -Be 'NotChanged'
            $result.Changes[0].Description | Should -Be "display name 'contoso test' to 'Contoso Test', which the deployment can't change"
        }

        It 'should accept the URL in the configuration, ignoring case and a trailing slash' {
            Mock _findPowerPlatformEnvironment { New-Found }

            (Assert-PowerPlatformEnvironment -Environment (New-Config @{ url = 'https://CONTOSO-TEST.crm11.dynamics.com/' })).Url | Should -Be 'https://contoso-test.crm11.dynamics.com'
        }

        It 'should throw when the URL in the configuration is not the environment URL, even when it is adopted' {
            Mock _findPowerPlatformEnvironment { New-Found }

            { Assert-PowerPlatformEnvironment -Environment (New-Config @{ adoptExisting = $true; url = 'https://contoso-test.crm4.dynamics.com' }) } |
                Should -Throw "The environment 'contoso-test' has the URL 'https://contoso-test.crm11.dynamics.com', but 'ppEnvironment.url' is 'https://contoso-test.crm4.dynamics.com'."
        }

        It 'should throw when the environment has no Dataverse database' {
            Mock _findPowerPlatformEnvironment { New-Found @{ url = $null } }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } | Should -Throw "The environment 'contoso-test' has no Dataverse database, so the deployment can't use it."
        }
    }

    Context 'An environment that does not exist' {
        BeforeEach {
            $script:findCount = 0
            Mock _findPowerPlatformEnvironment -ParameterFilter { !$NumberedCopies } { $script:findCount++; $script:findCount -gt 1 ? (New-Found) : $null }
        }

        It 'should create the environment with pac, then check it and return it' {
            $result = Assert-PowerPlatformEnvironment -Environment (New-Config) -TimeoutMinutes 30

            Should -Invoke _invokePac -Times 1 -ParameterFilter {
                ($Arguments -join ' ') -eq 'admin create --name Contoso Test --domain contoso-test --type Sandbox --region unitedkingdom --language 2057 --currency GBP --max-async-wait-time 30'
            }
            Should -Invoke _findPowerPlatformEnvironment -Times 2 -ParameterFilter { !$NumberedCopies }
            Should -Invoke Start-Sleep -Times 0
            Should -Invoke _getDataverseEnvironmentLocale -Times 1
            $result.Url | Should -Be 'https://contoso-test.crm11.dynamics.com'
            $result.Exists | Should -BeTrue
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Action | Should -Be 'Create'
            $result.Changes[0].Status | Should -Be 'Changed'
            $result.Changes[0].Description | Should -Be "Sandbox, region 'unitedkingdom', language 2057, currency GBP"
        }

        It 'should return the change that it would make, in what-if mode' {
            $result = Assert-PowerPlatformEnvironment -Environment (New-Config) -WhatIfMode

            Should -Invoke _invokePac -Times 0
            $result.Id | Should -BeNullOrEmpty
            $result.Url | Should -BeNullOrEmpty
            $result.DisplayName | Should -Be 'Contoso Test'
            $result.Exists | Should -BeFalse
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Status | Should -Be 'WouldChange'
        }

        It 'should throw when the environment is adopted, even in what-if mode' {
            { Assert-PowerPlatformEnvironment -Environment (New-Config @{ adoptExisting = $true }) -WhatIfMode } |
                Should -Throw "'ppEnvironment.adoptExisting' is true, but there's no environment with the domain 'contoso-test' that the deployment can see.*"
            Should -Invoke _invokePac -Times 0
        }

        It 'should throw, rather than create the environment, when the configuration gives its URL, even in what-if mode' {
            { Assert-PowerPlatformEnvironment -Environment (New-Config @{ url = ' https://contoso-test.crm11.dynamics.com ' }) -WhatIfMode } |
                Should -Throw "'ppEnvironment.url' is 'https://contoso-test.crm11.dynamics.com', but there's no environment with the domain 'contoso-test' that the deployment can see. Check that the deployment's identity can see the environment. To let the deployment create the environment, remove 'ppEnvironment.url'."
            Should -Invoke _invokePac -Times 0
        }

        It "should throw without '<name>'" -ForEach @(
            @{ Name = 'displayName' }
            @{ Name = 'region' }
            @{ Name = 'language' }
            @{ Name = 'currency' }
        ) {
            $config = New-Config
            $config.Remove($Name)

            { Assert-PowerPlatformEnvironment -Environment $config } | Should -Throw "The deployment can't create the environment 'contoso-test' without 'ppEnvironment.$Name'."
            Should -Invoke _invokePac -Times 0
        }

        It 'should wait for the API to list the new environment with its URL' {
            Mock _findPowerPlatformEnvironment -ParameterFilter { !$NumberedCopies } {
                $script:findCount++
                switch ($script:findCount) { 1 { $null } 2 { $null } 3 { New-Found @{ url = '' } } default { New-Found } }
            }

            (Assert-PowerPlatformEnvironment -Environment (New-Config)).Url | Should -Be 'https://contoso-test.crm11.dynamics.com'
            Should -Invoke Start-Sleep -Times 2 -ParameterFilter { $Seconds -eq 30 }
        }

        It 'should throw when the API lists the new environment without a URL for 10 minutes' {
            Mock _findPowerPlatformEnvironment -ParameterFilter { !$NumberedCopies } { $script:findCount++; $script:findCount -gt 1 ? (New-Found @{ url = $null; state = 'NotReady' }) : $null }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } |
                Should -Throw "'pac admin create' created the environment 'contoso-test', but after 10 minutes the Power Platform API doesn't give its Dataverse URL. Its state is 'NotReady'. Run the deployment again when the environment is ready."
        }

        It 'should not retry reading the language of the new environment when access is denied' {
            Mock _getDataverseEnvironmentLocale { throw 'The Dataverse Web API returned 403 for GET https://x. No access.' }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } | Should -Throw '*returned 403 for*'
            Should -Invoke _getDataverseEnvironmentLocale -Times 1
        }

        It 'should throw when the API does not list the new environment after 10 minutes' {
            Mock _findPowerPlatformEnvironment -ParameterFilter { !$NumberedCopies } { $null }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } |
                Should -Throw "'pac admin create' reported success, but after 10 minutes the Power Platform API doesn't list an environment with the domain 'contoso-test'. Check the environments called 'Contoso Test'."
            Should -Invoke _findPowerPlatformEnvironment -Times 20 -ParameterFilter { !$NumberedCopies }
            Should -Invoke Start-Sleep -Times 19
        }

        It 'should throw, and name the environment, when pac created it with a numbered domain' {
            Mock _findPowerPlatformEnvironment -ParameterFilter { !$NumberedCopies } { $null }
            $script:copyCalls = 0
            Mock _findPowerPlatformEnvironment -ParameterFilter { $NumberedCopies } {
                $script:copyCalls++
                , @(if ($script:copyCalls -gt 1) { @{ id = 'env-9'; domainName = 'contoso-test1'; displayName = 'Contoso Test'; type = 'Sandbox' } })
            }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } |
                Should -Throw "'pac admin create' created the environment 'Contoso Test' with the domain 'contoso-test1' (ID env-9), because another environment already uses the domain 'contoso-test'.*"
            Should -Invoke _invokePac -Times 1
        }

        It 'should not create another environment when an earlier run made a numbered copy' {
            Mock _findPowerPlatformEnvironment -ParameterFilter { $NumberedCopies } { , @(@{ id = 'env-9'; domainName = 'contoso-test1'; displayName = 'Contoso Test'; type = 'Sandbox' }) }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) -WhatIfMode } |
                Should -Throw "There's no environment with the domain 'contoso-test', but there is an environment called 'Contoso Test' with the domain 'contoso-test1' (ID env-9).*"
            Should -Invoke _invokePac -Times 0
        }

        It 'should ignore a numbered domain with another display name or type' {
            Mock _findPowerPlatformEnvironment -ParameterFilter { $NumberedCopies } { , @(@{ id = 'env-8'; domainName = 'contoso-test2'; displayName = 'Contoso Test Two'; type = 'Sandbox' }, @{ id = 'env-9'; domainName = 'contoso-test3'; displayName = 'Contoso Test'; type = 'Production' }) }

            (Assert-PowerPlatformEnvironment -Environment (New-Config)).Changes[0].Status | Should -Be 'Changed'
        }

        It 'should retry reading the language of the new environment' {
            $script:localeCalls = 0
            Mock _getDataverseEnvironmentLocale { $script:localeCalls++; if ($script:localeCalls -lt 3) { throw 'Not ready' }; @{ Language = 2057; Currency = 'GBP' } }

            (Assert-PowerPlatformEnvironment -Environment (New-Config)).Changes[0].Status | Should -Be 'Changed'
            Should -Invoke _getDataverseEnvironmentLocale -Times 3
        }

        It 'should give up reading the language of the new environment after 10 attempts' {
            Mock _getDataverseEnvironmentLocale { throw 'Not ready' }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } | Should -Throw 'Not ready'
            Should -Invoke _getDataverseEnvironmentLocale -Times 10
        }

        It 'should throw when the new environment does not have the settings in the configuration' {
            Mock _getDataverseEnvironmentLocale { @{ Language = 1033; Currency = 'GBP' } }

            { Assert-PowerPlatformEnvironment -Environment (New-Config) } |
                Should -Throw "'pac admin create' created the environment 'contoso-test', but it doesn't have the settings in the configuration:`n- language: the environment has '1033', and the configuration has '2057'"
        }

        It 'should not report the display name of a new environment' {
            Mock _findPowerPlatformEnvironment -ParameterFilter { !$NumberedCopies } { $script:findCount++; $script:findCount -gt 1 ? (New-Found @{ displayName = 'Other' }) : $null }

            (Assert-PowerPlatformEnvironment -Environment (New-Config)).Changes | Should -HaveCount 1
        }
    }

    It 'should throw when the configuration has no <name>' -ForEach @(
        @{ Name = 'domain' }
        @{ Name = 'type' }
    ) {
        $config = New-Config
        $config.Remove($Name)

        { Assert-PowerPlatformEnvironment -Environment $config } | Should -Throw "'ppEnvironment' must have 'domain' and 'type'."
    }
}
