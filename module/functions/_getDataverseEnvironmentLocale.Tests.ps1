# <copyright file="_getDataverseEnvironmentLocale.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, $Headers, [switch] $All) }
}

Describe '_getDataverseEnvironmentLocale' {

    It 'should read the language and the currency code from the organization record' {
        Mock _invokeDataverseWebApi { @{ value = @(@{ languagecode = 2057; basecurrencyid = @{ isocurrencycode = 'GBP' } }) } }

        $result = _getDataverseEnvironmentLocale -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com'

        $result.Language | Should -Be 2057
        $result.Currency | Should -Be 'GBP'
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq 'https://contoso-test.crm11.dynamics.com' -and $Method -eq 'GET' -and
            $Path -eq "organizations?`$select=languagecode&`$expand=basecurrencyid(`$select=isocurrencycode)"
        }
    }

    It 'should return no currency when the record has none' {
        Mock _invokeDataverseWebApi { @{ value = @(@{ languagecode = 1033; basecurrencyid = $null }) } }

        (_getDataverseEnvironmentLocale -EnvironmentUrl 'https://x.crm.dynamics.com').Currency | Should -BeNullOrEmpty
    }

    It 'should throw when there is no organization record' -ForEach @(
        @{ Response = @{ value = @() } }
        @{ Response = $null }
    ) {
        Mock _invokeDataverseWebApi { $Response }

        { _getDataverseEnvironmentLocale -EnvironmentUrl 'https://x.crm.dynamics.com' } |
            Should -Throw "The Dataverse Web API of https://x.crm.dynamics.com returned no organization record, so the deployment can't check the environment's language and currency."
    }
}
