# <copyright file="_invokeDataverseWebApi.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _invokeDataverseWebApi {
    <#
    .SYNOPSIS
        Sends a request to the Web API of a Dataverse environment, and returns the response body.
    .DESCRIPTION
        Adds the access token and the OData headers, and turns a body that isn't text into JSON. Every request to the Dataverse Web API from this extension goes through this function, except a batch, which goes through _invokeDataverseBatch. Tests of the tasks can replace either with a mock.

        Retries and errors: the function sends each request through _sendDataverseRequest, which retries a 429 for any request. It retries a 502, 503 or 504 response, a dropped connection or a time-out only for a request that is safe to run twice (see _testDataverseRequestRepeatable). A response that isn't 2xx, after any retries, throws an error with the status code, the method, the URL and the error message from Dataverse. A DELETE that returns 404 after a retry, because the first attempt deleted the record, returns $null.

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

    $root = _getDataverseEnvironmentRoot -EnvironmentUrl $EnvironmentUrl
    $uri = "$root/api/data/v9.2/$($Path.TrimStart('/'))"

    $send = @{
        ResourceUrl = $root
        Method = $Method
        Headers = $Headers
        SafeToRepeat = _testDataverseRequestRepeatable -Method $Method -Headers $Headers
        MaxRetries = $MaxRetries
        MaxRetryDelaySeconds = $MaxRetryDelaySeconds
        TimeoutSeconds = $TimeoutSeconds
    }
    if ($PSBoundParameters.ContainsKey('Body') -and $null -ne $Body) {
        $send.Body = $Body -is [string] ? $Body : (ConvertTo-Json -InputObject $Body -Depth 20 -Compress)
        $send.ContentType = 'application/json; charset=utf-8'
    }

    $items = [System.Collections.Generic.List[object]]::new()
    while ($uri) {
        $response = _sendDataverseRequest @send -Uri $uri
        if ($null -eq $response) {
            # A DELETE that the first attempt completed
            return $null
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
