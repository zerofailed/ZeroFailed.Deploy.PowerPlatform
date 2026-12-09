# <copyright file="_invokeDataverseWebApi.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _invokeDataverseWebApi {
    <#
    .SYNOPSIS
        Sends a request to the Web API of a Dataverse environment, and returns the response body.
    .DESCRIPTION
        Adds the access token and the OData headers, and turns a body that isn't text into JSON. Every request to the Dataverse Web API from this extension goes through this function, so that tests can replace it with a mock.

        Retries:

        - A 429 response means that Dataverse is limiting the requests. The function waits for the time in the Retry-After header, then sends the request again. Dataverse hasn't run the request, so this is safe for any method.
        - A 502, 503 or 504 response, a dropped connection or a time-out is retried only for GET, PUT, PATCH and DELETE. The server might have run the request already, and running a POST twice could create two records. For the same reason, these aren't retried for a change with an If-Match header that names a version (an ETag), or with an If-None-Match header: the second attempt would fail its own condition. 'If-Match: *', which only stops an upsert from creating a record, is still retried.
        - A network failure that a retry can't fix, such as a name that doesn't resolve or a certificate error, isn't retried.
        - A DELETE that returns 404 with the error code for a record that doesn't exist (0x80040217), after such a retry, has succeeded: the first attempt deleted the record.
        - After MaxRetries retries, the function throws.

        Errors: a response with any other status code that isn't 2xx throws an error with the status code, the method, the URL and the error message from Dataverse. A body that isn't a Dataverse error, such as an HTML page from a gateway, is shortened to its first 500 characters. A network failure after the last retry throws an error with the method, the URL and the original message.

        Paging: with -All, the function follows each '@odata.nextLink' and returns the items from every page. It only follows a link to the same environment, so that it never sends the token to another host. A response with a body but no 'value' list isn't a collection, so -All throws for it.

        The function reads the response with _convertFromDataverseJson, so text, including dates, stays exactly as Dataverse sent it. Each object is a dictionary whose names are case-sensitive. The function returns $null for a response with no body, such as 204 No Content. It only reads JSON, so it isn't for paths that return a raw value, such as '/$value'.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment, such as 'https://contoso-dev.crm.dynamics.com'.
    .PARAMETER Method
        The HTTP method.
    .PARAMETER Path
        The path after '/api/data/v9.2/', with any query string, such as "accounts?`$select=name".
    .PARAMETER Body
        The request body. Text is sent as it is. Any other value is turned into JSON.
    .PARAMETER Headers
        Extra request headers, such as 'If-Match' or 'Prefer'. They replace the default headers with the same name, except Authorization, which the function always sets from the Azure sign-in.
    .PARAMETER All
        Follows '@odata.nextLink' and returns the items in 'value' from every page, rather than the first page's body.
    .PARAMETER MaxRetries
        The most times to retry a request that Dataverse limited or couldn't handle. The default is 5.
    .PARAMETER MaxRetryDelaySeconds
        The longest time to wait before a retry. The default is 300 seconds, which is the longest that Dataverse's service protection limits ask a client to wait.
    .PARAMETER TimeoutSeconds
        The longest time to wait for each request. The default is 300 seconds. A request that takes longer is treated as a network failure.
    .EXAMPLE
        _invokeDataverseWebApi -EnvironmentUrl 'https://contoso-dev.crm.dynamics.com' -Method GET -Path "accounts?`$select=name" -All

        Returns every account's name, from all pages.
    .EXAMPLE
        _invokeDataverseWebApi -EnvironmentUrl $url -Method PATCH -Path "accounts($id)" -Body @{ name = 'Contoso' }

        Creates or updates the account with that ID.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [ValidateSet('GET', 'POST', 'PATCH', 'PUT', 'DELETE')]
        [string] $Method,

        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter()]
        [object] $Body,

        [Parameter()]
        [hashtable] $Headers = @{},

        [Parameter()]
        [switch] $All,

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

    $environment = $null
    if (![uri]::TryCreate($EnvironmentUrl.Trim(), [UriKind]::Absolute, [ref] $environment) -or $environment.Scheme -ne 'https') {
        throw "The environment URL '$EnvironmentUrl' isn't an absolute https URL, such as 'https://contoso-dev.crm.dynamics.com'."
    }
    $root = $environment.GetLeftPart([UriPartial]::Authority)
    $uri = "$root/api/data/v9.2/$($Path.TrimStart('/'))"

    $requestHeaders = @{
        'Accept' = 'application/json'
        'OData-MaxVersion' = '4.0'
        'OData-Version' = '4.0'
    }
    foreach ($name in $Headers.Keys) {
        $requestHeaders[$name] = $Headers[$name]
    }

    $request = @{ Method = $Method; TimeoutSeconds = $TimeoutSeconds }
    if ($PSBoundParameters.ContainsKey('Body') -and $null -ne $Body) {
        $request.Body = $Body -is [string] ? $Body : (ConvertTo-Json -InputObject $Body -Depth 20 -Compress)
        $request.ContentType = 'application/json; charset=utf-8'
    }

    # The server might have run a request that failed with one of these, so only retry a request that's safe to run twice
    $conditional = $false
    foreach ($name in $requestHeaders.Keys) {
        if (($name -eq 'If-Match' -and "$($requestHeaders[$name])".Trim() -ne '*') -or ($name -eq 'If-None-Match' -and $Method -ne 'GET')) {
            $conditional = $true
        }
    }
    $safeToRepeat = $Method -ne 'POST' -and !$conditional
    # A retry can't fix these, such as a name that doesn't resolve or a certificate error
    $permanentNetworkErrors = 'NameResolutionError', 'SecureConnectionError', 'UserAuthenticationError', 'ProxyTunnelError', 'ConfigurationLimitExceeded', 'InvalidResponse', 'VersionNegotiationError', 'UnsupportedExtendedConnect'
    $retryableServerErrors = $safeToRepeat ? @(502, 503, 504) : @()
    $items = [System.Collections.Generic.List[object]]::new()
    $describeRetries = { param ($count) switch ($count) { 0 { '' } 1 { ', after 1 retry' } default { ", after $_ retries" } } }

    while ($uri) {
        $attempt = 0
        $mightHaveRun = $false
        while ($true) {
            $attempt++
            $requestHeaders['Authorization'] = "Bearer $(_getPowerPlatformAccessToken -ResourceUrl $root)"
            Write-Verbose "Dataverse Web API: $Method $uri"
            try {
                $response = _sendHttpRequest @request -Uri $uri -Headers $requestHeaders
            }
            catch {
                $exception = $_.Exception
                $isNetworkFailure = ($exception -is [System.Net.Http.HttpRequestException] -and "$($exception.HttpRequestError)" -notin $permanentNetworkErrors) -or
                    $exception -is [System.IO.IOException] -or
                    $exception -is [System.Threading.Tasks.TaskCanceledException]
                if (!$isNetworkFailure) {
                    throw
                }
                if (!$safeToRepeat -or $attempt -gt $MaxRetries) {
                    $retries = & $describeRetries ($attempt - 1)
                    throw [System.Exception]::new("The request $Method $uri failed$retries. $($exception.Message)", $exception)
                }
                $mightHaveRun = $true
                $delay = _getHttpRetryDelay -Headers $null -Attempt $attempt -MaximumSeconds $MaxRetryDelaySeconds
                Write-Verbose "The request $Method $uri failed: $($exception.Message) Retrying in $delay seconds (retry $attempt of $MaxRetries)."
                Start-Sleep -Seconds $delay
                continue
            }

            $retryable = $response.StatusCode -eq 429 -or $response.StatusCode -in $retryableServerErrors
            if (!$retryable -or $attempt -gt $MaxRetries) {
                break
            }
            if ($response.StatusCode -ne 429) { $mightHaveRun = $true }
            $delay = _getHttpRetryDelay -Headers $response.Headers -Attempt $attempt -MaximumSeconds $MaxRetryDelaySeconds
            Write-Verbose "Dataverse returned $($response.StatusCode) for $Method $uri. Retrying in $delay seconds (retry $attempt of $MaxRetries)."
            Start-Sleep -Seconds $delay
        }

        if ($response.StatusCode -lt 200 -or $response.StatusCode -ge 300) {
            $message = $null
            $dataverseError = $null
            try {
                $dataverseError = (_convertFromDataverseJson $response.Content).error
            }
            catch {
                # The body isn't JSON
            }
            if ($Method -eq 'DELETE' -and $response.StatusCode -eq 404 -and $mightHaveRun -and "$($dataverseError.code)" -eq '0x80040217') {
                Write-Verbose "DELETE $uri returned 404 after a retry, so the first attempt deleted the record."
                return $null
            }
            if ($dataverseError.message) {
                $message = $dataverseError.code ? "$($dataverseError.message) (code $($dataverseError.code))" : $dataverseError.message
            }
            if (!$message) {
                $message = "$($response.Content)".Trim()
                if ($message.Length -gt 500) {
                    $message = "$($message.Substring(0, 500))..."
                }
            }
            $retries = & $describeRetries ($attempt - 1)
            throw "The Dataverse Web API returned $($response.StatusCode) for $Method $uri$retries. $message".TrimEnd()
        }

        $result = $null
        if (![string]::IsNullOrWhiteSpace($response.Content)) {
            try {
                $result = _convertFromDataverseJson $response.Content
            }
            catch {
                throw "The Dataverse Web API returned a response to $Method $uri that isn't JSON. $($_.Exception.Message)"
            }
        }
        if (!$All) {
            return , $result
        }

        if ($null -ne $result) {
            if ($result -isnot [System.Collections.IDictionary] -or !$result.ContainsKey('value')) {
                throw "The response to $Method $uri has no 'value' list, so it isn't a collection. Call the function without -All for a single record or an action."
            }
            foreach ($item in @($result['value'])) {
                $items.Add($item)
            }
        }
        $uri = $null
        $nextLink = $null -ne $result ? $result['@odata.nextLink'] : $null
        if ($nextLink) {
            if (!"$nextLink".StartsWith("$root/", [StringComparison]::OrdinalIgnoreCase)) {
                throw "The Dataverse Web API returned a next page link to another host: '$nextLink'. The function only follows links to '$root'."
            }
            $uri = $nextLink
        }
    }

    # The comma stops PowerShell from unrolling the list, so that a caller always gets an array
    , $items.ToArray()
}
