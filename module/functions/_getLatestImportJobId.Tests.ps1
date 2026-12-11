# <copyright file="_getLatestImportJobId.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, [switch] $All) }

    $url = 'https://contoso-test.crm.dynamics.com'
}

Describe '_getLatestImportJobId' {

    It 'should return the ID of the latest import job of the solution' {
        Mock _invokeDataverseWebApi { @{ importjobid = '00000000-0000-0000-0000-000000000021' } }

        _getLatestImportJobId -EnvironmentUrl $url -SolutionName "O'Brien" | Should -BeExactly '00000000-0000-0000-0000-000000000021'

        Should -Invoke _invokeDataverseWebApi -Exactly -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
            $Path -eq "importjobs?`$select=importjobid&`$filter=solutionname%20eq%20%27O%27%27Brien%27&`$orderby=createdon desc&`$top=1"
        }
    }

    It 'should return $null when the solution has no import job' {
        Mock _invokeDataverseWebApi {}

        _getLatestImportJobId -EnvironmentUrl $url -SolutionName Contoso | Should -BeNullOrEmpty
    }
}
