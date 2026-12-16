# <copyright file="_getDataverseDataStorage.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolveAzureBlobLocation.ps1

    $container = 'https://contosodata.blob.core.windows.net/backups'
}

Describe '_getDataverseDataStorage' {

    It 'should return $null without a setting' {
        _getDataverseDataStorage -Storage $null -Domain 'contoso-test' -Name 'x' | Should -BeNullOrEmpty
    }

    It 'should put the export under <Expected> when the prefix is <Description>' -ForEach @(
        @{ Description = 'not set'; Prefix = $null; Expected = 'contoso-test/20261216T120000Z' }
        @{ Description = 'set'; Prefix = '/exports/prod/'; Expected = 'exports/prod/20261216T120000Z' }
    ) {
        $result = _getDataverseDataStorage -Storage @{ containerUrl = "$container/"; prefix = $Prefix } -Domain 'contoso-test' -Name '20261216T120000Z'

        $result.ContainerUrl | Should -BeExactly $container
        $result.Prefix | Should -BeExactly $Expected
    }

    It 'should throw for a URL that is not valid' {
        { _getDataverseDataStorage -Storage @{ containerUrl = 'http://contosodata.blob.core.windows.net/backups' } -Domain 'contoso-test' -Name 'x' } |
            Should -Throw "The container URL 'http://contosodata.blob.core.windows.net/backups' isn't valid.*"
    }
}
