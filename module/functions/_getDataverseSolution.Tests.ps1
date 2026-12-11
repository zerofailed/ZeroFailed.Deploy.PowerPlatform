# <copyright file="_getDataverseSolution.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, [switch] $All) }

    $url = 'https://contoso-test.crm.dynamics.com'
}

Describe '_getDataverseSolution' {

    It 'should read the version of an installed <type> solution' -ForEach @(
        @{ Type = 'managed'; IsManaged = $true }
        @{ Type = 'unmanaged'; IsManaged = $false }
    ) {
        Mock _invokeDataverseWebApi { @{ uniquename = 'Contoso'; version = '1.2.0.0'; ismanaged = $IsManaged } }

        $result = _getDataverseSolution -EnvironmentUrl $url -UniqueName Contoso

        $result.UniqueName | Should -BeExactly 'Contoso'
        $result.Version | Should -Be ([version]'1.2.0.0')
        $result.Managed | Should -Be $IsManaged
        Should -Invoke _invokeDataverseWebApi -Exactly -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
            $Path -eq "solutions?`$select=uniquename,version,ismanaged&`$filter=uniquename%20eq%20%27Contoso%27"
        }
    }

    It 'should return $null when the environment does not have the solution' {
        Mock _invokeDataverseWebApi {}

        _getDataverseSolution -EnvironmentUrl $url -UniqueName Contoso | Should -BeNullOrEmpty
    }

    It 'should throw for a version that is not a version number' {
        Mock _invokeDataverseWebApi { @{ uniquename = 'Contoso'; version = 'one'; ismanaged = $true } }

        { _getDataverseSolution -EnvironmentUrl $url -UniqueName Contoso } | Should -Throw "*has the version 'one', which isn't a version number."
    }
}
