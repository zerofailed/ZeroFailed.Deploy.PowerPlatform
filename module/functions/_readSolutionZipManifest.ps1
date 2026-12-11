# <copyright file="_readSolutionZipManifest.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _readSolutionZipManifest {
    <#
    .SYNOPSIS
        Reads the unique name, version and package type of a solution zip file.
    .DESCRIPTION
        Reads the 'SolutionManifest' element of the 'solution.xml' file at the root of a solution zip file. Returns a hashtable with these keys:

        - UniqueName: the solution's unique name in Dataverse.
        - Version: the solution version, as a [version].
        - Managed: true for a managed solution, false for an unmanaged one.
    .PARAMETER Path
        The path of the solution zip file.
    .EXAMPLE
        _readSolutionZipManifest -Path ./_packages/powerplatform/Products/Products_1.2.3.45_Unmanaged.zip

        Returns @{ UniqueName = 'Products'; Version = 1.2.3.45; Managed = $false }.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $Path
    )

    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "The solution zip file '$Path' doesn't exist."
    }

    # .NET needs a file system path, not a path on a PowerShell drive
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $fullPath = Convert-Path -LiteralPath $Path
    try {
        $zip = [IO.Compression.ZipFile]::OpenRead($fullPath)
    }
    catch [System.IO.InvalidDataException] {
        throw "The file '$Path' isn't a zip file. $($_.Exception.Message)"
    }
    try {
        $entry = $zip.Entries | Where-Object FullName -eq 'solution.xml' | Select-Object -First 1
        if (!$entry) {
            throw "The zip file '$Path' has no 'solution.xml' file at its root, so it isn't a solution zip file."
        }
        try {
            $reader = [IO.StreamReader]::new($entry.Open())
            try {
                $content = $reader.ReadToEnd()
            }
            finally {
                $reader.Dispose()
            }
            $xml = [xml]::new()
            $xml.LoadXml($content)
        }
        catch [System.Xml.XmlException] {
            throw "The 'solution.xml' file in '$Path' isn't valid XML. $($_.Exception.Message)"
        }
        catch [System.IO.InvalidDataException] {
            throw "The 'solution.xml' file in '$Path' is damaged. $($_.Exception.Message)"
        }
    }
    finally {
        $zip.Dispose()
    }

    $uniqueName = "$($xml.SelectSingleNode('/ImportExportXml/SolutionManifest/UniqueName').InnerText)".Trim()
    $versionText = "$($xml.SelectSingleNode('/ImportExportXml/SolutionManifest/Version').InnerText)"
    $managedText = "$($xml.SelectSingleNode('/ImportExportXml/SolutionManifest/Managed').InnerText)".Trim()
    $version = $null
    if (!$uniqueName -or ![version]::TryParse("$versionText".Trim(), [ref]$version) -or $managedText -notin '0', '1') {
        throw "The 'solution.xml' file in '$Path' must have the elements 'SolutionManifest/UniqueName', 'SolutionManifest/Version' with a version number, and 'SolutionManifest/Managed' with the value 0 or 1."
    }

    return @{
        UniqueName = $uniqueName
        Version = $version
        Managed = $managedText -eq '1'
    }
}
