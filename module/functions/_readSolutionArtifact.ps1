# <copyright file="_readSolutionArtifact.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _readSolutionArtifact {
    <#
    .SYNOPSIS
        Finds the zip file of a solution in the build's artefacts, from the solution's manifest.
    .DESCRIPTION
        ZeroFailed.Build.PowerPlatform writes each solution's zip files and a 'manifest.json' into '<ArtifactsPath>/<Name>'. The manifest lists the zip files, with their package types, and paths relative to its own folder.

        The function reads the manifest, chooses a zip file, and checks that the zip file holds the solution, version and package type that the manifest lists. Without -PackageType, the manifest must list exactly one zip file. Returns a hashtable with:

        - Name: the solution's name in the build.
        - UniqueName: the solution's unique name in Dataverse, from the zip file.
        - Version: the version from the zip file, as text.
        - PackageType: 'Managed' or 'Unmanaged'.
        - Path: the full path of the zip file.
        - SettingsTemplatePath: the full path of the solution's deployment settings template, or $null when the manifest lists none.
    .PARAMETER ArtifactsPath
        The folder that holds a folder for each solution, such as '_packages/powerplatform'.
    .PARAMETER Name
        The solution's name in the build, which is the name of its folder.
    .PARAMETER PackageType
        'Managed' or 'Unmanaged'. Needed when the build packed both.
    .EXAMPLE
        _readSolutionArtifact -ArtifactsPath ./_packages/powerplatform -Name Contoso -PackageType Managed

        Returns the managed zip file of the solution 'Contoso'.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $ArtifactsPath,

        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter()]
        [AllowEmptyString()]
        [AllowNull()]
        [string] $PackageType
    )

    # A name or path with folders in it could point outside the artefacts folder. The build uses plain names.
    $isPlainName = { param ($Value) $Value -and $Value -notin '.', '..' -and $Value.IndexOfAny([char[]] '/\') -lt 0 }
    if (!(& $isPlainName $Name)) {
        throw "The solution name '$Name' isn't a plain folder name. It must be the name of the solution's folder in '$ArtifactsPath'."
    }

    $folder = Join-Path $ArtifactsPath $Name
    $manifestPath = Join-Path $folder 'manifest.json'
    if (!(Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        throw "The solution '$Name' has no manifest at '$manifestPath'. The build writes it, in its 'writeSolutionManifest' task. Check 'PowerPlatformSolutionArtifactsPath' and the solution's name."
    }

    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
    }
    catch {
        throw "The manifest '$manifestPath' isn't valid JSON. $($_.Exception.Message)"
    }
    if ($manifest -isnot [System.Collections.IDictionary] -or $manifest['schemaVersion'] -ne 1 -or !$manifest['uniqueName'] -or !$manifest['version'] -or $manifest['packages'] -isnot [System.Collections.IList]) {
        throw "The manifest '$manifestPath' isn't one that this extension can read. It needs 'schemaVersion' 1, 'uniqueName', 'version' and a list of 'packages'."
    }

    $packages = @($manifest['packages'])
    if ($packages | Where-Object { $_ -isnot [System.Collections.IDictionary] }) {
        throw "The manifest '$manifestPath' isn't one that this extension can read. Each of its 'packages' must be an object, with 'packageType' and 'path'."
    }
    $available = ($packages | ForEach-Object { $_['packageType'] }) -join ' and '
    if ($PackageType) {
        $packages = @($packages | Where-Object { $_['packageType'] -eq $PackageType })
        if ($packages.Count -ne 1) {
            throw "The build didn't pack the solution '$Name' as $PackageType. Its manifest lists $($available ? $available : 'no packages')."
        }
    }
    elseif ($packages.Count -ne 1) {
        throw "The build packed the solution '$Name' as $($available ? $available : 'nothing'), so set 'packageType' for it in 'ppSolutions' to choose one."
    }

    $package = $packages[0]
    $packageTypeName = @('Managed', 'Unmanaged') | Where-Object { $_ -eq $package['packageType'] }
    if (!$packageTypeName) {
        throw "The manifest '$manifestPath' lists a package of the type '$($package['packageType'])'. It must be 'Managed' or 'Unmanaged'."
    }
    $zipName = "$($package['path'])"
    if (!(& $isPlainName $zipName)) {
        throw "The manifest '$manifestPath' gives the path '$zipName' for the $packageTypeName zip file. It must be a file name, with no folders, because the zip file is next to the manifest."
    }
    $zipPath = Join-Path $folder $zipName
    if (!(Test-Path -LiteralPath $zipPath -PathType Leaf)) {
        throw "The zip file '$zipPath', which the manifest of the solution '$Name' lists, doesn't exist."
    }

    # The import reads the zip file, so check that it holds the solution that the manifest describes
    $zip = _readSolutionZipManifest -Path $zipPath
    $manifestVersion = $null
    if ($zip.UniqueName -ne $manifest['uniqueName'] -or ![version]::TryParse("$($manifest['version'])", [ref] $manifestVersion) -or $zip.Version -ne $manifestVersion) {
        throw "The zip file '$zipPath' holds the solution '$($zip.UniqueName)' $($zip.Version), but its manifest says '$($manifest['uniqueName'])' $($manifest['version'])."
    }
    if ($zip.Managed -ne ($packageTypeName -eq 'Managed')) {
        throw "The zip file '$zipPath' doesn't hold a $($packageTypeName.ToLowerInvariant()) solution, but its manifest lists it as $packageTypeName."
    }

    $templatePath = $null
    $templateName = $manifest['deploymentSettingsTemplate']
    if ($null -ne $templateName) {
        if ($templateName -isnot [string]) {
            throw "The manifest '$manifestPath' isn't one that this extension can read. Its 'deploymentSettingsTemplate' must be a file name, or null."
        }
        if (!(& $isPlainName $templateName)) {
            throw "The manifest '$manifestPath' gives the path '$templateName' for the deployment settings template. It must be a file name, with no folders, because the template is next to the manifest."
        }
        $templatePath = Join-Path $folder $templateName
        if (!(Test-Path -LiteralPath $templatePath -PathType Leaf)) {
            throw "The deployment settings template '$templatePath', which the manifest of the solution '$Name' lists, doesn't exist."
        }
        $templatePath = Convert-Path -LiteralPath $templatePath
    }

    return @{
        Name = $Name
        UniqueName = $zip.UniqueName
        Version = "$($zip.Version)"
        PackageType = $packageTypeName
        Path = Convert-Path -LiteralPath $zipPath
        SettingsTemplatePath = $templatePath
    }
}
