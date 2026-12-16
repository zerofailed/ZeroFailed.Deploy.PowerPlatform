# <copyright file="Copy-DataverseTableDataToBlob.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Copy-DataverseTableDataToBlob {
    <#
    .SYNOPSIS
        Uploads a data export from a folder to Azure Blob Storage.
    .DESCRIPTION
        The folder holds an export from Export-DataverseTableData. The function uploads its files to blobs under a prefix in a container, with the same paths as in the folder, such as '<prefix>/tables/zfs_product.json'. Copy-DataverseTableDataFromBlob downloads them again.

        The function signs in to Blob Storage with the Azure sign-in from 'connectAzure', and doesn't use account keys or SAS tokens. The deployment's identity needs the role 'Storage Blob Data Contributor' on the storage account or the container. The function uses the Blob Storage REST API, which also works on accounts with a hierarchical namespace (ADLS Gen2).

        The function checks the folder's manifest and files before it uploads anything. It also checks that the prefix has no blobs, and that no parent of the prefix has a manifest, so that an export never mixes with other blobs. It uploads the manifest last, so a prefix without a manifest holds an upload that didn't finish.

        Returns an object with these properties:

        - Url: the URL of the export, the container's URL and the prefix.
        - Files: the number of files that the function uploaded.
    .PARAMETER Path
        The folder of the export.
    .PARAMETER ContainerUrl
        The container's URL, such as 'https://contosodata.blob.core.windows.net/backups'.
    .PARAMETER Prefix
        The prefix of the export's blobs, such as 'contoso-prod/2026-12-16T120000Z'. It must have no blobs.
    .EXAMPLE
        ```powershell
        Export-DataverseTableData -EnvironmentUrl 'https://contoso-prod.crm11.dynamics.com' -Tables 'zfs_product' -Path ./backup
        Copy-DataverseTableDataToBlob -Path ./backup -ContainerUrl 'https://contosodata.blob.core.windows.net/backups' -Prefix 'contoso-prod/2026-12-16T120000Z'
        ```

        Exports the products, and uploads the export to the container.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [string] $ContainerUrl,

        [Parameter(Mandatory)]
        [string] $Prefix
    )

    $location = _resolveAzureBlobLocation -ContainerUrl $ContainerUrl -Prefix $Prefix

    # Resolve the path as PowerShell does, so that '~' and drives such as 'TestDrive:' work
    $folder = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $manifestPath = Join-Path $folder 'manifest.json'
    if (!(Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        throw "The folder '$folder' has no manifest.json, so it doesn't hold a complete export."
    }
    $manifestText = [System.IO.File]::ReadAllText($manifestPath)
    try {
        $manifest = _convertFromDataverseJson $manifestText
    }
    catch {
        throw "The file '$manifestPath' isn't valid JSON. $($_.Exception.Message)"
    }
    # The function returns its list as one object, so assign it before going through it
    $files = _getDataverseExportFiles -Manifest $manifest -Source $manifestPath
    foreach ($entry in $files) {
        if (!(Test-Path -LiteralPath (Join-Path $folder $entry.RelativePath) -PathType Leaf)) {
            throw "The export in '$folder' has no file for the $($entry.Kind) '$($entry.Name)'. It should be '$(Join-Path $folder $entry.RelativePath)'."
        }
    }

    # The prefix can't be inside another export
    $segments = $location.Prefix -split '/'
    for ($count = 1; $count -lt $segments.Count; $count++) {
        $parent = $segments[0..($count - 1)] -join '/'
        if ($null -ne (_invokeAzureBlobApi -Method GET -Uri "$($location.ContainerUrl)/$parent/manifest.json" -AllowNotFound)) {
            throw "The prefix '$parent' in the container holds an export, so '$($location.Prefix)' would be inside it. Upload the export to a prefix outside other exports."
        }
    }

    # The prefix must have no blobs, so that the export doesn't mix with others. A page can be empty and still have a next page.
    $query = "$($location.ContainerUrl)?restype=container&comp=list&maxresults=1&prefix=$([uri]::EscapeDataString("$($location.Prefix)/"))"
    $marker = ''
    do {
        $listing = _invokeAzureBlobApi -Method GET -Uri ($marker ? "$query&marker=$([uri]::EscapeDataString($marker))" : $query)
        try {
            $results = ([xml] $listing.Content).DocumentElement
        }
        catch {
            throw "Azure Blob Storage returned a list of blobs for '$($location.ContainerUrl)' that isn't XML. $($_.Exception.Message)"
        }
        if ($results.SelectNodes('Blobs/Blob').Count -gt 0) {
            throw "The container already has blobs under '$($location.Prefix)/'. Upload the export to a new prefix, so that it doesn't mix with other blobs."
        }
        $marker = "$($results.SelectSingleNode('NextMarker').InnerText)"
    } while ($marker)

    $upload = {
        param ($RelativePath, $Text)
        $headers = @{ 'x-ms-blob-type' = 'BlockBlob' }
        $null = _invokeAzureBlobApi -Method PUT -Uri "$($location.Url)/$RelativePath" -Body $Text -ContentType 'application/json; charset=utf-8' -Headers $headers
    }
    foreach ($entry in $files) {
        & $upload $entry.RelativePath ([System.IO.File]::ReadAllText((Join-Path $folder $entry.RelativePath)))
    }
    & $upload 'manifest.json' $manifestText

    [pscustomobject]@{ Url = $location.Url; Files = $files.Count + 1 }
}
