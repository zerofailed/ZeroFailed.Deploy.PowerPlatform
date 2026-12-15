# <copyright file="_invokePowerPlatformApi.Tests.ps1" company="Endjin Limited">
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

Describe '_invokePowerPlatformApi' {

    BeforeEach {
        Mock _getPowerPlatformAccessToken { 'token-1' }
        Mock Start-Sleep {}
    }

    It 'should send the request with the API version and a token for the Power Platform API' {
        Set-Responses (New-Response -Content '{"id":"e1","displayName":"Contoso"}')

        $result = _invokePowerPlatformApi -Method GET -Path '/environmentmanagement/environments/e1'

        $result['displayName'] | Should -Be 'Contoso'
        Should -Invoke _getPowerPlatformAccessToken -Times 1 -ParameterFilter { $ResourceUrl -eq 'https://api.powerplatform.com' }
        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter {
            $Method -eq 'GET' -and $Uri -eq 'https://api.powerplatform.com/environmentmanagement/environments/e1?api-version=2024-10-01' -and $Headers.Authorization -eq 'Bearer token-1'
        }
    }

    It 'should add the API version after an existing query string' {
        Set-Responses (New-Response -Content '{"value":[]}')

        $null = _invokePowerPlatformApi -Method GET -Path "environmentmanagement/environments?`$filter=domainName eq 'x'" -ApiVersion '2022-03-01-preview'

        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter {
            $Uri -eq "https://api.powerplatform.com/environmentmanagement/environments?`$filter=domainName eq 'x'&api-version=2022-03-01-preview"
        }
    }

    It 'should send a body as JSON, and text as it is' {
        Set-Responses (New-Response -StatusCode 202), (New-Response -StatusCode 202)

        $null = _invokePowerPlatformApi -Method POST -Path 'a' -Body @{ displayName = 'Contoso' }
        $null = _invokePowerPlatformApi -Method POST -Path 'b' -Body '{"x":1}'

        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -like '*/a?*' -and $Body -eq '{"displayName":"Contoso"}' -and $ContentType -eq 'application/json; charset=utf-8' }
        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -like '*/b?*' -and $Body -eq '{"x":1}' }
    }

    It 'should return $null for a response with no body' {
        Set-Responses (New-Response -StatusCode 202)

        _invokePowerPlatformApi -Method DELETE -Path 'environmentmanagement/environments/e1' | Should -BeNullOrEmpty
    }

    It 'should follow next page links, in either case, and return the items from every page' {
        Set-Responses @(
            New-Response -Content '{"value":[{"id":"e1"}],"@odata.nextLink":"https://api.powerplatform.com/environmentmanagement/environments?page=2"}'
            New-Response -Content '{"value":[{"id":"e2"}],"@odata.nextlink":"https://API.powerplatform.com/environmentmanagement/environments?page=3"}'
            New-Response -Content '{"value":[{"id":"e3"}]}'
        )

        $result = _invokePowerPlatformApi -Method GET -Path 'environmentmanagement/environments' -All

        $result | ForEach-Object { $_['id'] } | Should -Be @('e1', 'e2', 'e3')
        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -eq 'https://api.powerplatform.com/environmentmanagement/environments?page=2' }
    }

    It 'should return an empty array for an empty collection, or a response with no body' -ForEach @(
        @{ Content = '{"value":[]}' }
        @{ Content = '' }
    ) {
        Set-Responses (New-Response -Content $Content)

        $result = _invokePowerPlatformApi -Method GET -Path 'environmentmanagement/environments' -All

        , $result | Should -BeOfType [object[]]
        $result.Count | Should -Be 0
    }

    It 'should not follow a next page link to another host' {
        Set-Responses (New-Response -Content '{"value":[],"@odata.nextLink":"https://example.com/steal"}')

        { _invokePowerPlatformApi -Method GET -Path 'environmentmanagement/environments' -All } |
            Should -Throw "The Power Platform API returned a next page link to another host: 'https://example.com/steal'.*"
        Should -Invoke _sendHttpRequest -Times 1
    }

    It 'should throw when -All gets a response that is not a collection' {
        Set-Responses (New-Response -Content '{"id":"e1"}')

        { _invokePowerPlatformApi -Method GET -Path 'environmentmanagement/environments/e1' -All } | Should -Throw "*has no 'value' list, so it isn't a collection."
    }

    It 'should throw when the response is not JSON' {
        Set-Responses (New-Response -Content '<html>')

        { _invokePowerPlatformApi -Method GET -Path 'x' } | Should -Throw "The Power Platform API returned a response to GET https://api.powerplatform.com/x?api-version=2024-10-01 that isn't JSON.*"
    }

    It 'should name the Power Platform API in an error, and retry a GET that failed with 503' {
        Set-Responses @(
            New-Response -StatusCode 503
            New-Response -StatusCode 404 -Content '{"error":{"code":"NotFound","message":"No such environment."}}'
        )

        { _invokePowerPlatformApi -Method GET -Path 'environmentmanagement/environments/e9' } |
            Should -Throw "The Power Platform API returned 404 for GET https://api.powerplatform.com/environmentmanagement/environments/e9?api-version=2024-10-01, after 1 retry. No such environment.*"
    }
}
