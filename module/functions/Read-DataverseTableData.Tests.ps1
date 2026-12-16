# <copyright file="Read-DataverseTableData.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_getDataverseExportFiles.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    function Write-File {
        param ([string] $Name, [string] $Text)
        $file = Join-Path $script:folder $Name
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force
        Set-Content -Path $file -Value $Text -NoNewline
    }
}

Describe 'Read-DataverseTableData' {

    BeforeEach {
        $script:folder = Join-Path $TestDrive ([guid]::NewGuid())
        Write-File 'manifest.json' '{"formatVersion":1,"exportedOn":"2026-12-16T10:00:00Z","tables":[{"name":"zfs_product","filter":null,"records":2},{"name":"zfs_category","filter":null,"records":0}],"manyToMany":[{"name":"zfs_product_zfs_category","associations":1}]}'
        Write-File 'tables/zfs_product.json' '[{"zfs_productid":"p1","modifiedon":"2026-01-02T03:04:05Z","ZFS_Name":"a","zfs_name":"b"},{"zfs_productid":"p2"}]'
        Write-File 'tables/zfs_category.json' '[]'
        Write-File 'manyToMany/zfs_product_zfs_category.json' '[{"zfs_productid":"p1","zfs_categoryid":"c1"}]'
    }

    It 'should return the tables in the order of the manifest, and the associations, without changing any value' {
        $data = Read-DataverseTableData -Path $script:folder

        @($data.Tables.Keys) | Should -Be @('zfs_product', 'zfs_category')
        $data.Tables['zfs_product'] | Should -HaveCount 2
        $data.Tables['zfs_product'][0]['modifiedon'] | Should -BeOfType [string]
        $data.Tables['zfs_product'][0]['ZFS_Name'] | Should -Be 'a'
        $data.Tables['zfs_product'][0]['zfs_name'] | Should -Be 'b'
        , $data.Tables['zfs_category'] | Should -BeOfType [array]
        $data.Tables['zfs_category'] | Should -HaveCount 0
        $data.ManyToMany['zfs_product_zfs_category'][0]['zfs_categoryid'] | Should -Be 'c1'
    }

    It 'should resolve a path on a PowerShell drive' {
        $data = Read-DataverseTableData -Path "TestDrive:/$(Split-Path -Leaf $script:folder)"

        $data.Tables.Count | Should -Be 2
    }

    It 'should read an export without many-to-many relationships' {
        Write-File 'manifest.json' '{"formatVersion":1,"tables":[{"name":"zfs_category","records":0}],"manyToMany":[]}'

        $data = Read-DataverseTableData -Path $script:folder

        $data.ManyToMany.Count | Should -Be 0
    }

    It 'should throw for <Case>' -ForEach @(
        @{ Case = 'a missing manifest'; Name = 'manifest.json'; Text = $null; Expected = "The folder '*' has no manifest.json, so it doesn't hold a complete export." }
        @{ Case = 'a file that is not JSON'; Name = 'tables/zfs_category.json'; Text = '[{'; Expected = "The file '*zfs_category.json' isn't valid JSON.*" }
        @{ Case = 'a manifest that is not an object'; Name = 'manifest.json'; Text = 'null'; Expected = "The manifest '*manifest.json' must hold a JSON object." }
        @{ Case = 'a table name that is not lowercase'; Name = 'manifest.json'; Text = '{"formatVersion":1,"tables":[{"name":"ZFS_Product","records":2}]}'; Expected = "The manifest '*manifest.json' lists the table 'ZFS_Product', which isn't a valid name." }
        @{ Case = 'a table that is there twice'; Name = 'manifest.json'; Text = '{"formatVersion":1,"tables":[{"name":"zfs_category","records":0},{"name":"zfs_category","records":0}]}'; Expected = "The manifest '*manifest.json' lists the table 'zfs_category' more than once." }
        @{ Case = 'a relationship that is there twice'; Name = 'manifest.json'; Text = '{"formatVersion":1,"tables":[{"name":"zfs_category","records":0}],"manyToMany":[{"name":"zfs_product_zfs_category","associations":1},{"name":"zfs_product_zfs_category","associations":1}]}'; Expected = "The manifest '*manifest.json' lists the relationship 'zfs_product_zfs_category' more than once." }
        @{ Case = 'relationships whose names differ only in case'; Name = 'manifest.json'; Text = '{"formatVersion":1,"tables":[{"name":"zfs_category","records":0}],"manyToMany":[{"name":"zfs_Prod_Cat","associations":1},{"name":"zfs_prod_cat","associations":1}]}'; Expected = "The manifest '*manifest.json' lists the relationship 'zfs_prod_cat' more than once." }
        @{ Case = 'an unknown format'; Name = 'manifest.json'; Text = '{"formatVersion":2,"tables":[]}'; Expected = "The manifest '*manifest.json' has the format version '2'. This version of the extension reads format version 1." }
        @{ Case = 'no tables'; Name = 'manifest.json'; Text = '{"formatVersion":1,"tables":[]}'; Expected = "The manifest '*manifest.json' lists no tables." }
        @{ Case = 'a name that could leave the folder'; Name = 'manifest.json'; Text = '{"formatVersion":1,"tables":[{"name":"../x","records":0}]}'; Expected = "The manifest '*manifest.json' lists the table '../x', which isn't a valid name." }
        @{ Case = 'a missing file'; Name = 'manyToMany/zfs_product_zfs_category.json'; Text = $null; Expected = "The export in '*' has no file for the relationship 'zfs_product_zfs_category'. It should be '*zfs_product_zfs_category.json'." }
        @{ Case = 'a file that is not an array'; Name = 'tables/zfs_category.json'; Text = '{}'; Expected = "The file '*zfs_category.json' must hold a JSON array." }
        @{ Case = 'a different count'; Name = 'tables/zfs_product.json'; Text = '[{"zfs_productid":"p1"}]'; Expected = "The file '*zfs_product.json' has 1 records, but the manifest says 2. The export may be incomplete." }
    ) {
        if ($null -eq $text) { Remove-Item -Path (Join-Path $script:folder $name) } else { Write-File $name $text }

        { Read-DataverseTableData -Path $script:folder } | Should -Throw $expected
    }
}
