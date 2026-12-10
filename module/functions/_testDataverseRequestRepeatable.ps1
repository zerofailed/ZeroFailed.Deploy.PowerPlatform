# <copyright file="_testDataverseRequestRepeatable.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _testDataverseRequestRepeatable {
    <#
    .SYNOPSIS
        Returns whether a Dataverse Web API request is safe to send again after the server might have run it.
    .DESCRIPTION
        After a 502, 503 or 504 response, a dropped connection or a time-out, the server might have run the request already. Sending it again is safe only when a second run has the same effect as the first.

        Returns $false for:

        - POST, because running it twice could create two records.
        - A request with an If-Match header that names a version (an ETag). If the first attempt ran, the record has a new version, and the second attempt fails. 'If-Match: *' only requires the record to exist, so it is still safe.
        - A change with an If-None-Match header. 'If-None-Match: *' on a PATCH stops it from updating a record, so the second attempt fails if the first created the record.

        Returns $true for every other request.
    .PARAMETER Method
        The HTTP method.
    .PARAMETER Headers
        The request headers.
    .EXAMPLE
        _testDataverseRequestRepeatable -Method PATCH -Headers @{ 'If-Match' = '*' }

        Returns $true.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)]
        [string] $Method,

        [Parameter()]
        [System.Collections.IDictionary] $Headers = @{}
    )

    if ($Method -eq 'POST') {
        return $false
    }
    foreach ($name in @($Headers.Keys)) {
        if ($name -eq 'If-Match' -and "$($Headers[$name])".Trim() -ne '*') {
            return $false
        }
        if ($name -eq 'If-None-Match' -and $Method -ne 'GET') {
            return $false
        }
    }
    $true
}
