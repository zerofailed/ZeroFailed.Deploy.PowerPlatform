# <copyright file="Assert-DataverseAuditSettings.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, $Headers, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'

    function New-Config {
        param ([hashtable] $Settings = @{})
        $config = @{ domain = 'contoso-test'; type = 'Sandbox'; isProduction = $false; adoptExisting = $false; auditEnabled = $true; auditRetentionDays = $null; auditUserAccess = $null }
        foreach ($key in $Settings.Keys) { $config[$key] = $Settings[$key] }
        $config
    }

    # The organization record. The column names are from
    # https://learn.microsoft.com/power-apps/developer/data-platform/auditing/configure
    function New-Organization {
        param ([hashtable] $Settings = @{})
        $organization = @{ organizationid = 'org-1'; isauditenabled = $false; auditretentionperiodv2 = 30; isuseraccessauditenabled = $false }
        foreach ($key in $Settings.Keys) { $organization[$key] = $Settings[$key] }
        @{ value = @($organization) }
    }
}

Describe 'Assert-DataverseAuditSettings' {

    BeforeEach {
        Mock Write-Warning {}
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'PATCH' } {}
    }

    It 'should do nothing, without reading the environment, when no audit setting is set' {
        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditEnabled = $null })

        $result.Changes | Should -HaveCount 0
        Should -Invoke _invokeDataverseWebApi -Times 0
    }

    It 'should read the organization record, and do nothing when it matches' {
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isauditenabled = $true; auditretentionperiodv2 = -1; isuseraccessauditenabled = $true } }

        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditRetentionDays = -1; auditUserAccess = $true })

        $result.Changes | Should -HaveCount 0
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $Path -eq 'organizations?$select=organizationid,isauditenabled,auditretentionperiodv2,isuseraccessauditenabled'
        }
        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -eq 'PATCH' }
    }

    It 'should update every setting that differs in one request, and report each one' {
        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditRetentionDays = 90; auditUserAccess = $true })

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $Method -eq 'PATCH' -and $Path -eq 'organizations(org-1)' -and $Headers['If-Match'] -eq '*' -and
            $Body.Count -eq 3 -and $Body.isauditenabled -eq $true -and $Body.auditretentionperiodv2 -eq 90 -and $Body.isuseraccessauditenabled -eq $true
        }
        $result.Changes | Should -HaveCount 3
        $result.Changes.Description | Should -Be @('auditing: off to on', 'audit retention: 30 days to 90 days', 'user access logging: off to on')
        $result.Changes.Status | Should -Be @('Changed', 'Changed', 'Changed')
        $result.Changes[0].Target | Should -Be "audit settings of the environment 'contoso-test'"
        $result.Changes[0].Action | Should -Be 'Update'
    }

    It 'should update only the settings that differ' {
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isauditenabled = $true } }

        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditRetentionDays = -1 })

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'PATCH' -and $Body.Count -eq 1 -and $Body.auditretentionperiodv2 -eq -1 }
        $result.Changes.Description | Should -Be 'audit retention: 30 days to forever'
    }

    It 'should treat a column without a value as different' {
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isauditenabled = $null; auditretentionperiodv2 = $null } }

        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditRetentionDays = 30 })

        $result.Changes.Description | Should -Be @('auditing: not set to on', 'audit retention: not set to 30 days')
    }

    It 'should report the changes in what-if mode, without making them' {
        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config) -WhatIfMode

        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -eq 'PATCH' }
        $result.Changes[0].Status | Should -Be 'WouldChange'
    }

    It 'should reduce auditing in an environment that is not a production environment, <description>' -ForEach @(
        @{ Description = 'turning auditing off'; Settings = @{ auditEnabled = $false }; Organization = @{ isauditenabled = $true } }
        @{ Description = 'with a shorter retention'; Settings = @{ auditRetentionDays = 7 }; Organization = @{ isauditenabled = $true } }
        @{ Description = 'adopted, too'; Settings = @{ auditEnabled = $false; adoptExisting = $true }; Organization = @{ isauditenabled = $true } }
    ) {
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization $organization }

        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config $settings)

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'PATCH' }
        $result.Changes[0].Status | Should -Be 'Changed'
    }

    Context 'A production environment' {

        It 'should throw without AllowDestructive when the change reduces auditing, <description>' -ForEach @(
            @{ Description = 'turning auditing off'; Settings = @{ auditEnabled = $false }; Organization = @{ isauditenabled = $true } }
            @{ Description = 'turning user access logging off'; Settings = @{ auditUserAccess = $false }; Organization = @{ isauditenabled = $true; isuseraccessauditenabled = $true } }
            @{ Description = 'a shorter retention'; Settings = @{ auditRetentionDays = 7 }; Organization = @{ isauditenabled = $true } }
            @{ Description = 'a retention that ends, from forever'; Settings = @{ auditRetentionDays = 365000 }; Organization = @{ isauditenabled = $true; auditretentionperiodv2 = -1 } }
        ) {
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization $organization }
            $settings.isProduction = $true

            { Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config $settings) } |
                Should -Throw "*reduce the auditing of the production environment 'contoso-test'*PowerPlatformAllowDestructive*"
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -eq 'PATCH' }
        }

        It 'should reduce auditing with AllowDestructive' {
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isauditenabled = $true } }

            $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditEnabled = $false; isProduction = $true }) -AllowDestructive

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'PATCH' -and $Body.isauditenabled -eq $false }
            $result.Changes[0].Description | Should -Be 'auditing: on to off'
        }

        It 'should report changes that would stop a real run in what-if mode' {
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isauditenabled = $true } }

            $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditEnabled = $false; auditRetentionDays = 90; isProduction = $true }) -WhatIfMode

            $result.Changes.Status | Should -Be @('WouldStop', 'WouldStop')
        }

        It 'should increase auditing without AllowDestructive' {
            $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditRetentionDays = -1; isProduction = $true })

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'PATCH' }
            $result.Changes.Status | Should -Be @('Changed', 'Changed')
        }
    }

    Context 'An environment that the deployment would create' {

        It 'should report each setting in the configuration, without reading anything' {
            $result = Assert-DataverseAuditSettings -EnvironmentUrl '' -Environment (New-Config @{ auditRetentionDays = -1; auditUserAccess = $false }) -NewEnvironment -WhatIfMode

            Should -Invoke _invokeDataverseWebApi -Times 0
            $result.Changes.Description | Should -Be @('auditing: on', 'audit retention: forever', 'user access logging: off')
            $result.Changes.Status | Should -Be @('WouldChange', 'WouldChange', 'WouldChange')
        }

        It 'should throw outside what-if mode' {
            { Assert-DataverseAuditSettings -Environment (New-Config) -NewEnvironment } |
                Should -Throw "The environment 'contoso-test' doesn't exist, so the deployment can't set its audit settings."
        }
    }

    It 'should throw without the URL' {
        { Assert-DataverseAuditSettings -EnvironmentUrl ' ' -Environment (New-Config) } | Should -Throw "The deployment needs the URL of the environment 'contoso-test' to check its audit settings."
    }

    It 'should throw when there is no organization record, because <description>' -ForEach @(
        @{ Description = 'the list is empty'; Response = @{ value = @() } }
        @{ Description = 'there is no response'; Response = $null }
        @{ Description = 'the record has no ID'; Response = @{ value = @(@{ isauditenabled = $true }) } }
    ) {
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { $response }

        { Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config) } |
            Should -Throw "The Dataverse Web API of $url returned no organization record, so the deployment can't check the environment's audit settings."
    }

    It 'should name the environment by its URL in the change when there is no domain' {
        $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ domain = $null })

        $result.Changes[0].Target | Should -Be "audit settings of the environment '$url'"
    }

    It 'should name the environment by its URL in a message when there is no domain' {
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isauditenabled = $true } }

        { Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ domain = $null; auditEnabled = $false; isProduction = $true; type = 'Production' }) } |
            Should -Throw "*the production environment '$url'*"
    }

    Context 'User access logging without auditEnabled in the configuration' {

        It 'should throw, without changing anything, when auditing is off in the environment' {
            { Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditEnabled = $null; auditUserAccess = $true }) } |
                Should -Throw "'ppEnvironment.auditUserAccess' is true, but auditing is off in the environment 'contoso-test', and Dataverse logs user access only when auditing is on. Set 'ppEnvironment.auditEnabled' to true."
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -eq 'PATCH' }
        }

        It 'should turn user access logging on when auditing is on in the environment' {
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isauditenabled = $true } }

            $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditEnabled = $null; auditUserAccess = $true })

            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Description | Should -Be 'user access logging: off to on'
        }

        It 'should not check auditing when user access logging is turned off' {
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' } { New-Organization @{ isuseraccessauditenabled = $true } }

            $result = Assert-DataverseAuditSettings -EnvironmentUrl $url -Environment (New-Config @{ auditEnabled = $null; auditUserAccess = $false })

            $result.Changes[0].Description | Should -Be 'user access logging: on to off'
        }
    }
}
