# <copyright file="_invokeGraphApi.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_getHttpRetryDelay.ps1
    . $PSScriptRoot/_sendDataverseRequest.ps1
    . $PSScriptRoot/_testDataverseRequestRepeatable.ps1
    . $PSScriptRoot/_readDataverseError.ps1
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    # Make other functions available for mocking
    function _getPowerPlatformAccessToken { param ($ResourceUrl) }
    function _sendHttpRequest { param ($Method, $Uri, $Headers, $Body, $ContentType, $TimeoutSeconds) }

    # Returns the responses in order, one for each call to _sendHttpRequest
    function Set-Responses {
        param ([hashtable[]] $Responses)
        $script:responses = [System.Collections.Generic.Queue[hashtable]]::new($Responses)
        Mock _sendHttpRequest { $script:responses.Dequeue() }
    }

    function New-Response {
        param ([int] $StatusCode = 200, [string] $Content = '', [hashtable] $Headers = @{})
        @{ StatusCode = $StatusCode; Content = $Content; Headers = $Headers }
    }
}

Describe '_invokeGraphApi' {

    BeforeEach {
        Mock _getPowerPlatformAccessToken { 'token-1' }
        Mock Start-Sleep {}
    }

    It 'should send the request to the v1.0 endpoint with a token for Microsoft Graph' {
        Set-Responses (New-Response -Content '{"id":"g1","displayName":"Contoso makers"}')

        $result = _invokeGraphApi -Method GET -Path '/groups/g1'

        $result['displayName'] | Should -Be 'Contoso makers'
        Should -Invoke _getPowerPlatformAccessToken -Times 1 -ParameterFilter { $ResourceUrl -eq 'https://graph.microsoft.com' }
        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter {
            $Method -eq 'GET' -and $Uri -eq 'https://graph.microsoft.com/v1.0/groups/g1' -and $Headers.Authorization -eq 'Bearer token-1'
        }
    }

    It 'should send a body as JSON, and text as it is' {
        Set-Responses (New-Response -StatusCode 201 -Content '{"id":"g1"}'), (New-Response -StatusCode 204)

        $null = _invokeGraphApi -Method POST -Path 'groups' -Body @{ displayName = 'Contoso makers' }
        $null = _invokeGraphApi -Method PATCH -Path 'groups/g1' -Body '{"description":"x"}'

        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -like '*/groups' -and $Body -eq '{"displayName":"Contoso makers"}' -and $ContentType -eq 'application/json; charset=utf-8' }
        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -like '*/groups/g1' -and $Body -eq '{"description":"x"}' }
    }

    It 'should return $null for a response with no body' {
        Set-Responses (New-Response -StatusCode 204)

        _invokeGraphApi -Method PATCH -Path 'groups/g1' -Body @{ description = 'x' } | Should -BeNullOrEmpty
    }

    It 'should follow next page links and return the items from every page' {
        Set-Responses @(
            New-Response -Content '{"value":[{"id":"g1"}],"@odata.nextLink":"https://graph.microsoft.com/v1.0/groups?$skiptoken=2"}'
            New-Response -Content '{"value":[{"id":"g2"}]}'
        )

        $result = _invokeGraphApi -Method GET -Path 'groups' -All

        $result | ForEach-Object { $_['id'] } | Should -Be @('g1', 'g2')
        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -eq 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' }
    }

    It 'should return an empty array for an empty collection, or a response with no body' -ForEach @(
        @{ Content = '{"value":[]}' }
        @{ Content = '' }
    ) {
        Set-Responses (New-Response -Content $Content)

        $result = _invokeGraphApi -Method GET -Path 'groups' -All

        , $result | Should -BeOfType [object[]]
        $result.Count | Should -Be 0
    }

    It 'should not follow a next page link to another host' {
        Set-Responses (New-Response -Content '{"value":[],"@odata.nextLink":"https://example.com/steal"}')

        { _invokeGraphApi -Method GET -Path 'groups' -All } |
            Should -Throw "The Microsoft Graph API returned a next page link to another host: 'https://example.com/steal'.*"
        Should -Invoke _sendHttpRequest -Times 1
    }

    It 'should throw when -All gets a response that is not a collection' {
        Set-Responses (New-Response -Content '{"id":"g1"}')

        { _invokeGraphApi -Method GET -Path 'groups/g1' -All } | Should -Throw "*has no 'value' list, so it isn't a collection."
    }

    It 'should throw when the response is not JSON' {
        Set-Responses (New-Response -Content '<html>')

        { _invokeGraphApi -Method GET -Path 'x' } | Should -Throw "The Microsoft Graph API returned a response to GET https://graph.microsoft.com/v1.0/x that isn't JSON.*"
    }

    It 'should name Microsoft Graph in an error, and not retry a POST that failed with 503' {
        Set-Responses @(
            New-Response -StatusCode 503 -Content '{"error":{"code":"serviceNotAvailable","message":"Try again later."}}'
        )

        { _invokeGraphApi -Method POST -Path 'groups' -Body @{ displayName = 'x' } } |
            Should -Throw "The Microsoft Graph API returned 503 for POST https://graph.microsoft.com/v1.0/groups. Try again later.*"
        Should -Invoke _sendHttpRequest -Times 1
    }
}
