# <copyright file="_resolveAzureBlobLocation.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_resolveAzureBlobLocation' {

    It 'should return the container URL, the prefix and the URL of the export, without extra slashes' {
        $result = _resolveAzureBlobLocation -ContainerUrl ' https://contosodata.blob.core.windows.net/backups/ ' -Prefix '/contoso-prod/2026-12-16T120000Z/'

        $result.ContainerUrl | Should -Be 'https://contosodata.blob.core.windows.net/backups'
        $result.Prefix | Should -Be 'contoso-prod/2026-12-16T120000Z'
        $result.Url | Should -Be 'https://contosodata.blob.core.windows.net/backups/contoso-prod/2026-12-16T120000Z'
    }

    It 'should throw for the container URL <Url>' -ForEach @(
        @{ Url = 'http://contosodata.blob.core.windows.net/backups' }
        @{ Url = 'https://contosodata.blob.core.windows.net' }
        @{ Url = 'https://contosodata.blob.core.windows.net/backups/more' }
        @{ Url = 'https://contosodata.blob.core.windows.net/backups?sv=2023&sig=x' }
        @{ Url = 'https://contosodata.blob.core.windows.net/Backups' }
        @{ Url = 'backups' }
    ) {
        { _resolveAzureBlobLocation -ContainerUrl $url -Prefix 'prod' } |
            Should -Throw "The container URL '$url' isn't valid. It must be an https URL with the container's name as its path and no query string, such as 'https://contosodata.blob.core.windows.net/backups'."
    }

    It 'should throw for an ADLS Gen2 URL' {
        { _resolveAzureBlobLocation -ContainerUrl 'https://contosolake.dfs.core.windows.net/backups' -Prefix 'prod' } |
            Should -Throw "The container URL 'https://contosolake.dfs.core.windows.net/backups' is an ADLS Gen2 ('.dfs.') URL. Use the account's Blob Storage URL, with '.blob.' in place of '.dfs.', which also works with a hierarchical namespace."
    }

    It 'should throw for the prefix <Prefix>' -ForEach @(
        @{ Prefix = ' / ' }
        @{ Prefix = 'prod/../other' }
        @{ Prefix = 'prod//1' }
        @{ Prefix = 'prod/a b' }
        @{ Prefix = 'prod/.' }
        @{ Prefix = 'prod/v1.' }
    ) {
        { _resolveAzureBlobLocation -ContainerUrl 'https://contosodata.blob.core.windows.net/backups' -Prefix $prefix } |
            Should -Throw "The prefix '$prefix' isn't valid. Each of its segments, between '/', may have letters, digits, '.', '_' and '-', and can't end with '.'."
    }
}
