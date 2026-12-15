# <copyright file="_sendDataverseRequest.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _sendDataverseRequest {
    <#
    .SYNOPSIS
        Sends one request to the Dataverse Web API or the Power Platform API, with the access token, the OData headers and retries, and returns the response.
    .DESCRIPTION
        _invokeDataverseWebApi and _invokeDataverseBatch send their requests through this function, and so does _invokePowerPlatformApi. It adds the default headers (Accept, OData-MaxVersion and OData-Version), then the caller's headers, then an Authorization header with a token from the Azure sign-in. It gets the token again for each attempt, from the cache, so that a long wait doesn't leave it with an expired token.

        Retries:

        - A 429 response means that the service is limiting the requests. The function waits for the time in the Retry-After header, then sends the request again. Dataverse hasn't run the request, so this is safe for any request.
        - A 502, 503 or 504 response, a dropped connection or a time-out is retried only when SafeToRepeat is true, because the server might have run the request already.
        - A network failure that a retry can't fix, such as a name that doesn't resolve or a certificate error, isn't retried.
        - For the Dataverse Web API, a DELETE that returns 404 with the error code for a record that doesn't exist (0x80040217), after such a retry, has succeeded: the first attempt deleted the record. The function returns $null for it.
        - After MaxRetries retries, the function stops retrying.

        The function returns the response from _sendHttpRequest, a hashtable with StatusCode, Headers and Content, and adds RetryText, such as ', after 2 retries', for error messages. A response that isn't 2xx throws an error with the status code, the method, the URL and the service's error message, unless ReturnErrorResponse is set. A network failure after the last retry throws an error with the method, the URL and the original message. Its Data['DataverseRequestMightHaveRun'] is $true, because the request might have reached the server.
    .PARAMETER ResourceUrl
        The scheme and host of the environment, from _getDataverseEnvironmentRoot. The function gets the access token for this resource.
    .PARAMETER Method
        The HTTP method.
    .PARAMETER Uri
        The absolute URL of the request.
    .PARAMETER Body
        The request body, as text. Leave it out for a request with no body.
    .PARAMETER ContentType
        The content type of the body.
    .PARAMETER Headers
        Extra request headers. They replace the default headers with the same name, except Authorization, which the function always sets.
    .PARAMETER SafeToRepeat
        Whether the request is safe to send again after the server might have run it. See _testDataverseRequestRepeatable.
    .PARAMETER ReturnErrorResponse
        Returns a response that isn't 2xx, after any retries, rather than throwing. _invokeDataverseBatch uses this, because Dataverse returns a failed batch as a 400 response with a multipart body.
    .PARAMETER ServiceName
        The name of the service in messages. The default is 'Dataverse Web API'. _invokePowerPlatformApi sends its requests through this function too, as the 'Power Platform API'.
    .PARAMETER MaxRetries
        The most times to retry a request. The default is 5.
    .PARAMETER MaxRetryDelaySeconds
        The longest time to wait before a retry. The default is 300 seconds.
    .PARAMETER TimeoutSeconds
        The longest time to wait for each attempt. The default is 300 seconds.
    .EXAMPLE
        _sendDataverseRequest -ResourceUrl $root -Method GET -Uri "$root/api/data/v9.2/WhoAmI" -SafeToRepeat $true

        Returns the response, after any retries.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $ResourceUrl,

        [Parameter(Mandatory)]
        [string] $Method,

        [Parameter(Mandatory)]
        [string] $Uri,

        [Parameter()]
        [string] $Body,

        [Parameter()]
        [string] $ContentType,

        [Parameter()]
        [hashtable] $Headers = @{},

        [Parameter(Mandatory)]
        [bool] $SafeToRepeat,

        [Parameter()]
        [switch] $ReturnErrorResponse,

        [Parameter()]
        [string] $ServiceName = 'Dataverse Web API',

        [Parameter()]
        [ValidateRange(0, 100)]
        [int] $MaxRetries = 5,

        [Parameter()]
        [ValidateRange(1, 3600)]
        [int] $MaxRetryDelaySeconds = 300,

        [Parameter()]
        [ValidateRange(1, 3600)]
        [int] $TimeoutSeconds = 300
    )

    $requestHeaders = @{
        'Accept' = 'application/json'
        'OData-MaxVersion' = '4.0'
        'OData-Version' = '4.0'
    }
    foreach ($name in $Headers.Keys) {
        $requestHeaders[$name] = $Headers[$name]
    }

    $request = @{ Method = $Method; Uri = $Uri; TimeoutSeconds = $TimeoutSeconds }
    if ($PSBoundParameters.ContainsKey('Body')) {
        $request.Body = $Body
        $request.ContentType = $ContentType
    }

    $retryableServerErrors = $SafeToRepeat ? @(502, 503, 504) : @()
    # A retry can't fix these, such as a name that doesn't resolve or a certificate error
    $permanentNetworkErrors = 'NameResolutionError', 'SecureConnectionError', 'UserAuthenticationError', 'ProxyTunnelError', 'ConfigurationLimitExceeded', 'InvalidResponse', 'VersionNegotiationError', 'UnsupportedExtendedConnect'
    $describeRetries = { param ($count) switch ($count) { 0 { '' } 1 { ', after 1 retry' } default { ", after $_ retries" } } }

    $attempt = 0
    $mightHaveRun = $false
    while ($true) {
        $attempt++
        $requestHeaders['Authorization'] = "Bearer $(_getPowerPlatformAccessToken -ResourceUrl $ResourceUrl)"
        Write-Verbose "$($ServiceName): $Method $Uri"
        try {
            $response = _sendHttpRequest @request -Headers $requestHeaders
        }
        catch {
            $exception = $_.Exception
            $isNetworkFailure = ($exception -is [System.Net.Http.HttpRequestException] -and "$($exception.HttpRequestError)" -notin $permanentNetworkErrors) -or
                $exception -is [System.IO.IOException] -or
                $exception -is [System.Threading.Tasks.TaskCanceledException]
            if (!$isNetworkFailure) {
                throw
            }
            if (!$SafeToRepeat -or $attempt -gt $MaxRetries) {
                $failure = [System.Exception]::new("The request $Method $Uri failed$(& $describeRetries ($attempt - 1)). $($exception.Message)", $exception)
                # The request might have reached the server, so a caller can say that it might have run
                $failure.Data['DataverseRequestMightHaveRun'] = $true
                throw $failure
            }
            $mightHaveRun = $true
            $delay = _getHttpRetryDelay -Headers $null -Attempt $attempt -MaximumSeconds $MaxRetryDelaySeconds
            Write-Verbose "The request $Method $Uri failed: $($exception.Message) Retrying in $delay seconds (retry $attempt of $MaxRetries)."
            Start-Sleep -Seconds $delay
            continue
        }

        $retryable = $response.StatusCode -eq 429 -or $response.StatusCode -in $retryableServerErrors
        if (!$retryable -or $attempt -gt $MaxRetries) {
            break
        }
        if ($response.StatusCode -ne 429) { $mightHaveRun = $true }
        $delay = _getHttpRetryDelay -Headers $response.Headers -Attempt $attempt -MaximumSeconds $MaxRetryDelaySeconds
        Write-Verbose "The $ServiceName returned $($response.StatusCode) for $Method $Uri. Retrying in $delay seconds (retry $attempt of $MaxRetries)."
        Start-Sleep -Seconds $delay
    }

    $response.RetryText = & $describeRetries ($attempt - 1)
    if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 300) {
        return $response
    }

    $dataverseError = _readDataverseError -Content $response.Content
    if ($ServiceName -eq 'Dataverse Web API' -and $Method -eq 'DELETE' -and $response.StatusCode -eq 404 -and $mightHaveRun -and $dataverseError.Code -eq '0x80040217') {
        Write-Verbose "DELETE $Uri returned 404 after a retry, so the first attempt deleted the record."
        return $null
    }
    if ($ReturnErrorResponse) {
        return $response
    }
    throw "The $ServiceName returned $($response.StatusCode) for $Method $Uri$($response.RetryText). $($dataverseError.Message)".TrimEnd()
}
