# <copyright file="_sendHttpRequest.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_sendHttpRequest' {

    BeforeEach {
        Mock Invoke-WebRequest {
            [pscustomobject]@{ StatusCode = 404; Headers = @{ 'x-test' = @('1') }; Content = '{"error":{}}' }
        }
    }

    It 'should return the status code, headers and content, without throwing for an error status' {
        $response = _sendHttpRequest -Method GET -Uri 'https://contoso.example/api'

        $response.StatusCode | Should -Be 404
        $response.Headers['x-test'] | Should -Be @('1')
        $response.Content | Should -Be '{"error":{}}'
        Should -Invoke Invoke-WebRequest -Times 1 -ParameterFilter {
            $Method -eq 'GET' -and $Uri -eq 'https://contoso.example/api' -and $SkipHttpErrorCheck -and $null -eq $Body -and $ConnectionTimeoutSeconds -eq 300
        }
    }

    It 'should pass the time-out for the whole request' {
        $null = _sendHttpRequest -Method GET -Uri 'https://contoso.example/api' -TimeoutSeconds 30

        Should -Invoke Invoke-WebRequest -Times 1 -ParameterFilter { $ConnectionTimeoutSeconds -eq 30 }
    }

    It 'should send the body as UTF-8 bytes, with its content type' {
        $null = _sendHttpRequest -Method POST -Uri 'https://contoso.example/api' -Body '{"name":"Café"}' -ContentType 'application/json'

        Should -Invoke Invoke-WebRequest -Times 1 -ParameterFilter {
            [System.Text.Encoding]::UTF8.GetString($Body) -eq '{"name":"Café"}' -and $ContentType -eq 'application/json'
        }
    }

    It 'should send an empty body when it is given one' {
        $null = _sendHttpRequest -Method POST -Uri 'https://contoso.example/api' -Body '' -ContentType 'application/json'

        Should -Invoke Invoke-WebRequest -Times 1 -ParameterFilter { $Body.Length -eq 0 -and $ContentType -eq 'application/json' }
    }

    It 'should turn content that arrives as bytes into text' {
        Mock Invoke-WebRequest {
            [pscustomobject]@{ StatusCode = 200; Headers = @{}; Content = [System.Text.Encoding]::UTF8.GetBytes('{"a":1}') }
        }

        (_sendHttpRequest -Method GET -Uri 'https://contoso.example/api').Content | Should -BeExactly '{"a":1}'
    }

    It 'should let a network failure throw' {
        Mock Invoke-WebRequest { throw 'No such host is known.' }

        { _sendHttpRequest -Method GET -Uri 'https://contoso.example/api' } | Should -Throw 'No such host is known.'
    }
}
