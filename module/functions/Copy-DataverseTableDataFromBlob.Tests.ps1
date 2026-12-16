# <copyright file="Copy-DataverseTableDataFromBlob.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolveAzureBlobLocation.ps1
    . $PSScriptRoot/_getDataverseExportFiles.ps1
    . $PSScriptRoot/_assertEmptyExportFolder.ps1
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    # Make other functions available for mocking
    function _invokeAzureBlobApi { param ($Method, $Uri, $Body, $ContentType, $Headers, [switch] $AllowNotFound) }

    $container = 'https://contosodata.blob.core.windows.net/backups'
}

Describe 'Copy-DataverseTableDataFromBlob' {

    BeforeEach {
        Remove-Item -Path (Join-Path $TestDrive '*') -Recurse -Force -ErrorAction Ignore
        $script:store = @{
            "$container/prod/1/manifest.json" = '{"formatVersion":1,"tables":[{"name":"zfs_product","records":0}]}'
            "$container/prod/1/tables/zfs_product.json" = '[]'
        }
        Mock _invokeAzureBlobApi { $script:store.ContainsKey($Uri) ? @{ StatusCode = 200; Content = $script:store[$Uri] } : $null }
    }

    It 'should throw for a folder that is not empty, before it calls Blob Storage' {
        $folder = Join-Path $TestDrive 'used'
        $null = New-Item -ItemType Directory -Path $folder
        Set-Content -Path (Join-Path $folder 'x.txt') -Value 'x'

        { Copy-DataverseTableDataFromBlob -ContainerUrl $container -Prefix 'prod/1' -Path $folder } | Should -Throw "The folder '$folder' isn't empty. Download into a new folder, so that the export doesn't mix with other files."
        Should -Invoke _invokeAzureBlobApi -Times 0
    }

    It 'should throw for <Case>, and write no manifest' -ForEach @(
        @{ Case = 'a prefix without a manifest'; Blob = 'manifest.json'; Text = $null; Expected = "There's no manifest.json under 'https://contosodata.blob.core.windows.net/backups/prod/1/', so it doesn't hold a complete export." }
        @{ Case = 'a manifest that is not JSON'; Blob = 'manifest.json'; Text = '{'; Expected = "The blob 'https://contosodata.blob.core.windows.net/backups/prod/1/manifest.json' isn't valid JSON.*" }
        @{ Case = 'a missing blob'; Blob = 'tables/zfs_product.json'; Text = $null; Expected = "The export at 'https://contosodata.blob.core.windows.net/backups/prod/1' has no blob for the table 'zfs_product'. It should be 'https://contosodata.blob.core.windows.net/backups/prod/1/tables/zfs_product.json'." }
    ) {
        $url = "$container/prod/1/$blob"
        if ($null -eq $text) { $script:store.Remove($url) } else { $script:store[$url] = $text }
        $folder = Join-Path $TestDrive 'download'

        { Copy-DataverseTableDataFromBlob -ContainerUrl $container -Prefix 'prod/1' -Path $folder } | Should -Throw $expected
        Test-Path (Join-Path $folder 'manifest.json') | Should -BeFalse
    }
}
