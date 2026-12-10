# <copyright file="_getPowerPlatformAccessToken.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function Get-AzAccessToken { param ($ResourceUrl, [switch] $AsSecureString) }
    function Get-AzContext {}

    function New-Context {
        param ([string] $Account, [string] $Tenant)
        [pscustomobject]@{ Account = [pscustomobject]@{ Id = $Account }; Tenant = [pscustomobject]@{ Id = $Tenant } }
    }

    function New-AccessToken {
        param ([string] $Token, [DateTimeOffset] $ExpiresOn)
        [pscustomobject]@{ Token = (ConvertTo-SecureString $Token -AsPlainText -Force); ExpiresOn = $ExpiresOn }
    }
}

Describe '_getPowerPlatformAccessToken' {

    BeforeEach {
        $script:PowerPlatformAccessTokens = $null
        Mock Get-AzContext { New-Context -Account 'sp-a' -Tenant 'tenant-1' }
        Mock Get-AzAccessToken { New-AccessToken -Token 'token-1' -ExpiresOn ([DateTimeOffset]::UtcNow.AddHours(1)) }
    }

    It 'should get a token from the Azure sign-in, as a secure string, and return it as text' {
        _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com' | Should -BeExactly 'token-1'

        Should -Invoke Get-AzAccessToken -Times 1 -ParameterFilter {
            $ResourceUrl -eq 'https://contoso-dev.crm.dynamics.com' -and $AsSecureString
        }
    }

    It 'should reuse a token that has more than 5 minutes left, ignoring case and a trailing slash' {
        $null = _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com'
        $token = _getPowerPlatformAccessToken -ResourceUrl 'HTTPS://Contoso-Dev.crm.dynamics.com/ '

        $token | Should -BeExactly 'token-1'
        Should -Invoke Get-AzAccessToken -Times 1
    }

    It 'should get a new token when the cached one has less than 5 minutes left' {
        Mock Get-AzAccessToken { New-AccessToken -Token 'old' -ExpiresOn ([DateTimeOffset]::UtcNow.AddMinutes(4)) }
        $null = _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com'
        Mock Get-AzAccessToken { New-AccessToken -Token 'new' -ExpiresOn ([DateTimeOffset]::UtcNow.AddHours(1)) }

        _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com' | Should -BeExactly 'new'
    }

    It 'should keep a separate token for each resource' {
        $null = _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com'
        $null = _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-test.crm.dynamics.com'

        Should -Invoke Get-AzAccessToken -Times 2
    }

    It 'should get a new token after a sign-in as another identity' {
        $null = _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com'
        Mock Get-AzContext { New-Context -Account 'sp-b' -Tenant 'tenant-1' }
        Mock Get-AzAccessToken { New-AccessToken -Token 'token-b' -ExpiresOn ([DateTimeOffset]::UtcNow.AddHours(1)) }

        _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com' | Should -BeExactly 'token-b'
    }

    It 'should still ask for a token when there is no Azure context, so that Get-AzAccessToken reports the problem' {
        Mock Get-AzContext { $null }

        _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com' | Should -BeExactly 'token-1'
    }

    It 'should explain that it needs the Azure sign-in when it cannot read the Azure context' {
        Mock Get-AzContext { throw "The term 'Get-AzContext' is not recognized." }

        { _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com' } |
            Should -Throw "Couldn't get an access token for 'https://contoso-dev.crm.dynamics.com'. The deployment gets tokens from the Azure sign-in, which the 'connectAzure' task makes. Error: The term 'Get-AzContext' is not recognized."
        Should -Invoke Get-AzAccessToken -Times 0
    }

    It 'should explain that it needs the Azure sign-in when it cannot get a token' {
        Mock Get-AzAccessToken { throw 'Run Connect-AzAccount to login.' }

        { _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com/' } |
            Should -Throw "Couldn't get an access token for 'https://contoso-dev.crm.dynamics.com'. The deployment gets tokens from the Azure sign-in, which the 'connectAzure' task makes. Error: Run Connect-AzAccount to login."
    }
}
