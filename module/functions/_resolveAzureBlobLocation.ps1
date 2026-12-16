# <copyright file="_resolveAzureBlobLocation.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _resolveAzureBlobLocation {
    <#
    .SYNOPSIS
        Checks a Blob Storage container URL and a prefix for a data export, and returns the URL of the export.
    .DESCRIPTION
        The container URL must be an https URL with the container's name as its only path segment, such as 'https://contosodata.blob.core.windows.net/backups', and no query string. The function doesn't accept a SAS token, because the export signs in with the Azure sign-in. It doesn't accept the ADLS Gen2 endpoint ('.dfs.'), because the functions use the Blob Storage REST API, which the '.blob.' endpoint of the same account serves.

        The prefix is the export's 'folder' in the container, such as 'contoso-prod/2026-12-16T120000Z'. Each of its segments may have letters, digits, '.', '_' and '-', and can't end with '.', because Azure Storage can lose a dot at the end of a segment.

        Returns a hashtable with these keys:

        - ContainerUrl: the container's URL, without a trailing '/'.
        - Prefix: the prefix, without a leading or trailing '/'.
        - Url: the URL of the export, the container's URL and the prefix.
    .PARAMETER ContainerUrl
        The container's URL.
    .PARAMETER Prefix
        The prefix of the export's blobs.
    .EXAMPLE
        _resolveAzureBlobLocation -ContainerUrl 'https://contosodata.blob.core.windows.net/backups/' -Prefix '/prod/2026-12-16/'

        Returns the URL 'https://contosodata.blob.core.windows.net/backups/prod/2026-12-16'.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $ContainerUrl,

        [Parameter(Mandatory)]
        [string] $Prefix
    )

    $uri = $null
    $text = $ContainerUrl.Trim().TrimEnd('/')
    $valid = [uri]::TryCreate($text, [UriKind]::Absolute, [ref] $uri) -and $uri.Scheme -eq 'https' -and !$uri.Query -and !$uri.Fragment -and
        $uri.AbsolutePath -cmatch '^/[a-z0-9][a-z0-9-]{1,61}[a-z0-9]\z'
    if (!$valid) {
        throw "The container URL '$ContainerUrl' isn't valid. It must be an https URL with the container's name as its path and no query string, such as 'https://contosodata.blob.core.windows.net/backups'."
    }

    if ($uri.Host -match '\.dfs\.') {
        throw "The container URL '$ContainerUrl' is an ADLS Gen2 ('.dfs.') URL. Use the account's Blob Storage URL, with '.blob.' in place of '.dfs.', which also works with a hierarchical namespace."
    }

    $cleanPrefix = $Prefix.Trim().Trim('/')
    $segments = @($cleanPrefix -split '/')
    if (!$cleanPrefix -or @($segments | Where-Object { $_ -cnotmatch '^[A-Za-z0-9._-]*[A-Za-z0-9_-]\z' }).Count -gt 0) {
        throw "The prefix '$Prefix' isn't valid. Each of its segments, between '/', may have letters, digits, '.', '_' and '-', and can't end with '.'."
    }

    $container = "$($uri.Scheme)://$($uri.Authority)$($uri.AbsolutePath)"
    @{ ContainerUrl = $container; Prefix = $cleanPrefix; Url = "$container/$cleanPrefix" }
}
