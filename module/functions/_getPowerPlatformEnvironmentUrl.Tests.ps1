# <copyright file="_getPowerPlatformEnvironmentUrl.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_getPowerPlatformConfigSchema.ps1
}

Describe '_getPowerPlatformEnvironmentUrl' {

    It "should return the URL from the configuration, without a '/' at the end, for '<url>'" -ForEach @(
        @{ Url = 'https://contoso-test.crm11.dynamics.com' }
        @{ Url = 'https://contoso-test.crm11.dynamics.com/' }
        @{ Url = ' https://contoso-test.crm11.dynamics.com ' }
    ) {
        _getPowerPlatformEnvironmentUrl -Environment @{ url = $Url } | Should -BeExactly 'https://contoso-test.crm11.dynamics.com'
    }

    It 'should return $null when the configuration has no URL, because <description>' -ForEach @(
        @{ Description = 'url is not set'; Environment = @{ domain = 'contoso-test' } }
        @{ Description = 'url is empty'; Environment = @{ url = '' } }
        @{ Description = 'there is no ppEnvironment section'; Environment = $null }
    ) {
        _getPowerPlatformEnvironmentUrl -Environment $Environment | Should -BeNullOrEmpty
    }

    It "should throw when the URL is '<url>'" -ForEach @(
        @{ Url = 'contoso-test.crm11.dynamics.com' }
        @{ Url = 'http://contoso-test.crm11.dynamics.com' }
        @{ Url = 'https://contoso-test.crm11.dynamics.com/main.aspx' }
    ) {
        { _getPowerPlatformEnvironmentUrl -Environment @{ url = $Url } } | Should -Throw "'ppEnvironment.url' is '$Url'. It must be the https URL of the environment, with no path*"
    }

    It "should return the URL when it starts with 'https://<domain>.', in any case" {
        _getPowerPlatformEnvironmentUrl -Environment @{ domain = ' contoso-test '; url = 'https://Contoso-Test.crm11.dynamics.com' } | Should -BeExactly 'https://Contoso-Test.crm11.dynamics.com'
    }

    It "should throw when the URL is of another environment than the domain's" {
        { _getPowerPlatformEnvironmentUrl -Environment @{ domain = 'contoso-test'; url = 'https://contoso-prod.crm11.dynamics.com' } } |
            Should -Throw "'ppEnvironment.url' must start with 'https://contoso-test.', because 'ppEnvironment.domain' is 'contoso-test'."
    }
}
