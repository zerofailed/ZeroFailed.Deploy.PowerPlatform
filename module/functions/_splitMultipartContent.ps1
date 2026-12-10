# <copyright file="_splitMultipartContent.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _splitMultipartContent {
    <#
    .SYNOPSIS
        Splits a multipart body, such as the response to a Dataverse $batch request, into its parts.
    .DESCRIPTION
        Reads the boundary from the content type, then returns one hashtable for each part, in order, with:

        - Headers: the part's headers, in a hashtable whose names ignore case.
        - Content: the rest of the part, as text.

        The function ignores any text before the first boundary and after the closing boundary. It accepts CRLF or LF line endings, and returns the content with CRLF line endings. It throws when the content type has no boundary.
    .PARAMETER ContentType
        The content type of the body, such as 'multipart/mixed; boundary=batchresponse_1'.
    .PARAMETER Content
        The multipart body.
    .EXAMPLE
        _splitMultipartContent -ContentType $contentType -Content $response.Content

        Returns the parts of a batch response.
    #>
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param (
        [Parameter(Mandatory)]
        [string] $ContentType,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Content
    )

    if ($ContentType -notmatch '(?i)(?:^|;)\s*boundary\s*=\s*(?:"([^"]+)"|([^;\s]+))') {
        throw "The content type '$ContentType' has no multipart boundary."
    }
    $boundary = $Matches[1] ? $Matches[1] : $Matches[2]

    $parts = [System.Collections.Generic.List[hashtable]]::new()
    $current = $null
    foreach ($line in $Content -split '\r?\n') {
        $trimmed = $line.TrimEnd()
        if ($trimmed -ceq "--$boundary" -or $trimmed -ceq "--$boundary--") {
            if ($null -ne $current) {
                $parts.Add($current)
            }
            if ($trimmed -ceq "--$boundary--") {
                $current = $null
                break
            }
            $current = @{ HeaderLines = [System.Collections.Generic.List[string]]::new(); ContentLines = [System.Collections.Generic.List[string]]::new(); InHeaders = $true }
            continue
        }
        if ($null -eq $current) {
            continue
        }
        if ($current.InHeaders) {
            if ($line -eq '') { $current.InHeaders = $false } else { $current.HeaderLines.Add($line) }
        }
        else {
            $current.ContentLines.Add($line)
        }
    }
    if ($null -ne $current) {
        # The body ended without a closing boundary
        $parts.Add($current)
    }

    $result = foreach ($part in $parts) {
        $headers = [hashtable]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($headerLine in $part.HeaderLines) {
            $name, $value = $headerLine -split ':', 2
            $headers[$name.Trim()] = "$value".Trim()
        }
        @{ Headers = $headers; Content = $part.ContentLines -join "`r`n" }
    }
    # The comma stops PowerShell from unrolling the list, so that a caller always gets an array
    , @($result)
}
