# <copyright file="_readSolutionZipManifest.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    Add-Type -AssemblyName System.IO.Compression.FileSystem

    # Creates a zip file that holds one file, with the given entry name and content
    function New-TestZip {
        param ([string] $Path, [string] $EntryName = 'solution.xml', [string] $Content)
        $zip = [IO.Compression.ZipFile]::Open($Path, [IO.Compression.ZipArchiveMode]::Create)
        try {
            $writer = [IO.StreamWriter]::new($zip.CreateEntry($EntryName).Open())
            $writer.Write($Content)
            $writer.Dispose()
        }
        finally {
            $zip.Dispose()
        }
    }

    function Get-SolutionXml {
        param ([string] $UniqueName = 'MySolution', [string] $Version = '1.2.3.45', [string] $Managed = '0')
        "<ImportExportXml><SolutionManifest><UniqueName>$UniqueName</UniqueName><Version>$Version</Version><Managed>$Managed</Managed></SolutionManifest></ImportExportXml>"
    }
}

Describe '_readSolutionZipManifest' {

    BeforeEach {
        $path = Join-Path $TestDrive "$([guid]::NewGuid()).zip"
    }

    It 'should read the unique name, version and package type of an unmanaged solution' {
        New-TestZip -Path $path -Content (Get-SolutionXml)

        $result = _readSolutionZipManifest -Path $path

        $result.UniqueName | Should -Be 'MySolution'
        $result.Version | Should -Be ([version]'1.2.3.45')
        $result.Managed | Should -BeFalse
    }

    It 'should read a managed solution' {
        New-TestZip -Path $path -Content (Get-SolutionXml -Managed '1')

        (_readSolutionZipManifest -Path $path).Managed | Should -BeTrue
    }

    It 'should trim spaces around the values' {
        New-TestZip -Path $path -Content (Get-SolutionXml -UniqueName ' MySolution ' -Version ' 1.2.3.45 ' -Managed ' 0 ')

        $result = _readSolutionZipManifest -Path $path

        $result.UniqueName | Should -Be 'MySolution'
        $result.Version | Should -Be ([version]'1.2.3.45')
    }

    It 'should read a path that contains brackets' {
        $path = Join-Path $TestDrive 'agent[1]' 'MySolution.zip'
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        New-TestZip -Path $path -Content (Get-SolutionXml)

        (_readSolutionZipManifest -Path $path).UniqueName | Should -Be 'MySolution'
    }

    It 'should throw when the zip file has no solution.xml at its root' {
        New-TestZip -Path $path -EntryName 'Other/Solution.xml' -Content (Get-SolutionXml)

        { _readSolutionZipManifest -Path $path } | Should -Throw "*has no 'solution.xml' file at its root*"
    }

    It 'should read a path on a PowerShell drive' {
        New-TestZip -Path $path -Content (Get-SolutionXml)

        (_readSolutionZipManifest -Path "TestDrive:/$(Split-Path $path -Leaf)").UniqueName | Should -Be 'MySolution'
    }

    It 'should throw when the zip file does not exist' {
        { _readSolutionZipManifest -Path $path } | Should -Throw "*doesn't exist*"
    }

    It 'should name the zip file when solution.xml is not valid XML' {
        New-TestZip -Path $path -Content 'not xml'

        { _readSolutionZipManifest -Path $path } | Should -Throw "The 'solution.xml' file in '$path' isn't valid XML*"
    }

    It "should throw an error that names the file when the 'solution.xml' entry is damaged" {
        New-TestZip -Path $path -Content (Get-SolutionXml)
        # Set the compression method in the central directory to one that doesn't exist
        $bytes = [IO.File]::ReadAllBytes($path)
        for ($i = 0; $i -lt $bytes.Length - 4; $i++) {
            if ($bytes[$i] -eq 0x50 -and $bytes[$i + 1] -eq 0x4b -and $bytes[$i + 2] -eq 0x01 -and $bytes[$i + 3] -eq 0x02) {
                $bytes[$i + 10] = 99
                $bytes[$i + 11] = 0
            }
        }
        [IO.File]::WriteAllBytes($path, $bytes)

        { _readSolutionZipManifest -Path $path } | Should -Throw "The 'solution.xml' file in '$path' is damaged.*"
    }

    It 'should throw when the file is not a zip file' {
        Set-Content -Path $path -Value 'not a zip'

        { _readSolutionZipManifest -Path $path } | Should -Throw "*isn't a zip file*"
    }

    It 'should throw when solution.xml <description>' -ForEach @(
        @{ Description = 'has no unique name'; Content = '<ImportExportXml><SolutionManifest><Version>1.0</Version><Managed>0</Managed></SolutionManifest></ImportExportXml>' }
        @{ Description = 'has a version that is not a version number'; Content = '<ImportExportXml><SolutionManifest><UniqueName>A</UniqueName><Version>x</Version><Managed>0</Managed></SolutionManifest></ImportExportXml>' }
        @{ Description = "has the Managed value 2, which only unpacked source uses"; Content = '<ImportExportXml><SolutionManifest><UniqueName>A</UniqueName><Version>1.0</Version><Managed>2</Managed></SolutionManifest></ImportExportXml>' }
        @{ Description = 'has no SolutionManifest element'; Content = '<ImportExportXml />' }
    ) {
        New-TestZip -Path $path -Content $Content

        { _readSolutionZipManifest -Path $path } | Should -Throw "*must have the elements*"
    }
}
