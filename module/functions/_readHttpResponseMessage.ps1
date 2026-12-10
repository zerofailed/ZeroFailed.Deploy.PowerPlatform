# <copyright file="_readHttpResponseMessage.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _readHttpResponseMessage {
    <#
    .SYNOPSIS
        Reads an HTTP response written as text, such as one part of the response to a Dataverse $batch request.
    .DESCRIPTION
        A batch response holds each response as text: a status line such as 'HTTP/1.1 204 No Content', the headers, a blank line, then the body. The function returns a hashtable with:

        - StatusCode: the status code, as a number.
        - Headers: the headers, in a hashtable whose names ignore case.
        - Content: the body, as text.

        It throws when the first line isn't an HTTP status line.
    .PARAMETER Message
        The response, as text.
    .EXAMPLE
        _readHttpResponseMessage -Message "HTTP/1.1 204 No Content`r`nOData-EntityId: https://contoso-dev.crm.dynamics.com/api/data/v9.2/accounts(1)`r`n"

        Returns @{ StatusCode = 204; Headers = @{ 'OData-EntityId' = '...' }; Content = '' }.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Message
    )

    $lines = $Message -split '\r?\n'
    if ($lines[0] -notmatch '^HTTP/\d(?:\.\d)?\s+(\d{3})\b') {
        throw "The batch response has a part that isn't an HTTP response. It starts with '$($lines[0])'."
    }
    $statusCode = [int] $Matches[1]

    $headers = [hashtable]::new([StringComparer]::OrdinalIgnoreCase)
    $index = 1
    while ($index -lt $lines.Count -and $lines[$index] -ne '') {
        $name, $value = $lines[$index] -split ':', 2
        $headers[$name.Trim()] = "$value".Trim()
        $index++
    }

    @{
        StatusCode = $statusCode
        Headers = $headers
        Content = ($index + 1 -lt $lines.Count) ? ($lines[($index + 1)..($lines.Count - 1)] -join "`r`n").Trim() : ''
    }
}
