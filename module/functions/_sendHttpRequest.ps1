# <copyright file="_sendHttpRequest.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _sendHttpRequest {
    <#
    .SYNOPSIS
        Sends one HTTP request, and returns its status code, headers and content, whatever the status code.
    .DESCRIPTION
        A thin wrapper around Invoke-WebRequest with -SkipHttpErrorCheck, so that a response such as 429 or 404 is returned rather than thrown. The callers decide what each status code means, and their tests can replace this function with a mock.

        A network failure still throws: an HttpRequestException for a failure such as a name that doesn't resolve or a dropped connection, or a TaskCanceledException when the request takes longer than TimeoutSeconds.
    .PARAMETER Method
        The HTTP method.
    .PARAMETER Uri
        The absolute URL to send the request to.
    .PARAMETER Headers
        The request headers.
    .PARAMETER Body
        The request body, as text. Leave it out for a request with no body.
    .PARAMETER ContentType
        The content type of the body.
    .PARAMETER TimeoutSeconds
        The longest time to wait for the whole request. The default is 300 seconds. Without a time-out, a connection that stops responding would make the deployment wait for ever.
    .EXAMPLE
        _sendHttpRequest -Method GET -Uri 'https://contoso-dev.crm.dynamics.com/api/data/v9.2/WhoAmI' -Headers @{ Authorization = "Bearer $token" }

        Returns a hashtable with the keys StatusCode, Headers and Content.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $Method,

        [Parameter(Mandatory)]
        [string] $Uri,

        [Parameter()]
        [hashtable] $Headers = @{},

        [Parameter()]
        [string] $Body,

        [Parameter()]
        [string] $ContentType,

        [Parameter()]
        [ValidateRange(1, 3600)]
        [int] $TimeoutSeconds = 300
    )

    $request = @{
        Method = $Method
        Uri = $Uri
        Headers = $Headers
        SkipHttpErrorCheck = $true
        ConnectionTimeoutSeconds = $TimeoutSeconds
        ErrorAction = 'Stop'
    }
    if ($PSBoundParameters.ContainsKey('Body')) {
        $request.Body = [System.Text.Encoding]::UTF8.GetBytes($Body)
        $request.ContentType = $ContentType
    }

    $response = Invoke-WebRequest @request
    $content = $response.Content
    if ($content -is [byte[]]) {
        $content = [System.Text.Encoding]::UTF8.GetString($content)
    }

    @{
        StatusCode = [int] $response.StatusCode
        Headers = $response.Headers
        Content = [string] $content
    }
}
