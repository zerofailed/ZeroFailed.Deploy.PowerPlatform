# <copyright file="_newDataverseBatchContent.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _newDataverseBatchContent {
    <#
    .SYNOPSIS
        Builds the body of a Dataverse Web API $batch request that runs a list of changes in one change set.
    .DESCRIPTION
        Returns a hashtable with:

        - Body: the multipart/mixed body, with CRLF line endings, as the Web API requires.
        - ContentType: 'multipart/mixed; boundary=batch_<GUID>'.

        The changes go in one change set, so that Dataverse saves all of them or none of them. Each change is a part with a Content-ID from 1 upwards, in the order of the list, so that the responses can be matched to the requests. Each request URL is absolute.

        A body that isn't text is turned into JSON, as _invokeDataverseWebApi does, and sent with the content type 'application/json; type=entry', unless the change has its own Content-Type header. The method is written in capitals. The function throws for a method, a path, a header name or a header value with a line break, because it would break the format of the body.
    .PARAMETER EnvironmentRoot
        The scheme and host of the environment, from _getDataverseEnvironmentRoot.
    .PARAMETER Requests
        The changes, as hashtables with the keys Method, Path, and optionally Body and Headers. See _invokeDataverseBatch.
    .EXAMPLE
        _newDataverseBatchContent -EnvironmentRoot 'https://contoso-dev.crm.dynamics.com' -Requests @(@{ Method = 'PATCH'; Path = 'accounts(1)'; Body = @{ name = 'Contoso' } })

        Returns the body and the content type of a batch with one change set that holds one PATCH.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentRoot,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary[]] $Requests
    )

    $batchBoundary = "batch_$([guid]::NewGuid())"
    $changeSetBoundary = "changeset_$([guid]::NewGuid())"
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("--$batchBoundary")
    $lines.Add("Content-Type: multipart/mixed; boundary=$changeSetBoundary")
    $lines.Add('')

    $contentId = 0
    foreach ($request in $Requests) {
        $contentId++
        $lines.Add("--$changeSetBoundary")
        $lines.Add('Content-Type: application/http')
        $lines.Add('Content-Transfer-Encoding: binary')
        $lines.Add("Content-ID: $contentId")
        $lines.Add('')
        if ("$($request.Method)$($request.Path)" -match '[\r\n]') {
            throw "The method or path of request $contentId has a line break, which a batch request can't hold."
        }
        # A space would end the URL in the request line
        $lines.Add("$("$($request.Method)".ToUpperInvariant()) $EnvironmentRoot/api/data/v9.2/$("$($request.Path)".TrimStart('/').Replace(' ', '%20')) HTTP/1.1")

        $headers = $request.Headers ?? @{}
        $hasContentType = $false
        foreach ($name in @($headers.Keys)) {
            if ("$name$($headers[$name])" -match '[\r\n]') {
                throw "The header '$name' of request $contentId has a line break, which a batch request can't hold."
            }
            if ($name -eq 'Content-Type') { $hasContentType = $true }
            $lines.Add("${name}: $($headers[$name])")
        }

        if ($request.Contains('Body') -and $null -ne $request.Body) {
            if (!$hasContentType) {
                $lines.Add('Content-Type: application/json; type=entry')
            }
            $lines.Add('')
            $lines.Add(($request.Body -is [string] ? $request.Body : (ConvertTo-Json -InputObject $request.Body -Depth 20 -Compress)))
        }
        else {
            $lines.Add('')
        }
    }

    $lines.Add("--$changeSetBoundary--")
    $lines.Add('')
    $lines.Add("--$batchBoundary--")
    $lines.Add('')

    @{
        Body = $lines -join "`r`n"
        ContentType = "multipart/mixed; boundary=$batchBoundary"
    }
}
