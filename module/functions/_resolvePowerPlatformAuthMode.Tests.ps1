# <copyright file="_resolvePowerPlatformAuthMode.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Placeholder IDs, not real ones
    $tenantId = '00000000-0000-0000-0000-000000000001'
    $clientId = '00000000-0000-0000-0000-000000000002'
}

Describe '_resolvePowerPlatformAuthMode' {

    BeforeAll {
        # What a CI job sets when it can request an OIDC token
        $gitHubJob = @{ GITHUB_ACTIONS = 'true'; ACTIONS_ID_TOKEN_REQUEST_URL = 'https://token.example.invalid'; ACTIONS_ID_TOKEN_REQUEST_TOKEN = 'placeholder' }
        $azurePipelinesJob = @{ TF_BUILD = 'True'; PAC_ADO_ID_TOKEN_REQUEST_URL = 'https://token.example.invalid'; PAC_ADO_ID_TOKEN_REQUEST_TOKEN = 'placeholder' }
    }

    Context "With 'Auto'" {
        It 'should choose <expected> <where>' -ForEach @(
            @{ Where = 'in GitHub Actions'; Job = 'gitHub'; Expected = 'GitHubFederated' }
            @{ Where = 'in Azure Pipelines'; Job = 'azurePipelines'; Expected = 'AzureDevOpsFederated' }
        ) {
            $environment = $Job -eq 'gitHub' ? $gitHubJob : $azurePipelinesJob

            _resolvePowerPlatformAuthMode -AuthMode Auto -TenantId $tenantId -ClientId $clientId -Environment $environment | Should -Be $Expected
        }

        It "should choose DeviceCode on a local computer, where CI is '<ci>'" -ForEach @(
            @{ CI = $null }
            @{ CI = 'false' }
            @{ CI = '0' }
            @{ CI = '' }
        ) {
            _resolvePowerPlatformAuthMode -AuthMode Auto -Environment @{ CI = $CI } | Should -Be 'DeviceCode'
        }

        It "should throw in a CI system that it does not recognise, which sets <variable>" -ForEach @(
            @{ Variable = 'CI'; Value = 'true' }
            @{ Variable = 'CI'; Value = 'TRUE' }
            @{ Variable = 'CI'; Value = '1' }
            @{ Variable = 'JENKINS_URL'; Value = 'https://jenkins.example.invalid' }
            @{ Variable = 'TEAMCITY_VERSION'; Value = '2026.1' }
            @{ Variable = 'BUILDKITE'; Value = 'true' }
            @{ Variable = 'CODEBUILD_BUILD_ID'; Value = 'build:1' }
        ) {
            { _resolvePowerPlatformAuthMode -AuthMode Auto -Environment @{ $Variable = $Value } } |
                Should -Throw "*CI system that 'Auto' doesn't recognise*Set 'PowerPlatformAuthMode' to 'GitHubFederated', 'AzureDevOpsFederated', 'ManagedIdentity' or 'Existing'."
        }

        It "should throw in GitHub Actions without the permission 'id-token: write'" {
            { _resolvePowerPlatformAuthMode -AuthMode Auto -TenantId $tenantId -ClientId $clientId -Environment @{ GITHUB_ACTIONS = 'true' } } |
                Should -Throw "*'ACTIONS_ID_TOKEN_REQUEST_URL' and 'ACTIONS_ID_TOKEN_REQUEST_TOKEN' aren't set*'id-token: write'*"
        }

        It 'should throw in Azure Pipelines when the job does not pass the token variables to pac' {
            { _resolvePowerPlatformAuthMode -AuthMode Auto -TenantId $tenantId -ClientId $clientId -Environment @{ TF_BUILD = 'True' } } |
                Should -Throw "*'PAC_ADO_ID_TOKEN_REQUEST_URL' and 'PAC_ADO_ID_TOKEN_REQUEST_TOKEN' aren't set*"
        }

        It 'should read the environment variables of the process by default' {
            $names = 'GITHUB_ACTIONS', 'TF_BUILD', 'CI', 'PAC_ADO_ID_TOKEN_REQUEST_URL', 'PAC_ADO_ID_TOKEN_REQUEST_TOKEN'
            $saved = @{}
            foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
            try {
                foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $azurePipelinesJob[$name]) }

                _resolvePowerPlatformAuthMode -AuthMode Auto -TenantId $tenantId -ClientId $clientId | Should -Be 'AzureDevOpsFederated'
            }
            finally {
                foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
            }
        }
    }

    Context 'With a mode other than Auto' {
        It "should return '<mode>' wherever the deployment runs" -ForEach @(
            @{ Mode = 'DeviceCode' }
            @{ Mode = 'Interactive' }
            @{ Mode = 'ManagedIdentity' }
            @{ Mode = 'Existing' }
        ) {
            _resolvePowerPlatformAuthMode -AuthMode $Mode -Environment @{ CI = 'true' } | Should -BeExactly $Mode
        }

        It "should return '<mode>' in a job that can request an OIDC token" -ForEach @(
            @{ Mode = 'GitHubFederated'; Job = 'gitHub' }
            @{ Mode = 'AzureDevOpsFederated'; Job = 'azurePipelines' }
        ) {
            $environment = $Job -eq 'gitHub' ? $gitHubJob : $azurePipelinesJob

            _resolvePowerPlatformAuthMode -AuthMode $Mode -TenantId $tenantId -ClientId $clientId -Environment $environment | Should -BeExactly $Mode
        }

        It "should throw for '<mode>' when the job can't request an OIDC token" -ForEach @(
            @{ Mode = 'GitHubFederated'; Message = "*'ACTIONS_ID_TOKEN_REQUEST_URL' and 'ACTIONS_ID_TOKEN_REQUEST_TOKEN' aren't set*" }
            @{ Mode = 'AzureDevOpsFederated'; Message = "*'PAC_ADO_ID_TOKEN_REQUEST_URL' and 'PAC_ADO_ID_TOKEN_REQUEST_TOKEN' aren't set*" }
        ) {
            { _resolvePowerPlatformAuthMode -AuthMode $Mode -TenantId $tenantId -ClientId $clientId -Environment @{} } | Should -Throw $Message
        }

        It 'should name only the token variable that is missing, for <mode>' -ForEach @(
            @{ Mode = 'GitHubFederated'; Present = 'ACTIONS_ID_TOKEN_REQUEST_URL'; Missing = 'ACTIONS_ID_TOKEN_REQUEST_TOKEN' }
            @{ Mode = 'AzureDevOpsFederated'; Present = 'PAC_ADO_ID_TOKEN_REQUEST_URL'; Missing = 'PAC_ADO_ID_TOKEN_REQUEST_TOKEN' }
        ) {
            { _resolvePowerPlatformAuthMode -AuthMode $Mode -TenantId $tenantId -ClientId $clientId -Environment @{ $Present = 'https://token.example.invalid' } } |
                Should -Throw "*but '$Missing' isn't set*"
        }

        It 'should use the standard spelling of the mode' {
            _resolvePowerPlatformAuthMode -AuthMode devicecode -Environment @{} | Should -BeExactly 'DeviceCode'
        }

        It 'should reject a mode that is not supported' {
            { _resolvePowerPlatformAuthMode -AuthMode ClientSecret -Environment @{} } | Should -Throw '*ClientSecret*'
        }
    }

    Context 'Checking the IDs for the federated modes' {
        It "should throw for '<mode>' without <missing>" -ForEach @(
            @{ Mode = 'GitHubFederated'; TenantId = ''; ClientId = '00000000-0000-0000-0000-000000000002'; Missing = 'a tenant ID'; Message = "*Set 'PowerPlatformTenantId' (or 'azureTenantId' in the environment's configuration)." }
            @{ Mode = 'AzureDevOpsFederated'; TenantId = '00000000-0000-0000-0000-000000000001'; ClientId = ''; Missing = 'a client ID'; Message = "*Set 'PowerPlatformClientId'." }
            @{ Mode = 'GitHubFederated'; TenantId = ''; ClientId = ''; Missing = 'either ID'; Message = "*Set 'PowerPlatformTenantId' (or 'azureTenantId' in the environment's configuration) and 'PowerPlatformClientId'." }
        ) {
            { _resolvePowerPlatformAuthMode -AuthMode $Mode -TenantId $TenantId -ClientId $ClientId -Environment @{} } |
                Should -Throw "The auth mode '$Mode' needs a tenant ID and a client ID.$Message"
        }

        It "should check the IDs when 'Auto' chooses a federated mode" {
            { _resolvePowerPlatformAuthMode -AuthMode Auto -Environment $azurePipelinesJob } |
                Should -Throw "The auth mode 'AzureDevOpsFederated' needs a tenant ID and a client ID*"
        }
    }
}
