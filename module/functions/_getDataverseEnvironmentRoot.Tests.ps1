# <copyright file="_getDataverseEnvironmentRoot.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_getDataverseEnvironmentRoot' {

    It 'should return the scheme and host of <Url>' -ForEach @(
        @{ Url = 'https://contoso-dev.crm.dynamics.com'; Expected = 'https://contoso-dev.crm.dynamics.com' }
        @{ Url = ' https://contoso-dev.crm.dynamics.com/main.aspx?app=1 '; Expected = 'https://contoso-dev.crm.dynamics.com' }
        @{ Url = 'https://contoso.example:8443/'; Expected = 'https://contoso.example:8443' }
    ) {
        _getDataverseEnvironmentRoot -EnvironmentUrl $Url | Should -BeExactly $Expected
    }

    It 'should throw, without repeating the URL, for a URL with a user name or password' {
        $thrown = { _getDataverseEnvironmentRoot -EnvironmentUrl 'https://user:secret@contoso-dev.crm.dynamics.com' } | Should -Throw -PassThru

        $thrown.Exception.Message | Should -BeExactly "The environment URL has a user name or password in it. Give only the address, such as 'https://contoso-dev.crm.dynamics.com'."
    }

    It 'should throw for <Url>, which is not an absolute https URL' -ForEach @(
        @{ Url = 'http://contoso-dev.crm.dynamics.com' }
        @{ Url = 'contoso-dev.crm.dynamics.com' }
    ) {
        { _getDataverseEnvironmentRoot -EnvironmentUrl $Url } |
            Should -Throw "The environment URL '$Url' isn't an absolute https URL, such as 'https://contoso-dev.crm.dynamics.com'."
    }
}
