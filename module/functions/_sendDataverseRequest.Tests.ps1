# <copyright file="_sendDataverseRequest.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_getHttpRetryDelay.ps1
    . $PSScriptRoot/_readDataverseError.ps1
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    # Make other functions available for mocking
    function _getPowerPlatformAccessToken { param ($ResourceUrl) }
    function _sendHttpRequest { param ($Method, $Uri, $Headers, $Body, $ContentType, $TimeoutSeconds) }

    $root = 'https://contoso-dev.crm.dynamics.com'
    $uri = "$root/api/data/v9.2/`$batch"

    function Set-Responses {
        param ([hashtable[]] $Responses)
        $script:responses = [System.Collections.Generic.Queue[hashtable]]::new($Responses)
        Mock _sendHttpRequest { $script:responses.Dequeue() }
    }
}

# Most of this function's behaviour is tested through _invokeDataverseWebApi.Tests.ps1
Describe '_sendDataverseRequest' {

    BeforeEach {
        Mock _getPowerPlatformAccessToken { 'token-1' }
        Mock Start-Sleep {}
    }

    It 'should send the body with its content type, and the default and caller headers' {
        Set-Responses @{ StatusCode = 200; Content = ''; Headers = @{} }

        $null = _sendDataverseRequest -ResourceUrl $root -Method POST -Uri $uri -Body '--b--' -ContentType 'multipart/mixed; boundary=b' -Headers @{ Prefer = 'odata.continue-on-error' } -SafeToRepeat $false

        Should -Invoke _getPowerPlatformAccessToken -Times 1 -ParameterFilter { $ResourceUrl -eq $root }
        Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter {
            $Body -eq '--b--' -and $ContentType -eq 'multipart/mixed; boundary=b' -and $Headers.Prefer -eq 'odata.continue-on-error' -and
            $Headers.'OData-Version' -eq '4.0' -and $Headers.Authorization -eq 'Bearer token-1' -and $TimeoutSeconds -eq 300
        }
    }

    It 'should return the response with an empty RetryText when it succeeds first time' {
        Set-Responses @{ StatusCode = 204; Content = ''; Headers = @{} }

        $response = _sendDataverseRequest -ResourceUrl $root -Method PATCH -Uri $uri -SafeToRepeat $true

        $response.StatusCode | Should -Be 204
        $response.RetryText | Should -BeExactly ''
    }

    It 'should return an error response, with its RetryText, when ReturnErrorResponse is set' {
        Set-Responses @(
            @{ StatusCode = 429; Content = ''; Headers = @{} }
            @{ StatusCode = 400; Content = '--batchresponse_1--'; Headers = @{} }
        )

        $response = _sendDataverseRequest -ResourceUrl $root -Method POST -Uri $uri -SafeToRepeat $false -ReturnErrorResponse

        $response.StatusCode | Should -Be 400
        $response.Content | Should -Be '--batchresponse_1--'
        $response.RetryText | Should -BeExactly ', after 1 retry'
    }

    It 'should not retry a 503 for a POST when SafeToRepeat is false, even with ReturnErrorResponse' {
        Set-Responses @{ StatusCode = 503; Content = ''; Headers = @{} }

        (_sendDataverseRequest -ResourceUrl $root -Method POST -Uri $uri -SafeToRepeat $false -ReturnErrorResponse).StatusCode | Should -Be 503
        Should -Invoke _sendHttpRequest -Times 1
    }

    It 'should retry a 503 when SafeToRepeat is true' {
        Set-Responses @(
            @{ StatusCode = 503; Content = ''; Headers = @{} }
            @{ StatusCode = 200; Content = ''; Headers = @{} }
        )

        (_sendDataverseRequest -ResourceUrl $root -Method POST -Uri $uri -SafeToRepeat $true).RetryText | Should -BeExactly ', after 1 retry'
        Should -Invoke _sendHttpRequest -Times 2
    }

    It 'should name the service in the error' {
        Set-Responses @{ StatusCode = 403; Content = '{"error":{"code":"Forbidden","message":"No access."}}'; Headers = @{} }

        { _sendDataverseRequest -ResourceUrl 'https://api.powerplatform.com' -Method GET -Uri 'https://api.powerplatform.com/x' -SafeToRepeat $true -ServiceName 'Power Platform API' } |
            Should -Throw 'The Power Platform API returned 403 for GET https://api.powerplatform.com/x. No access. (code Forbidden)'
    }

    It 'should not treat a 404 from another service as a deleted record' {
        Set-Responses @(
            @{ StatusCode = 503; Content = ''; Headers = @{} }
            @{ StatusCode = 404; Content = '{"error":{"code":"0x80040217","message":"Not found."}}'; Headers = @{} }
        )

        { _sendDataverseRequest -ResourceUrl 'https://api.powerplatform.com' -Method DELETE -Uri 'https://api.powerplatform.com/x' -SafeToRepeat $true -ServiceName 'Power Platform API' } |
            Should -Throw 'The Power Platform API returned 404 for DELETE https://api.powerplatform.com/x, after 1 retry.*'
    }
}
