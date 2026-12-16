# <copyright file="_resolveDataverseDataPath.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_resolveDataverseDataPath' {

    It 'should make a relative path relative to the root, and resolve ..' {
        $root = Join-Path $TestDrive 'repo'

        _resolveDataverseDataPath -Path ' data/../_data ' -Property 'PowerPlatformDataPath' -Root $root | Should -Be (Join-Path $root '_data')
    }

    It 'should use the current folder when there is no root' {
        Push-Location $TestDrive
        try {
            _resolveDataverseDataPath -Path '_data' -Property 'PowerPlatformDataPath' -Root '' | Should -Be (Join-Path (Get-Location).ProviderPath '_data')
        }
        finally {
            Pop-Location
        }
    }

    It 'should keep a full path' {
        $full = Join-Path $TestDrive 'exports'

        _resolveDataverseDataPath -Path $full -Property 'PowerPlatformDataPath' -Root '/elsewhere' | Should -Be $full
    }

    It 'should resolve a path in the home folder' {
        _resolveDataverseDataPath -Path '~/exports' -Property 'PowerPlatformDataPath' -Root '/elsewhere' | Should -Be (Join-Path $HOME 'exports')
    }

    It 'should resolve a path on a PowerShell drive' {
        _resolveDataverseDataPath -Path 'TestDrive:/exports' -Property 'PowerPlatformDataPath' -Root '/elsewhere' | Should -Be (Join-Path $TestDrive 'exports')
    }

    It 'should throw for an empty path' {
        { _resolveDataverseDataPath -Path ' ' -Property 'PowerPlatformDataRestorePath' -Root '/repo' } | Should -Throw "'PowerPlatformDataRestorePath' is empty. It must be the path of a folder."
    }
}
