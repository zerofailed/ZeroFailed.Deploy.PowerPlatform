# <copyright file="_readSolutionArtifact.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_readSolutionZipManifest.ps1

    # Creates a solution zip file with a 'solution.xml' at its root
    function New-SolutionZip {
        param ([string] $Path, [string] $UniqueName, [string] $Version = '1.2.0.0', [bool] $Managed)
        $zip = [IO.Compression.ZipFile]::Open($Path, [IO.Compression.ZipArchiveMode]::Create)
        try {
            $writer = [IO.StreamWriter]::new($zip.CreateEntry('solution.xml').Open())
            $writer.Write("<ImportExportXml><SolutionManifest><UniqueName>$UniqueName</UniqueName><Version>$Version</Version><Managed>$($Managed ? 1 : 0)</Managed></SolutionManifest></ImportExportXml>")
            $writer.Dispose()
        }
        finally {
            $zip.Dispose()
        }
    }

    function New-Artifact {
        param (
            [object] $Manifest,
            [string[]] $Zips = @()
        )
        $folder = Join-Path $TestDrive 'powerplatform/Contoso'
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        if ($null -ne $Manifest) {
            ($Manifest -is [string] ? $Manifest : ($Manifest | ConvertTo-Json -Depth 5)) | Set-Content -Path (Join-Path $folder 'manifest.json')
        }
        foreach ($zip in $Zips) {
            New-SolutionZip -Path (Join-Path $folder $zip) -UniqueName contoso_core -Managed ($zip -like '*_Managed.zip')
        }
    }

    function New-Manifest {
        param ([string[]] $PackageTypes = @('Managed'))
        @{
            schemaVersion = 1
            name = 'Contoso'
            uniqueName = 'contoso_core'
            version = '1.2.0.0'
            packages = @($PackageTypes | ForEach-Object { @{ packageType = $_; path = "Contoso_1_2_0_0_$_.zip" } })
            deploymentSettingsTemplate = $null
        }
    }

    $artifactsPath = Join-Path $TestDrive 'powerplatform'
}

Describe '_readSolutionArtifact' {

    BeforeEach {
        Remove-Item -Path (Join-Path $TestDrive 'powerplatform') -Recurse -Force -ErrorAction Ignore
    }

    It 'should return the only package when there is no package type' {
        New-Artifact -Manifest (New-Manifest) -Zips 'Contoso_1_2_0_0_Managed.zip'

        $result = _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso

        $result.Name | Should -Be 'Contoso'
        $result.UniqueName | Should -Be 'contoso_core'
        $result.Version | Should -Be '1.2.0.0'
        $result.PackageType | Should -BeExactly 'Managed'
        $result.Path | Should -Be (Join-Path $artifactsPath 'Contoso/Contoso_1_2_0_0_Managed.zip')
    }

    It 'should choose the package of the type <packageType>, ignoring case' -ForEach @(
        @{ PackageType = 'managed'; Expected = 'Managed' }
        @{ PackageType = 'Unmanaged'; Expected = 'Unmanaged' }
    ) {
        New-Artifact -Manifest (New-Manifest -PackageTypes Managed, Unmanaged) -Zips 'Contoso_1_2_0_0_Managed.zip', 'Contoso_1_2_0_0_Unmanaged.zip'

        $result = _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso -PackageType $PackageType

        $result.PackageType | Should -BeExactly $Expected
        $result.Path | Should -BeLike "*_$Expected.zip"
    }

    It 'should throw when there are two packages and no package type' {
        New-Artifact -Manifest (New-Manifest -PackageTypes Managed, Unmanaged)

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The build packed the solution 'Contoso' as Managed and Unmanaged, so set 'packageType' for it in 'ppSolutions' to choose one."
    }

    It "should throw when the build didn't pack the package type" {
        New-Artifact -Manifest (New-Manifest -PackageTypes Unmanaged)

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso -PackageType Managed } | Should -Throw "The build didn't pack the solution 'Contoso' as Managed. Its manifest lists Unmanaged."
    }

    It 'should throw when the manifest lists no packages' {
        $manifest = New-Manifest
        $manifest.packages = @()
        New-Artifact -Manifest $manifest

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The build packed the solution 'Contoso' as nothing*"
        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso -PackageType Managed } | Should -Throw "*Its manifest lists no packages."
    }

    It 'should throw when there is no manifest' {
        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The solution 'Contoso' has no manifest at '*manifest.json'.*"
    }

    It "should throw when the manifest isn't JSON" {
        New-Artifact -Manifest '{ not json'

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The manifest '*manifest.json' isn't valid JSON.*"
    }

    It "should throw when the manifest <description>" -ForEach @(
        @{ Description = 'has another schema version'; Change = { param ($m) $m.schemaVersion = 2 } }
        @{ Description = 'has no unique name'; Change = { param ($m) $m.Remove('uniqueName') } }
        @{ Description = 'has no version'; Change = { param ($m) $m.version = '' } }
        @{ Description = 'has no list of packages'; Change = { param ($m) $m.packages = 'Managed' } }
    ) {
        $manifest = New-Manifest
        & $Change $manifest
        New-Artifact -Manifest $manifest

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The manifest '*manifest.json' isn't one that this extension can read.*"
    }

    It 'should throw when the manifest is a list' {
        New-Artifact -Manifest '[1, 2]'

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "*isn't one that this extension can read.*"
    }

    It 'should throw when a package has an unknown type' {
        New-Artifact -Manifest (New-Manifest -PackageTypes Both)

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "*lists a package of the type 'Both'. It must be 'Managed' or 'Unmanaged'."
    }

    It "should throw when the zip file doesn't exist" {
        New-Artifact -Manifest (New-Manifest)

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The zip file '*Contoso_1_2_0_0_Managed.zip', which the manifest of the solution 'Contoso' lists, doesn't exist."
    }

    It 'should throw when a package has no path' {
        $manifest = New-Manifest
        $manifest.packages[0].path = ''
        New-Artifact -Manifest $manifest

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "*gives the path '' for the Managed zip file. It must be a file name*"
    }

    It "should throw when the name '<name>' isn't a plain folder name" -ForEach @(
        @{ Name = '../Contoso' }
        @{ Name = 'Other\Contoso' }
        @{ Name = '..' }
        @{ Name = '.' }
    ) {
        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name $Name } | Should -Throw "The solution name '$Name' isn't a plain folder name.*"
    }

    It "should throw when a package's path '<path>' has folders in it" -ForEach @(
        @{ Path = '../Other/Other_Managed.zip' }
        @{ Path = 'sub\Contoso_Managed.zip' }
        @{ Path = '..' }
    ) {
        $manifest = New-Manifest
        $manifest.packages[0].path = $Path
        New-Artifact -Manifest $manifest

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The manifest '*manifest.json' gives the path '$Path' for the Managed zip file. It must be a file name, with no folders*"
    }

    It "should throw when a package isn't an object" {
        $manifest = New-Manifest
        $manifest.packages = @('Contoso_Managed.zip')
        New-Artifact -Manifest $manifest

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "*Each of its 'packages' must be an object, with 'packageType' and 'path'."
    }

    It "should throw when the zip file holds <description>" -ForEach @(
        @{ Description = 'another solution'; UniqueName = 'contoso_other'; Version = '1.2.0.0'; Managed = $true; Expected = "The zip file '*Contoso_1_2_0_0_Managed.zip' holds the solution 'contoso_other' 1.2.0.0, but its manifest says 'contoso_core' 1.2.0.0." }
        @{ Description = 'another version'; UniqueName = 'contoso_core'; Version = '1.1.0.0'; Managed = $true; Expected = "*holds the solution 'contoso_core' 1.1.0.0, but its manifest says 'contoso_core' 1.2.0.0." }
        @{ Description = 'an unmanaged solution'; UniqueName = 'contoso_core'; Version = '1.2.0.0'; Managed = $false; Expected = "The zip file '*Contoso_1_2_0_0_Managed.zip' doesn't hold a managed solution, but its manifest lists it as Managed." }
    ) {
        New-Artifact -Manifest (New-Manifest)
        New-SolutionZip -Path (Join-Path $artifactsPath 'Contoso/Contoso_1_2_0_0_Managed.zip') -UniqueName $UniqueName -Version $Version -Managed $Managed

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw $Expected
    }

    It "should accept a unique name in another case, and a version with fewer parts, and return the zip file's values" {
        $manifest = New-Manifest
        $manifest.uniqueName = 'Contoso_Core'
        $manifest.version = '1.2'
        New-Artifact -Manifest $manifest
        New-SolutionZip -Path (Join-Path $artifactsPath 'Contoso/Contoso_1_2_0_0_Managed.zip') -UniqueName contoso_core -Version '1.2' -Managed $true

        $result = _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso

        $result.UniqueName | Should -BeExactly 'contoso_core'
        $result.Version | Should -Be '1.2'
    }

    It "should throw when the manifest's version isn't a version number" {
        $manifest = New-Manifest
        $manifest.version = 'latest'
        New-Artifact -Manifest $manifest -Zips 'Contoso_1_2_0_0_Managed.zip'

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "*but its manifest says 'contoso_core' latest."
    }

    It 'should return no settings template when the manifest lists none' {
        New-Artifact -Manifest (New-Manifest) -Zips 'Contoso_1_2_0_0_Managed.zip'

        $result = _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso

        $result.SettingsTemplatePath | Should -BeNullOrEmpty
    }

    It 'should return the full path of the settings template' {
        $manifest = New-Manifest
        $manifest.deploymentSettingsTemplate = 'deploymentSettings.template.json'
        New-Artifact -Manifest $manifest -Zips 'Contoso_1_2_0_0_Managed.zip'
        Set-Content -Path (Join-Path $artifactsPath 'Contoso/deploymentSettings.template.json') -Value '{}'

        $result = _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso

        $result.SettingsTemplatePath | Should -Be (Convert-Path (Join-Path $artifactsPath 'Contoso/deploymentSettings.template.json'))
    }

    It 'should throw when the settings template is not a file name' {
        $manifest = New-Manifest
        $manifest.deploymentSettingsTemplate = @{ path = 'deploymentSettings.template.json' }
        New-Artifact -Manifest $manifest -Zips 'Contoso_1_2_0_0_Managed.zip'

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw "The manifest '*manifest.json' isn't one that this extension can read. Its 'deploymentSettingsTemplate' must be a file name, or null."
    }

    It "should throw when the settings template is '<template>'" -ForEach @(
        @{ Template = '../deploymentSettings.template.json'; Expected = "*gives the path '../deploymentSettings.template.json' for the deployment settings template. It must be a file name, with no folders*" }
        @{ Template = ''; Expected = "*gives the path '' for the deployment settings template*" }
        @{ Template = 'missing.json'; Expected = "The deployment settings template '*missing.json', which the manifest of the solution 'Contoso' lists, doesn't exist." }
    ) {
        $manifest = New-Manifest
        $manifest.deploymentSettingsTemplate = $Template
        New-Artifact -Manifest $manifest -Zips 'Contoso_1_2_0_0_Managed.zip'

        { _readSolutionArtifact -ArtifactsPath $artifactsPath -Name Contoso } | Should -Throw $Expected
    }
}
