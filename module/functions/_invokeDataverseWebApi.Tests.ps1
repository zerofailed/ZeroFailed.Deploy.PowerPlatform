# <copyright file="_invokeDataverseWebApi.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_getHttpRetryDelay.ps1
    . $PSScriptRoot/_sendDataverseRequest.ps1
    . $PSScriptRoot/_getDataverseEnvironmentRoot.ps1
    . $PSScriptRoot/_testDataverseRequestRepeatable.ps1
    . $PSScriptRoot/_readDataverseError.ps1
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    # Make other functions available for mocking
    function _getPowerPlatformAccessToken { param ($ResourceUrl) }
    function _sendHttpRequest { param ($Method, $Uri, $Headers, $Body, $ContentType, $TimeoutSeconds) }

    $environmentUrl = 'https://contoso-dev.crm.dynamics.com'
    $apiRoot = "$environmentUrl/api/data/v9.2"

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

Describe '_invokeDataverseWebApi' {

    BeforeEach {
        Mock _getPowerPlatformAccessToken { 'token-1' }
        Mock Start-Sleep {}
    }

    Context 'Requests' {
        It 'should send the request to the Web API, with the token and the OData headers' {
            Set-Responses (New-Response -Content '{"UserId":"00000000-0000-0000-0000-000000000001"}')

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'WhoAmI'

            $result.UserId | Should -Be '00000000-0000-0000-0000-000000000001'
            Should -Invoke _getPowerPlatformAccessToken -Times 1 -ParameterFilter { $ResourceUrl -eq $environmentUrl }
            Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter {
                $Method -eq 'GET' -and $Uri -eq "$apiRoot/WhoAmI" -and
                $Headers.Authorization -eq 'Bearer token-1' -and $Headers.Accept -eq 'application/json' -and
                $Headers.'OData-Version' -eq '4.0' -and $Headers.'OData-MaxVersion' -eq '4.0' -and
                $null -eq $Body
            }
        }

        It 'should build the URL from <Url> and <Path>' -ForEach @(
            @{ Url = 'https://contoso-dev.crm.dynamics.com/'; Path = '/accounts' }
            @{ Url = 'https://contoso-dev.crm.dynamics.com/main.aspx?appid=1'; Path = 'accounts' }
            @{ Url = ' https://CONTOSO-DEV.crm.dynamics.com '; Path = 'accounts' }
        ) {
            Set-Responses (New-Response -Content '{}')

            $null = _invokeDataverseWebApi -EnvironmentUrl $Url -Method GET -Path $Path

            Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -eq "$apiRoot/accounts" }
        }

        It 'should reject an environment URL that is <Description>' -ForEach @(
            @{ Description = 'not absolute'; Url = 'contoso-dev.crm.dynamics.com' }
            @{ Description = 'http'; Url = 'http://contoso-dev.crm.dynamics.com' }
        ) {
            { _invokeDataverseWebApi -EnvironmentUrl $Url -Method GET -Path 'accounts' } |
                Should -Throw "The environment URL '$Url' isn't an absolute https URL, such as 'https://contoso-dev.crm.dynamics.com'."
        }

        It 'should send a body that is not text as JSON' {
            Set-Responses (New-Response -StatusCode 204)

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method PATCH -Path 'accounts(1)' -Body @{ name = 'Contoso'; parent = @{ id = 2 } }

            $result | Should -BeNullOrEmpty
            Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter {
                $sent = $Body | ConvertFrom-Json
                $Method -eq 'PATCH' -and $sent.name -eq 'Contoso' -and $sent.parent.id -eq 2 -and $ContentType -eq 'application/json; charset=utf-8'
            }
        }

        It 'should send a text body as it is' {
            Set-Responses (New-Response -StatusCode 204)

            $null = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method POST -Path 'accounts' -Body '{"name":"as is"}'

            Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Body -ceq '{"name":"as is"}' }
        }

        It 'should let extra headers replace the defaults' {
            Set-Responses (New-Response -StatusCode 204)

            $null = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method PATCH -Path 'accounts(1)' -Body @{} -Headers @{ 'If-Match' = '*'; Accept = 'application/xml' }

            Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Headers.'If-Match' -eq '*' -and $Headers.Accept -eq 'application/xml' }
        }
    }

    Context 'Errors' {
        It 'should throw with the Dataverse error message and code' {
            Set-Responses (New-Response -StatusCode 404 -Content '{"error":{"code":"0x80040217","message":"account With Id = 1 Does Not Exist"}}')

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts(1)' } |
                Should -Throw "The Dataverse Web API returned 404 for GET $apiRoot/accounts(1). account With Id = 1 Does Not Exist (code 0x80040217)"
        }

        It 'should throw with the message alone when the error has no code' {
            Set-Responses (New-Response -StatusCode 400 -Content '{"error":{"message":"Bad request"}}')

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } |
                Should -Throw "The Dataverse Web API returned 400 for GET $apiRoot/accounts. Bad request"
        }

        It 'should throw with the body when it is not a Dataverse error' {
            Set-Responses (New-Response -StatusCode 401 -Content 'Unauthorized')

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } |
                Should -Throw "The Dataverse Web API returned 401 for GET $apiRoot/accounts. Unauthorized"
        }

        It 'should shorten a long body that is not a Dataverse error to 500 characters' {
            $page = '<html>' + ('x' * 1000) + '</html>'
            Set-Responses (New-Response -StatusCode 500 -Content $page)

            $thrown = { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeExactly "The Dataverse Web API returned 500 for GET $apiRoot/accounts. $($page.Substring(0, 500))..."
        }

        It 'should throw without a message when the body is empty' {
            Set-Responses (New-Response -StatusCode 403)

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } |
                Should -Throw "The Dataverse Web API returned 403 for GET $apiRoot/accounts."
        }
    }

    Context 'Retries' {
        It 'should retry a 429 after the Retry-After delay, for <Method>' -ForEach @(
            @{ Method = 'GET' }
            @{ Method = 'POST' }
        ) {
            Set-Responses @(
                (New-Response -StatusCode 429 -Headers @{ 'Retry-After' = @('7') })
                (New-Response -Content '{"ok":true}')
            )

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method $Method -Path 'accounts' -Body @{}

            $result.ok | Should -BeTrue
            Should -Invoke _sendHttpRequest -Times 2
            Should -Invoke Start-Sleep -Times 1 -ParameterFilter { $Seconds -eq 7 }
        }

        It 'should get the token again for each attempt, so that a long wait cannot leave it expired' {
            Set-Responses @(
                (New-Response -StatusCode 429 -Headers @{ 'Retry-After' = @('1') })
                (New-Response -Content '{}')
            )

            $null = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts'

            Should -Invoke _getPowerPlatformAccessToken -Times 2
        }

        It 'should retry a <StatusCode> for <Method>' -ForEach @(
            @{ StatusCode = 502; Method = 'GET' }
            @{ StatusCode = 503; Method = 'PATCH' }
            @{ StatusCode = 504; Method = 'PUT' }
            @{ StatusCode = 503; Method = 'DELETE' }
        ) {
            Set-Responses @(
                (New-Response -StatusCode $StatusCode)
                (New-Response -StatusCode 204)
            )

            $null = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method $Method -Path 'accounts(1)'

            Should -Invoke _sendHttpRequest -Times 2
            Should -Invoke Start-Sleep -Times 1 -ParameterFilter { $Seconds -eq 2 }
        }

        It 'should not retry a 503 for POST, which the server might have run' {
            Set-Responses (New-Response -StatusCode 503 -Content 'Service Unavailable')

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method POST -Path 'accounts' -Body @{} } |
                Should -Throw "The Dataverse Web API returned 503 for POST $apiRoot/accounts. Service Unavailable"
            Should -Invoke _sendHttpRequest -Times 1
            Should -Invoke Start-Sleep -Times 0
        }

        It 'should not retry <StatusCode>' -ForEach @(
            @{ StatusCode = 400 }
            @{ StatusCode = 500 }
        ) {
            Set-Responses (New-Response -StatusCode $StatusCode)

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } | Should -Throw
            Should -Invoke _sendHttpRequest -Times 1
        }

        It 'should throw after the last retry, and say how many retries it made' {
            Set-Responses @(
                (New-Response -StatusCode 429)
                (New-Response -StatusCode 429)
                (New-Response -StatusCode 429 -Content '{"error":{"code":"0x80072322","message":"Number of requests exceeded the limit"}}')
            )

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -MaxRetries 2 } |
                Should -Throw "The Dataverse Web API returned 429 for GET $apiRoot/accounts, after 2 retries. Number of requests exceeded the limit (code 0x80072322)"
            Should -Invoke _sendHttpRequest -Times 3
            Should -Invoke Start-Sleep -Times 2
        }

        It 'should not retry when MaxRetries is 0' {
            Set-Responses (New-Response -StatusCode 429)

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -MaxRetries 0 } |
                Should -Throw "The Dataverse Web API returned 429 for GET $apiRoot/accounts."
            Should -Invoke _sendHttpRequest -Times 1
        }

        It 'should say "1 retry" after one retry' {
            Set-Responses @(
                (New-Response -StatusCode 429)
                (New-Response -StatusCode 400 -Content '{"error":{"message":"Bad request"}}')
            )

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } |
                Should -Throw "The Dataverse Web API returned 400 for GET $apiRoot/accounts, after 1 retry. Bad request"
        }

        It 'should not retry a <StatusCode> for a PATCH with <Header>: <Value>, but still retry a 429' -ForEach @(
            @{ StatusCode = 502; Header = 'If-Match'; Value = 'W/"12345"' }
            @{ StatusCode = 504; Header = 'If-None-Match'; Value = '*' }
        ) {
            Set-Responses @(
                (New-Response -StatusCode 429)
                (New-Response -StatusCode $StatusCode)
            )

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method PATCH -Path 'accounts(1)' -Body @{} -Headers @{ $Header = $Value } } |
                Should -Throw "The Dataverse Web API returned $StatusCode for PATCH $apiRoot/accounts(1), after 1 retry."
            Should -Invoke _sendHttpRequest -Times 2
        }

        It 'should retry a 503 for <Method> with <Header>: <Value>, which is safe to repeat' -ForEach @(
            @{ Method = 'PATCH'; Header = 'If-Match'; Value = '*' }
            @{ Method = 'GET'; Header = 'If-None-Match'; Value = 'W/"12345"' }
        ) {
            Set-Responses @(
                (New-Response -StatusCode 503)
                (New-Response -StatusCode 204)
            )

            _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method $Method -Path 'accounts(1)' -Headers @{ $Header = $Value } | Should -BeNullOrEmpty
            Should -Invoke _sendHttpRequest -Times 2
        }

        It 'should treat a 404 for DELETE as success after a retry for <Reason>' -ForEach @(
            @{ Reason = 'a 504'; First = @{ StatusCode = 504; Content = ''; Headers = @{} } }
            @{ Reason = 'a 503'; First = @{ StatusCode = 503; Content = ''; Headers = @{} } }
        ) {
            Set-Responses @(
                $First
                (New-Response -StatusCode 404 -Content '{"error":{"code":"0x80040217","message":"account With Id = 1 Does Not Exist"}}')
            )

            _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method DELETE -Path 'accounts(1)' | Should -BeNullOrEmpty
        }

        It 'should treat a 404 for DELETE as success after a network failure' {
            $script:calls = 0
            Mock _sendHttpRequest {
                $script:calls++
                if ($script:calls -eq 1) { throw [System.Net.Http.HttpRequestException]::new('The connection was reset.') }
                @{ StatusCode = 404; Content = '{"error":{"code":"0x80040217","message":"account With Id = 1 Does Not Exist"}}'; Headers = @{} }
            }

            _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method DELETE -Path 'accounts(1)' | Should -BeNullOrEmpty
        }

        It 'should throw for a 404 for DELETE <Description>' -ForEach @(
            @{ Description = 'with no retry'; Responses = @(@{ StatusCode = 404; Content = '{"error":{"code":"0x80040217","message":"account With Id = 1 Does Not Exist"}}'; Headers = @{} }) }
            @{ Description = 'after a 429, which Dataverse did not run'; Responses = @(@{ StatusCode = 429; Content = ''; Headers = @{} }, @{ StatusCode = 404; Content = '{"error":{"code":"0x80040217","message":"account With Id = 1 Does Not Exist"}}'; Headers = @{} }) }
            @{ Description = 'for a path that does not exist, after a 503'; Responses = @(@{ StatusCode = 503; Content = ''; Headers = @{} }, @{ StatusCode = 404; Content = '{"error":{"code":"0x8006088a","message":"Resource not found for the segment."}}'; Headers = @{} }) }
            @{ Description = 'with a body that is not JSON, after a 503'; Responses = @(@{ StatusCode = 503; Content = ''; Headers = @{} }, @{ StatusCode = 404; Content = 'Not Found'; Headers = @{} }) }
        ) {
            Set-Responses $Responses

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method DELETE -Path 'accounts(1)' } | Should -Throw 'The Dataverse Web API returned 404*'
        }

        It 'should not wait longer than MaxRetryDelaySeconds' {
            Set-Responses @(
                (New-Response -StatusCode 429 -Headers @{ 'Retry-After' = @('600') })
                (New-Response -Content '{}')
            )

            $null = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -MaxRetryDelaySeconds 60

            Should -Invoke Start-Sleep -Times 1 -ParameterFilter { $Seconds -eq 60 }
        }
    }

    Context 'Network failures' {
        It 'should retry a <Exception> for GET' -ForEach @(
            @{ Exception = 'HttpRequestException'; Failure = [System.Net.Http.HttpRequestException]::new('The connection was reset.') }
            @{ Exception = 'HttpRequestException for a connection error'; Failure = [System.Net.Http.HttpRequestException]::new([System.Net.Http.HttpRequestError]::ConnectionError, 'Connection refused.') }
            @{ Exception = 'IOException'; Failure = [System.IO.IOException]::new('Unable to read data.') }
            @{ Exception = 'TaskCanceledException'; Failure = [System.Threading.Tasks.TaskCanceledException]::new('The request timed out.') }
        ) {
            $script:calls = 0
            $script:failure = $Failure
            Mock _sendHttpRequest {
                $script:calls++
                if ($script:calls -eq 1) { throw $script:failure }
                @{ StatusCode = 200; Content = '{"ok":true}'; Headers = @{} }
            }

            (_invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts').ok | Should -BeTrue
            Should -Invoke _sendHttpRequest -Times 2
            Should -Invoke Start-Sleep -Times 1 -ParameterFilter { $Seconds -eq 2 }
        }

        It 'should not retry a network failure for POST' {
            Mock _sendHttpRequest { throw [System.Net.Http.HttpRequestException]::new('The connection was reset.') }

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method POST -Path 'accounts' -Body @{} } |
                Should -Throw "The request POST $apiRoot/accounts failed. The connection was reset."
            Should -Invoke _sendHttpRequest -Times 1
        }

        It 'should throw the network failure, with the request, after the last retry' {
            Mock _sendHttpRequest { throw [System.Net.Http.HttpRequestException]::new('The connection was reset.') }

            $thrown = { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -MaxRetries 2 } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeExactly "The request GET $apiRoot/accounts failed, after 2 retries. The connection was reset."
            $thrown.Exception.InnerException | Should -BeOfType [System.Net.Http.HttpRequestException]
            $thrown.Exception.Data['DataverseRequestMightHaveRun'] | Should -BeTrue
            Should -Invoke _sendHttpRequest -Times 3
        }

        It 'should not retry a <Error>, which a retry cannot fix' -ForEach @(
            @{ Error = 'NameResolutionError' }
            @{ Error = 'SecureConnectionError' }
        ) {
            $script:failure = [System.Net.Http.HttpRequestException]::new([System.Net.Http.HttpRequestError]::$Error, 'Permanent failure.')
            Mock _sendHttpRequest { throw $script:failure }

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } | Should -Throw 'Permanent failure.'
            Should -Invoke _sendHttpRequest -Times 1
        }

        It 'should pass the time-out to each request' {
            Set-Responses (New-Response -Content '{}')

            $null = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -TimeoutSeconds 45

            Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $TimeoutSeconds -eq 45 }
        }

        It 'should not retry another kind of error' {
            Mock _sendHttpRequest { throw [System.ArgumentException]::new('Bad argument') }

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' } | Should -Throw 'Bad argument'
            Should -Invoke _sendHttpRequest -Times 1
        }
    }

    Context 'Responses' {
        It 'should throw, with the request, for a successful response that is not JSON' {
            Set-Responses (New-Response -Content 'Contoso')

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts(1)/name' } |
                Should -Throw "The Dataverse Web API returned a response to GET $apiRoot/accounts(1)/name that isn't JSON.*"
        }

        It 'should keep dates as text, and names that differ only in case apart' {
            Set-Responses (New-Response -Content '{"modifiedon":"2026-12-09T10:00:00Z","zfs_Product":{"name":"a"},"zfs_product":"b"}')

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'zfs_productmatchings(1)'

            $result.modifiedon | Should -BeOfType [string]
            $result.modifiedon | Should -BeExactly '2026-12-09T10:00:00Z'
            $result['zfs_Product'].name | Should -Be 'a'
            $result['zfs_product'] | Should -Be 'b'
        }
    }

    Context 'Paging' {
        It 'should return the first page body without -All' {
            Set-Responses (New-Response -Content "{`"value`":[{`"name`":`"a`"}],`"@odata.nextLink`":`"$apiRoot/accounts?page=2`"}")

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts'

            $result.value.name | Should -Be 'a'
            Should -Invoke _sendHttpRequest -Times 1
        }

        It 'should follow each next link with -All, and return the items from every page' {
            Set-Responses @(
                (New-Response -Content "{`"value`":[{`"name`":`"a`"},{`"name`":`"b`"}],`"@odata.nextLink`":`"$apiRoot/accounts?`$skiptoken=2`"}")
                (New-Response -Content "{`"value`":[{`"name`":`"c`"}],`"@odata.nextLink`":`"$apiRoot/accounts?`$skiptoken=3`"}")
                (New-Response -Content '{"value":[{"name":"d"}]}')
            )

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -All

            $result.name | Should -Be @('a', 'b', 'c', 'd')
            Should -Invoke _sendHttpRequest -Times 1 -ParameterFilter { $Uri -eq "$apiRoot/accounts?`$skiptoken=3" }
        }

        It 'should return an array of <Count> items with -All' -ForEach @(
            @{ Count = 0; Content = '{"value":[]}' }
            @{ Count = 1; Content = '{"value":[{"name":"a"}]}' }
            @{ Count = 0; Content = '' }
        ) {
            Set-Responses (New-Response -Content $Content)

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -All

            , $result | Should -BeOfType [object[]]
            $result | Should -HaveCount $Count
        }

        It 'should retry a page that Dataverse limited' {
            Set-Responses @(
                (New-Response -Content "{`"value`":[{`"name`":`"a`"}],`"@odata.nextLink`":`"$apiRoot/accounts?page=2`"}")
                (New-Response -StatusCode 429 -Headers @{ 'Retry-After' = @('3') })
                (New-Response -Content '{"value":[{"name":"b"}]}')
            )

            $result = _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -All

            $result.name | Should -Be @('a', 'b')
            Should -Invoke Start-Sleep -Times 1 -ParameterFilter { $Seconds -eq 3 }
        }

        It 'should throw for a response with a body but no value list, which is not a collection' {
            Set-Responses (New-Response -Content '{"name":"Contoso"}')

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts(1)' -All } |
                Should -Throw "The response to GET $apiRoot/accounts(1) has no 'value' list, so it isn't a collection. Call the function without -All for a single record or an action."
        }

        It 'should refuse a next link to another host, so that the token stays with the environment' {
            Set-Responses (New-Response -Content '{"value":[],"@odata.nextLink":"https://contoso-dev.crm.dynamics.com.example.net/api/data/v9.2/accounts?page=2"}')

            { _invokeDataverseWebApi -EnvironmentUrl $environmentUrl -Method GET -Path 'accounts' -All } |
                Should -Throw "The Dataverse Web API returned a next page link to another host: 'https://contoso-dev.crm.dynamics.com.example.net/api/data/v9.2/accounts?page=2'. The function only follows links to '$environmentUrl'."
        }
    }
}
