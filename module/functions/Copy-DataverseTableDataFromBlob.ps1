# <copyright file="Copy-DataverseTableDataFromBlob.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Copy-DataverseTableDataFromBlob {
    <#
    .SYNOPSIS
        Downloads a data export from Azure Blob Storage to a folder.
    .DESCRIPTION
        The export is under a prefix in a container, as Copy-DataverseTableDataToBlob uploads it. The function downloads the manifest, and the files that it lists, to a folder with the same paths. Read the folder with Read-DataverseTableData.

        The function signs in to Blob Storage with the Azure sign-in from 'connectAzure', and doesn't use account keys or SAS tokens. The deployment's identity needs the role 'Storage Blob Data Reader' on the storage account or the container. The function uses the Blob Storage REST API, which also works on accounts with a hierarchical namespace (ADLS Gen2).

        The folder must be empty or not exist. The function writes each file as it downloads it, so that a large export doesn't have to fit in memory, and writes the manifest last. So a folder without a manifest holds a download that didn't finish. It downloads only the files that the manifest lists, so other blobs under the prefix are left out.

        Returns an object with these properties:

        - Path: the folder's full path.
        - Files: the number of files that the function downloaded.
    .PARAMETER ContainerUrl
        The container's URL, such as 'https://contosodata.blob.core.windows.net/backups'.
    .PARAMETER Prefix
        The prefix of the export's blobs, such as 'contoso-prod/2026-12-16T120000Z'.
    .PARAMETER Path
        The folder to download the export to. It must be empty or not exist.
    .EXAMPLE
        ```powershell
        Copy-DataverseTableDataFromBlob -ContainerUrl 'https://contosodata.blob.core.windows.net/backups' -Prefix 'contoso-prod/2026-12-16T120000Z' -Path ./restore
        $data = Read-DataverseTableData -Path ./restore
        ```

        Downloads the export, and reads it for Import-DataverseTableData.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $ContainerUrl,

        [Parameter(Mandatory)]
        [string] $Prefix,

        [Parameter(Mandatory)]
        [string] $Path
    )

    $location = _resolveAzureBlobLocation -ContainerUrl $ContainerUrl -Prefix $Prefix

    # Resolve the path as PowerShell does, so that '~' and drives such as 'TestDrive:' work
    $folder = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    _assertEmptyExportFolder -Folder $folder -Action Download

    $manifestUrl = "$($location.Url)/manifest.json"
    $response = _invokeAzureBlobApi -Method GET -Uri $manifestUrl -AllowNotFound
    if ($null -eq $response) {
        throw "There's no manifest.json under '$($location.Url)/', so it doesn't hold a complete export."
    }
    $manifestText = $response.Content
    try {
        $manifest = _convertFromDataverseJson $manifestText
    }
    catch {
        throw "The blob '$manifestUrl' isn't valid JSON. $($_.Exception.Message)"
    }
    # The function returns its list as one object, so assign it before going through it
    $files = _getDataverseExportFiles -Manifest $manifest -Source $manifestUrl

    $encoding = [System.Text.UTF8Encoding]::new($false)
    $write = {
        param ($RelativePath, $Text)
        $file = Join-Path $folder $RelativePath
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $file) -Force
        [System.IO.File]::WriteAllText($file, $Text, $encoding)
    }
    # Write each file as it arrives, and the manifest last, which marks the download as complete
    foreach ($entry in $files) {
        $url = "$($location.Url)/$($entry.RelativePath)"
        $blob = _invokeAzureBlobApi -Method GET -Uri $url -AllowNotFound
        if ($null -eq $blob) {
            throw "The export at '$($location.Url)' has no blob for the $($entry.Kind) '$($entry.Name)'. It should be '$url'."
        }
        & $write $entry.RelativePath $blob.Content
    }
    & $write 'manifest.json' $manifestText

    [pscustomobject]@{ Path = $folder; Files = $files.Count + 1 }
}
