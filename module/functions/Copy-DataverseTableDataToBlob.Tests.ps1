# <copyright file="Copy-DataverseTableDataToBlob.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/Copy-DataverseTableDataFromBlob.ps1
    . $PSScriptRoot/Read-DataverseTableData.ps1
    . $PSScriptRoot/_resolveAzureBlobLocation.ps1
    . $PSScriptRoot/_getDataverseExportFiles.ps1
    . $PSScriptRoot/_assertEmptyExportFolder.ps1
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    # Make other functions available for mocking
    function _invokeAzureBlobApi { param ($Method, $Uri, $Body, $ContentType, $Headers, [switch] $AllowNotFound) }

    $container = 'https://contosodata.blob.core.windows.net/backups'

    function New-Export {
        param ([string] $Folder)
        $null = New-Item -ItemType Directory -Path (Join-Path $Folder 'tables'), (Join-Path $Folder 'manyToMany') -Force
        Set-Content -Path (Join-Path $Folder 'tables/zfs_product.json') -Value '[{"zfs_productid":"p1","zfs_name":"Café"}]' -NoNewline
        Set-Content -Path (Join-Path $Folder 'manyToMany/zfs_product_zfs_category.json') -Value '[]' -NoNewline
        Set-Content -Path (Join-Path $Folder 'manifest.json') -Value '{"formatVersion":1,"tables":[{"name":"zfs_product","records":1}],"manyToMany":[{"name":"zfs_product_zfs_category","associations":0}]}' -NoNewline
    }
}

Describe 'Copy-DataverseTableDataToBlob' {

    BeforeEach {
        Remove-Item -Path (Join-Path $TestDrive '*') -Recurse -Force -ErrorAction Ignore
        $script:folder = Join-Path $TestDrive 'export'
        New-Export $script:folder
        # A fake container: blob URL to text, and the order of the uploads
        $script:store = [ordered]@{}
        $script:existing = @()
        Mock _invokeAzureBlobApi -ParameterFilter { $Method -eq 'GET' -and $Uri -like '*comp=list*' } {
            $blobs = ($script:existing | ForEach-Object { "<Blob><Name>$_</Name></Blob>" }) -join ''
            @{ StatusCode = 200; Content = "<?xml version=`"1.0`" encoding=`"utf-8`"?><EnumerationResults><Blobs>$blobs</Blobs></EnumerationResults>" }
        }
        Mock _invokeAzureBlobApi -ParameterFilter { $Method -eq 'PUT' } { $script:store[$Uri] = $Body }
        Mock _invokeAzureBlobApi -ParameterFilter { $Method -eq 'GET' -and $Uri -notlike '*comp=list*' } {
            $script:store.Contains($Uri) ? @{ StatusCode = 200; Content = $script:store[$Uri] } : $null
        }
    }

    It 'should check that the prefix has no blobs, then upload each file, with the manifest last' {
        $result = Copy-DataverseTableDataToBlob -Path $script:folder -ContainerUrl "$container/" -Prefix '/prod/2026-12-16T120000Z/'

        Should -Invoke _invokeAzureBlobApi -Times 1 -ParameterFilter { $Uri -eq "$container`?restype=container&comp=list&maxresults=1&prefix=prod%2F2026-12-16T120000Z%2F" }
        @($script:store.Keys) | Should -Be @(
            "$container/prod/2026-12-16T120000Z/tables/zfs_product.json"
            "$container/prod/2026-12-16T120000Z/manyToMany/zfs_product_zfs_category.json"
            "$container/prod/2026-12-16T120000Z/manifest.json"
        )
        Should -Invoke _invokeAzureBlobApi -Times 3 -ParameterFilter { $Method -eq 'PUT' -and $Headers['x-ms-blob-type'] -eq 'BlockBlob' -and $ContentType -eq 'application/json; charset=utf-8' }
        $result.Url | Should -Be "$container/prod/2026-12-16T120000Z"
        $result.Files | Should -Be 3
    }

    It 'should give an export that Copy-DataverseTableDataFromBlob downloads as it was' {
        $null = Copy-DataverseTableDataToBlob -Path $script:folder -ContainerUrl $container -Prefix 'prod/1'
        $script:store["$container/prod/1/notes.txt"] = 'not part of the export'
        $download = Join-Path $TestDrive 'download'

        $result = Copy-DataverseTableDataFromBlob -ContainerUrl $container -Prefix 'prod/1' -Path $download

        $result.Path | Should -Be $download
        $result.Files | Should -Be 3
        foreach ($file in 'manifest.json', 'tables/zfs_product.json', 'manyToMany/zfs_product_zfs_category.json') {
            Get-Content -Raw -Path (Join-Path $download $file) | Should -Be (Get-Content -Raw -Path (Join-Path $script:folder $file))
        }
        Test-Path (Join-Path $download 'notes.txt') | Should -BeFalse
        (Read-DataverseTableData -Path $download).Tables['zfs_product'][0]['zfs_name'] | Should -Be 'Café'
    }

    It 'should throw when the prefix is inside another export' {
        $script:store["$container/prod/manifest.json"] = '{}'

        { Copy-DataverseTableDataToBlob -Path $script:folder -ContainerUrl $container -Prefix 'prod/1/extra' } |
            Should -Throw "The prefix 'prod' in the container holds an export, so 'prod/1/extra' would be inside it. Upload the export to a prefix outside other exports."
        Should -Invoke _invokeAzureBlobApi -Times 1 -ParameterFilter { $Uri -eq "$container/prod/manifest.json" }
        Should -Invoke _invokeAzureBlobApi -Times 0 -ParameterFilter { $Method -eq 'PUT' }
    }

    It 'should follow the next page of the list when a page is empty' {
        Mock _invokeAzureBlobApi -ParameterFilter { $Uri -like '*comp=list*' -and $Uri -notlike '*marker=*' } {
            @{ StatusCode = 200; Content = '<EnumerationResults><Blobs /><NextMarker>abc/1</NextMarker></EnumerationResults>' }
        }
        Mock _invokeAzureBlobApi -ParameterFilter { $Uri -like '*comp=list*&marker=abc%2F1' } {
            @{ StatusCode = 200; Content = '<EnumerationResults><Blobs><Blob><Name>prod/1/manifest.json</Name></Blob></Blobs><NextMarker /></EnumerationResults>' }
        }

        { Copy-DataverseTableDataToBlob -Path $script:folder -ContainerUrl $container -Prefix 'prod/1' } | Should -Throw "The container already has blobs under 'prod/1/'.*"
        Should -Invoke _invokeAzureBlobApi -Times 0 -ParameterFilter { $Method -eq 'PUT' }
    }

    It 'should throw, before it uploads anything, when the prefix has blobs' {
        $script:existing = @('prod/1/manifest.json')

        { Copy-DataverseTableDataToBlob -Path $script:folder -ContainerUrl $container -Prefix 'prod/1' } |
            Should -Throw "The container already has blobs under 'prod/1/'. Upload the export to a new prefix, so that it doesn't mix with other blobs."
        Should -Invoke _invokeAzureBlobApi -Times 0 -ParameterFilter { $Method -eq 'PUT' }
    }

    It 'should throw for <Case>, before it calls Blob Storage' -ForEach @(
        @{ Case = 'a folder without a manifest'; Remove = 'manifest.json'; Text = $null; Expected = "The folder '*export' has no manifest.json, so it doesn't hold a complete export." }
        @{ Case = 'a manifest that is not JSON'; Remove = $null; Text = '{'; Expected = "The file '*manifest.json' isn't valid JSON.*" }
        @{ Case = 'a missing file'; Remove = 'tables/zfs_product.json'; Text = $null; Expected = "The export in '*export' has no file for the table 'zfs_product'. It should be '*zfs_product.json'." }
    ) {
        if ($remove) { Remove-Item -Path (Join-Path $script:folder $remove) }
        if ($text) { Set-Content -Path (Join-Path $script:folder 'manifest.json') -Value $text }

        { Copy-DataverseTableDataToBlob -Path $script:folder -ContainerUrl $container -Prefix 'prod/1' } | Should -Throw $expected
        Should -Invoke _invokeAzureBlobApi -Times 0
    }

    It 'should throw when the list of blobs is not XML' {
        Mock _invokeAzureBlobApi -ParameterFilter { $Uri -like '*comp=list*' } { @{ StatusCode = 200; Content = 'oops' } }

        { Copy-DataverseTableDataToBlob -Path $script:folder -ContainerUrl $container -Prefix 'prod/1' } |
            Should -Throw "Azure Blob Storage returned a list of blobs for '$container' that isn't XML.*"
    }
}
