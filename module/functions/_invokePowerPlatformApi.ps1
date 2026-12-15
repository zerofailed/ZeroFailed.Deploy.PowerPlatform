# <copyright file="_invokePowerPlatformApi.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _invokePowerPlatformApi {
    <#
    .SYNOPSIS
        Sends a request to the Power Platform API, and returns the response body.
    .DESCRIPTION
        The Power Platform API (https://api.powerplatform.com) manages environments and other tenant-level resources. The function adds the 'api-version' query parameter and the access token, and turns a body that isn't text into JSON. It sends the request through _sendDataverseRequest, so it has the same retries: a 429 for any request, and a 502, 503 or 504, a dropped connection or a time-out only for a request that is safe to run twice. A response that isn't 2xx throws an error with the status code, the method, the URL and the error message.

        With -All, the function follows each '@odata.nextLink' (or '@odata.nextlink', as some operations write it) and returns the items in 'value' from every page. It only follows a link to the Power Platform API, so that it never sends the token to another host.

        The function reads the response with _convertFromDataverseJson, so each object is a dictionary whose names are case-sensitive. It returns $null for a response with no body.
    .PARAMETER Method
        The HTTP method.
    .PARAMETER Path
        The path after 'https://api.powerplatform.com/', with any query string but without 'api-version', such as "environmentmanagement/environments?`$filter=domainName eq 'contoso-test'".
    .PARAMETER Body
        The request body. Text is sent as it is. Any other value is turned into JSON.
    .PARAMETER ApiVersion
        The API version. The default is '2024-10-01'.
    .PARAMETER All
        Follows the next page links, and returns the items in 'value' from every page, rather than the first page's body.
    .EXAMPLE
        _invokePowerPlatformApi -Method GET -Path 'environmentmanagement/environments' -All

        Returns every environment that the signed-in identity can see.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('GET', 'POST', 'PATCH', 'PUT', 'DELETE')]
        [string] $Method,

        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter()]
        [object] $Body,

        [Parameter()]
        [string] $ApiVersion = '2024-10-01',

        [Parameter()]
        [switch] $All
    )

    $root = 'https://api.powerplatform.com'
    $relative = $Path.TrimStart('/')
    $separator = $relative.Contains('?') ? '&' : '?'
    $uri = "$root/$relative$($separator)api-version=$([uri]::EscapeDataString($ApiVersion))"

    $send = @{
        ResourceUrl = $root
        Method = $Method
        SafeToRepeat = _testDataverseRequestRepeatable -Method $Method -Headers @{}
        ServiceName = 'Power Platform API'
    }
    if ($PSBoundParameters.ContainsKey('Body') -and $null -ne $Body) {
        $send.Body = $Body -is [string] ? $Body : (ConvertTo-Json -InputObject $Body -Depth 20 -Compress)
        $send.ContentType = 'application/json; charset=utf-8'
    }

    $items = [System.Collections.Generic.List[object]]::new()
    while ($uri) {
        $response = _sendDataverseRequest @send -Uri $uri
        $result = $null
        if ($null -ne $response -and ![string]::IsNullOrWhiteSpace($response.Content)) {
            try {
                $result = _convertFromDataverseJson $response.Content
            }
            catch {
                throw "The Power Platform API returned a response to $Method $uri that isn't JSON. $($_.Exception.Message)"
            }
        }
        if (!$All) {
            return , $result
        }

        if ($null -ne $result) {
            if ($result -isnot [System.Collections.IDictionary] -or !$result.ContainsKey('value')) {
                throw "The response to $Method $uri has no 'value' list, so it isn't a collection."
            }
            foreach ($item in @($result['value'])) {
                $items.Add($item)
            }
        }

        $uri = $null
        $nextLink = $null -ne $result ? ($result['@odata.nextLink'] ?? $result['@odata.nextlink']) : $null
        if ($nextLink) {
            if (!"$nextLink".StartsWith("$root/", [StringComparison]::OrdinalIgnoreCase)) {
                throw "The Power Platform API returned a next page link to another host: '$nextLink'. The function only follows links to '$root'."
            }
            $uri = $nextLink
        }
    }

    # The comma stops PowerShell from unrolling the list, so that a caller always gets an array
    , $items.ToArray()
}
