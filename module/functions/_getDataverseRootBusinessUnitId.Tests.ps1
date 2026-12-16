# <copyright file="_getDataverseRootBusinessUnitId.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'
}

Describe '_getDataverseRootBusinessUnitId' {

    It 'should return the ID of the business unit without a parent' {
        Mock _invokeDataverseWebApi { , @(@{ businessunitid = 'bu1' }) }

        _getDataverseRootBusinessUnitId -EnvironmentUrl $url -Purpose "create the team 'Makers'" | Should -Be 'bu1'

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
            $Path -eq 'businessunits?$select=businessunitid&$filter=_parentbusinessunitid_value eq null'
        }
    }

    It 'should throw when there is no root business unit' {
        Mock _invokeDataverseWebApi { , @() }

        { _getDataverseRootBusinessUnitId -EnvironmentUrl $url -Purpose "create the team 'Makers'" } |
            Should -Throw "The Dataverse Web API of $url returned no root business unit, so the deployment can't create the team 'Makers'."
    }
}
