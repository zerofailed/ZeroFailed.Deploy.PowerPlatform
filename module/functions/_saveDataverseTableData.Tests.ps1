# <copyright file="_saveDataverseTableData.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function Export-DataverseTableData { param ($EnvironmentUrl, $Tables, $Path) }
    function Copy-DataverseTableDataToBlob { param ($Path, $ContainerUrl, $Prefix) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    $container = 'https://contosodata.blob.core.windows.net/backups'
}

Describe '_saveDataverseTableData' {

    BeforeEach {
        Mock Export-DataverseTableData { [pscustomobject]@{ Path = '/data/export'; Tables = @{ account = 2 }; ManyToMany = @{} } }
        Mock Copy-DataverseTableDataToBlob { [pscustomobject]@{ Url = "$ContainerUrl/$Prefix"; Files = 2 } }
    }

    It 'should export the tables to the folder, and not upload them without a location' {
        $result = _saveDataverseTableData -EnvironmentUrl $url -Tables @('account') -Path './export'

        $result.Path | Should -Be '/data/export'
        $result.Url | Should -BeNullOrEmpty
        $result.Tables.account | Should -Be 2
        Should -Invoke Export-DataverseTableData -Times 1 -ParameterFilter { $EnvironmentUrl -eq $url -and $Path -eq './export' -and @($Tables) -join ',' -eq 'account' }
        Should -Invoke Copy-DataverseTableDataToBlob -Times 0
    }

    It 'should upload the export from its full path to the location' {
        $result = _saveDataverseTableData -EnvironmentUrl $url -Tables @('account') -Path './export' -Storage @{ ContainerUrl = $container; Prefix = 'contoso-test/1' }

        $result.Url | Should -Be "$container/contoso-test/1"
        Should -Invoke Copy-DataverseTableDataToBlob -Times 1 -ParameterFilter { $Path -eq '/data/export' -and $ContainerUrl -eq $container -and $Prefix -eq 'contoso-test/1' }
    }

    It 'should not upload when the export fails' {
        Mock Export-DataverseTableData { throw 'The export failed.' }

        { _saveDataverseTableData -EnvironmentUrl $url -Tables @('account') -Path './export' -Storage @{ ContainerUrl = $container; Prefix = 'p' } } | Should -Throw 'The export failed.'
        Should -Invoke Copy-DataverseTableDataToBlob -Times 0
    }
}
