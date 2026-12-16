# <copyright file="_invokeAzureBlobApi.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _invokeAzureBlobApi {
    <#
    .SYNOPSIS
        Sends one request to the Azure Blob Storage REST API, signed in with the Azure sign-in, and returns the response.
    .DESCRIPTION
        The function gets an access token for Azure Storage (https://storage.azure.com) from the Azure sign-in, and adds the 'x-ms-version' header that the Blob Storage REST API needs for it. It doesn't use account keys or SAS tokens. The Blob Storage REST API also works on accounts with a hierarchical namespace (ADLS Gen2).

        The function sends the request through _sendDataverseRequest, so it has the same retries: a 429 for any request, and a 502, 503 or 504, a dropped connection or a time-out for a GET or a PUT, which are safe to send twice.

        Each attempt can take up to an hour, because a blob holds a whole table, which can be large.

        Returns the response from _sendDataverseRequest, a hashtable with StatusCode, Headers and Content. Blob Storage starts its XML responses with a byte order mark, so the function removes one from the start of Content. A response that isn't 2xx throws an error with the status code, the method, the URL, and the error code and message from Blob Storage. A 403 error also says what to check: the identity's role, or the storage account's network rules.
    .PARAMETER Method
        The HTTP method: GET or PUT.
    .PARAMETER Uri
        The absolute URL of the container or blob, with any query parameters.
    .PARAMETER Body
        The request body, as text.
    .PARAMETER ContentType
        The content type of the body.
    .PARAMETER Headers
        Extra request headers, such as 'x-ms-blob-type'.
    .PARAMETER AllowNotFound
        Returns $null when the blob doesn't exist, rather than throwing an error. A container that doesn't exist still throws an error.
    .EXAMPLE
        _invokeAzureBlobApi -Method GET -Uri 'https://contosodata.blob.core.windows.net/backups/prod/manifest.json' -AllowNotFound

        Returns the manifest blob, or $null when there isn't one.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('GET', 'PUT')]
        [string] $Method,

        [Parameter(Mandatory)]
        [string] $Uri,

        [Parameter()]
        [string] $Body,

        [Parameter()]
        [string] $ContentType,

        [Parameter()]
        [hashtable] $Headers = @{},

        [Parameter()]
        [switch] $AllowNotFound
    )

    $send = @{
        ResourceUrl = 'https://storage.azure.com'
        Method = $Method
        Uri = $Uri
        Headers = @{ 'x-ms-version' = '2023-11-03' } + $Headers
        # Writing the same blob twice gives the same result
        SafeToRepeat = $true
        ReturnErrorResponse = $true
        ServiceName = 'Azure Blob Storage'
        TimeoutSeconds = 3600
    }
    if ($PSBoundParameters.ContainsKey('Body')) {
        $send.Body = $Body
        $send.ContentType = $ContentType
    }

    $response = _sendDataverseRequest @send
    # A byte order mark stops [xml] and System.Text.Json from reading the content
    $response.Content = "$($response.Content)".TrimStart([char] 0xFEFF)
    if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 300) {
        return $response
    }
    # Blob Storage returns errors as XML: <Error><Code>...</Code><Message>...</Message></Error>
    $code = $null
    $message = "$($response.Content)".Trim()
    try {
        $document = [xml] $response.Content
        if ($document.Error) {
            $code = "$($document.Error.Code)"
            # The message ends with lines that hold the request ID and time
            $message = @("$($document.Error.Message)" -split "`r?`n")[0].Trim()
        }
    }
    catch {
        # Not XML, such as an HTML page from a gateway
        $message = $message.Length -gt 500 ? $message.Substring(0, 500) : $message
    }
    if ($response.StatusCode -eq 404 -and $AllowNotFound -and $code -ne 'ContainerNotFound') {
        return $null
    }

    $text = "Azure Blob Storage returned $($response.StatusCode) for $Method $Uri$($response.RetryText)."
    if ($message) {
        $text = "$text $message"
    }
    if ($code) {
        $text = "$text (code $code)"
    }
    if ($code -eq 'AuthorizationPermissionMismatch') {
        $text = "$text The deployment's identity needs a data role on the storage account or the container: 'Storage Blob Data Contributor' to write, or 'Storage Blob Data Reader' to read. Roles such as Owner and Contributor aren't enough, because they only manage the account."
    }
    elseif ($response.StatusCode -eq 403) {
        $text = "$text Check that the storage account's network rules allow the network that the deployment runs on, and that the identity has a data role, such as 'Storage Blob Data Contributor'."
    }
    throw $text
}
