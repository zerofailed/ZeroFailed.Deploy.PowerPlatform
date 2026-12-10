# <copyright file="_invokeDataverseBatch.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_getDataverseEnvironmentRoot.ps1
    . $PSScriptRoot/_testDataverseRequestRepeatable.ps1
    . $PSScriptRoot/_newDataverseBatchContent.ps1
    . $PSScriptRoot/_splitMultipartContent.ps1
    . $PSScriptRoot/_readHttpResponseMessage.ps1
    . $PSScriptRoot/_readDataverseError.ps1
    . $PSScriptRoot/_getHttpRetryDelay.ps1
    . $PSScriptRoot/_convertFromDataverseJson.ps1
    . $PSScriptRoot/_convertJsonElement.ps1

    # Make other functions available for mocking
    function _sendDataverseRequest { param ($ResourceUrl, $Method, $Uri, $Body, $ContentType, $Headers, $SafeToRepeat, [switch] $ReturnErrorResponse, $MaxRetries, $MaxRetryDelaySeconds, $TimeoutSeconds) }

    $environmentUrl = 'https://contoso-dev.crm.dynamics.com'
    $apiRoot = "$environmentUrl/api/data/v9.2"

    # Writes one response in a batch, as text
    function New-Part {
        param ([int] $StatusCode = 204, [string] $ContentId, [string] $Content = '', [string[]] $Headers = @())
        $lines = @('Content-Type: application/http', 'Content-Transfer-Encoding: binary')
        if ($ContentId) { $lines += "Content-ID: $ContentId" }
        $lines += ''
        $lines += "HTTP/1.1 $StatusCode Status"
        $lines += $Headers
        $lines += ''
        $lines += $Content
        $lines -join "`r`n"
    }

    # Returns a batch response that holds the parts in one change set
    function New-ChangeSetResponse {
        param ([string[]] $Parts, [int] $StatusCode = 200)
        $body = "--batchresponse_1`r`nContent-Type: multipart/mixed; boundary=changesetresponse_1`r`n`r`n"
        foreach ($part in $Parts) { $body += "--changesetresponse_1`r`n$part`r`n" }
        $body += "--changesetresponse_1--`r`n--batchresponse_1--`r`n"
        @{ StatusCode = $StatusCode; Headers = @{ 'Content-Type' = @('multipart/mixed; boundary=batchresponse_1') }; Content = $body; RetryText = '' }
    }

    # Returns a batch response that holds a single response, as Dataverse returns for a failed change set
    function New-FailedBatchResponse {
        param ([string] $Part, [string] $RetryText = '')
        @{ StatusCode = 400; Headers = @{ 'content-type' = 'multipart/mixed; boundary="batchresponse_2"' }; Content = "--batchresponse_2`r`n$Part`r`n--batchresponse_2--`r`n"; RetryText = $RetryText }
    }

    function New-Upserts {
        param ([int] $Count)
        , @(1..$Count | ForEach-Object { @{ Method = 'PATCH'; Path = "accounts($_)"; Body = @{ name = "Account $_" } } })
    }

    # Returns a successful response for each request in the batch that _sendDataverseRequest was given
    function Reply-ToEachRequest {
        param ([string] $Body)
        $count = ([regex]::Matches($Body, 'Content-ID: \d+')).Count
        New-ChangeSetResponse -Parts @(1..$count | ForEach-Object { New-Part -ContentId $_ })
    }
}

Describe '_invokeDataverseBatch' {

    Context 'Requests' {
        BeforeEach {
            $script:sent = [System.Collections.Generic.List[hashtable]]::new()
            Mock _sendDataverseRequest {
                $script:sent.Add(@{ Body = $Body; ContentType = $ContentType; Uri = $Uri; Method = $Method; SafeToRepeat = $SafeToRepeat; ReturnErrorResponse = [bool] $ReturnErrorResponse; ResourceUrl = $ResourceUrl })
                Reply-ToEachRequest -Body $Body
            }
        }

        It 'should send the changes as one change set in a POST to $batch, and return their responses' {
            $results = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 3)

            $results | Should -HaveCount 3
            $results[0].StatusCode | Should -Be 204
            $script:sent | Should -HaveCount 1
            $script:sent[0].Method | Should -Be 'POST'
            $script:sent[0].Uri | Should -BeExactly "$apiRoot/`$batch"
            $script:sent[0].ResourceUrl | Should -BeExactly $environmentUrl
            $script:sent[0].ContentType | Should -Match '^multipart/mixed; boundary=batch_'
            $script:sent[0].ReturnErrorResponse | Should -BeTrue
            ([regex]::Matches($script:sent[0].Body, 'Content-ID: \d+')).Count | Should -Be 3
        }

        It 'should split <Count> changes into <Batches> batches of at most <Size>' -ForEach @(
            @{ Count = 5; Size = 2; Batches = 3 }
            @{ Count = 4; Size = 2; Batches = 2 }
            @{ Count = 1; Size = 100; Batches = 1 }
        ) {
            $results = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts $Count) -BatchSize $Size

            $results | Should -HaveCount $Count
            $script:sent | Should -HaveCount $Batches
        }

        It 'should return an empty array, and send nothing, for no changes' {
            $results = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests @()

            , $results | Should -BeOfType [hashtable[]]
            $results | Should -HaveCount 0
            Should -Invoke _sendDataverseRequest -Times 0
        }

        It 'should allow a retry after a gateway error only when every change is a PUT or PATCH that is safe to repeat: <Description>' -ForEach @(
            @{ Description = 'PATCH and PUT'; Requests = @(@{ Method = 'PATCH'; Path = 'a(1)' }, @{ Method = 'PUT'; Path = 'a(1)/name'; Body = @{ value = 'x' } }); Expected = $true }
            @{ Description = 'PATCH with If-Match: *'; Requests = @(@{ Method = 'PATCH'; Path = 'a(1)'; Headers = @{ 'If-Match' = '*' } }); Expected = $true }
            @{ Description = 'a POST'; Requests = @(@{ Method = 'PATCH'; Path = 'a(1)' }, @{ Method = 'POST'; Path = 'a' }); Expected = $false }
            @{ Description = 'a DELETE'; Requests = @(@{ Method = 'DELETE'; Path = 'a(1)' }); Expected = $false }
            @{ Description = 'PATCH with an ETag'; Requests = @(@{ Method = 'PATCH'; Path = 'a(1)'; Headers = @{ 'If-Match' = 'W/"1"' } }); Expected = $false }
        ) {
            $null = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests $Requests

            $script:sent[0].SafeToRepeat | Should -Be $Expected
        }

        It 'should decide whether to allow a retry for each batch on its own' {
            $requests = @(@{ Method = 'POST'; Path = 'a' }, @{ Method = 'PATCH'; Path = 'a(1)' })

            $null = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests $requests -BatchSize 1

            $script:sent[0].SafeToRepeat | Should -BeFalse
            $script:sent[1].SafeToRepeat | Should -BeTrue
        }

        It 'should pass the retry and time-out settings to each batch' {
            $null = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 1) -MaxRetries 2 -MaxRetryDelaySeconds 30 -TimeoutSeconds 60

            Should -Invoke _sendDataverseRequest -Times 1 -ParameterFilter { $MaxRetries -eq 2 -and $MaxRetryDelaySeconds -eq 30 -and $TimeoutSeconds -eq 60 }
        }

        It 'should throw for a change with the method <Method>, before it sends anything' -ForEach @(
            @{ Method = 'GET' }
            @{ Method = $null }
        ) {
            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests @((New-Upserts 1)[0], @{ Method = $Method; Path = 'accounts' }) } |
                Should -Throw "Request 2 has the method '$Method'. A batch can only hold POST, PATCH, PUT and DELETE requests."
            Should -Invoke _sendDataverseRequest -Times 0
        }

        It 'should throw for a change with no path, before it sends anything' {
            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests @(@{ Method = 'PATCH'; Path = ' ' }) } | Should -Throw 'Request 1 has no path.'
            Should -Invoke _sendDataverseRequest -Times 0
        }

        It 'should throw for an environment URL that is not https' {
            { _invokeDataverseBatch -EnvironmentUrl 'http://contoso-dev.crm.dynamics.com' -Requests (New-Upserts 1) } | Should -Throw "*isn't an absolute https URL*"
        }
    }

    Context 'Responses' {
        It 'should match the responses to the changes by Content-ID, and read their headers and bodies' {
            Mock _sendDataverseRequest {
                New-ChangeSetResponse -Parts @(
                    (New-Part -ContentId 2 -Headers 'OData-EntityId: https://contoso-dev.crm.dynamics.com/api/data/v9.2/accounts(2)')
                    (New-Part -StatusCode 201 -ContentId 1 -Headers 'Content-Type: application/json' -Content '{"name":"Contoso","modifiedon":"2026-12-10T09:00:00Z"}')
                )
            }

            $results = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests @(@{ Method = 'POST'; Path = 'accounts'; Body = @{ name = 'Contoso' } }, @{ Method = 'PATCH'; Path = 'accounts(2)' })

            $results[0].StatusCode | Should -Be 201
            $results[0].Body.name | Should -Be 'Contoso'
            $results[0].Body.modifiedon | Should -BeOfType [string]
            $results[1].StatusCode | Should -Be 204
            $results[1].Body | Should -BeNullOrEmpty
            $results[1].Headers['odata-entityid'] | Should -BeExactly 'https://contoso-dev.crm.dynamics.com/api/data/v9.2/accounts(2)'
        }

        It 'should keep the order of the responses when they have no Content-ID' {
            Mock _sendDataverseRequest { New-ChangeSetResponse -Parts @((New-Part -StatusCode 201), (New-Part -StatusCode 204)) }

            $results = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 2)

            $results[0].StatusCode | Should -Be 201
            $results[1].StatusCode | Should -Be 204
        }

        It 'should throw when the number of responses does not match the number of changes' {
            Mock _sendDataverseRequest { New-ChangeSetResponse -Parts @(New-Part -ContentId 1) }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 2) } |
                Should -Throw 'The Dataverse Web API returned 1 responses for batch 1 of 1, which has 2 requests. Dataverse saved requests 1 to 2, including this batch.'
        }

        It 'should throw when two responses are for the same change' {
            Mock _sendDataverseRequest { New-ChangeSetResponse -Parts @((New-Part), (New-Part -ContentId 1)) }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 4) -BatchSize 2 } |
                Should -Throw 'The Dataverse Web API returned two responses for request 1 in batch 1 of 2. Dataverse saved requests 1 to 2, including this batch.'
        }

        It 'should throw, with the change, for a successful response that is not JSON' {
            Mock _sendDataverseRequest { New-ChangeSetResponse -Parts @((New-Part -ContentId 1), (New-Part -StatusCode 200 -ContentId 2 -Content 'Contoso')) }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 2) } |
                Should -Throw "The Dataverse Web API returned a response to request 2 in batch 1 of 1 that isn't JSON.* Dataverse saved requests 1 to 2, including this batch."
        }
    }

    Context 'Errors' {
        It 'should name the batch, and say what might be saved, when the request for a batch fails after it might have reached Dataverse' {
            $script:calls = 0
            Mock _sendDataverseRequest {
                $script:calls++
                if ($script:calls -eq 1) { return Reply-ToEachRequest -Body $Body }
                $failure = [System.Exception]::new("The request POST $Uri failed. The request timed out.")
                $failure.Data['DataverseRequestMightHaveRun'] = $true
                throw $failure
            }

            $thrown = { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 3) -BatchSize 2 } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeExactly "The request for batch 2 of 2 (requests 3 to 3) failed. The request POST $apiRoot/`$batch failed. The request timed out. Dataverse might have saved the changes in this batch. The earlier batches saved requests 1 to 2."
            $thrown.Exception.InnerException.Message | Should -BeLike '*The request timed out.'
        }

        It 'should say that the batch saved nothing when the request for it fails before it is sent' {
            Mock _sendDataverseRequest { throw "Couldn't get an access token." }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 1) } |
                Should -Throw "The request for batch 1 of 1 (requests 1 to 1) failed. Couldn't get an access token. Dataverse saved none of the changes in this batch. No earlier batch saved any changes."
        }

        It 'should send the batch again after a 429 for a change in it, and return the responses' {
            $script:calls = 0
            Mock _sendDataverseRequest {
                $script:calls++
                if ($script:calls -eq 1) { return New-FailedBatchResponse -Part (New-Part -StatusCode 429 -ContentId 1 -Headers 'Retry-After: 7') }
                Reply-ToEachRequest -Body $Body
            }
            Mock Start-Sleep {}

            $results = _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 2)

            $results | Should -HaveCount 2
            Should -Invoke _sendDataverseRequest -Times 2
            Should -Invoke Start-Sleep -Times 1 -ParameterFilter { $Seconds -eq 7 }
        }

        It 'should throw for a 429 for a change after the last retry' {
            Mock _sendDataverseRequest { New-FailedBatchResponse -Part (New-Part -StatusCode 429 -ContentId 1 -Content '{"error":{"message":"Too many requests."}}') }
            Mock Start-Sleep {}

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 1) -MaxRetries 2 } |
                Should -Throw "The Dataverse Web API returned 429 for request 1 (PATCH accounts(1)) in batch 1 of 1, after 2 retries. Too many requests. Dataverse saved none of the changes in this batch. No earlier batch saved any changes."
            Should -Invoke _sendDataverseRequest -Times 3
        }

        It 'should say whether the batch was saved when the function cannot read the response: <Description>' -ForEach @(
            @{ Description = 'a 200'; StatusCode = 200; Outcome = 'Dataverse saved requests 1 to 1, including this batch.' }
            @{ Description = 'a 400'; StatusCode = 400; Outcome = 'Dataverse might have saved the changes in this batch. No earlier batch saved any changes.' }
        ) {
            $script:statusCode = $StatusCode
            Mock _sendDataverseRequest {
                @{ StatusCode = $script:statusCode; Headers = @{ 'Content-Type' = 'multipart/mixed; boundary=b' }; Content = "--b`r`nContent-Type: application/http`r`n`r`n<html>`r`n--b--"; RetryText = '' }
            }

            $thrown = { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 1) } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeExactly "The function can't read the response to batch 1 of 1 (requests 1 to 1). The batch response has a part that isn't an HTTP response. It starts with '<html>'. $Outcome"
        }

        It 'should keep the spaces in the message from Dataverse' {
            Mock _sendDataverseRequest { New-FailedBatchResponse -Part (New-Part -StatusCode 400 -ContentId 1 -Content '{"error":{"message":"Value  with   spaces."}}') }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 1) } |
                Should -Throw '*. Value  with   spaces. Dataverse saved none*'
        }

        It 'should name the change that failed, from its Content-ID, and say that the batch saved nothing' {
            Mock _sendDataverseRequest {
                New-FailedBatchResponse -Part (New-Part -StatusCode 400 -ContentId 2 -Content '{"error":{"code":"0x80044331","message":"A validation error occurred."}}')
            }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 2) } |
                Should -Throw "The Dataverse Web API returned 400 for request 2 (PATCH accounts(2)) in batch 1 of 1. A validation error occurred. (code 0x80044331) Dataverse saved none of the changes in this batch. No earlier batch saved any changes."
        }

        It 'should say which changes the earlier batches saved, and stop at the batch that failed' {
            $script:calls = 0
            Mock _sendDataverseRequest {
                $script:calls++
                if ($script:calls -eq 1) { return Reply-ToEachRequest -Body $Body }
                New-FailedBatchResponse -Part (New-Part -StatusCode 412 -ContentId 1 -Content '{"error":{"message":"The version does not match."}}') -RetryText ', after 1 retry'
            }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 5) -BatchSize 2 } |
                Should -Throw "The Dataverse Web API returned 412 for request 3 (PATCH accounts(3)) in batch 2 of 3, after 1 retry. The version does not match. Dataverse saved none of the changes in this batch. The earlier batches saved requests 1 to 2."
            Should -Invoke _sendDataverseRequest -Times 2
        }

        It 'should name the batch when Dataverse does not identify the change: <Description>' -ForEach @(
            @{ Description = 'no Content-ID'; ContentId = $null }
            @{ Description = 'a Content-ID that is not in the batch'; ContentId = '9' }
        ) {
            $script:contentId = $ContentId
            Mock _sendDataverseRequest { New-FailedBatchResponse -Part (New-Part -StatusCode 400 -ContentId $script:contentId -Content '{"error":{"message":"Bad request."}}') }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 2) } |
                Should -Throw "The Dataverse Web API returned 400 for a request in batch 1 of 1 (requests 1 to 2). Bad request. Dataverse saved none of the changes in this batch. No earlier batch saved any changes."
        }

        It 'should throw for a failed response inside a change set' {
            Mock _sendDataverseRequest { New-ChangeSetResponse -Parts @((New-Part -ContentId 1), (New-Part -StatusCode 404 -ContentId 2 -Content '{"error":{"message":"Does Not Exist"}}')) }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 2) } |
                Should -Throw "The Dataverse Web API returned 404 for request 2 (PATCH accounts(2)) in batch 1 of 1. Does Not Exist*"
        }

        It 'should throw for a batch response that is not 2xx even when each part is' {
            Mock _sendDataverseRequest { New-ChangeSetResponse -Parts @(New-Part -ContentId 1) -StatusCode 500 }

            { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 1) } |
                Should -Throw "The Dataverse Web API returned 500 for batch 1 of 1 (requests 1 to 1), but none of the responses in it failed. Dataverse might have saved the changes in this batch. No earlier batch saved any changes."
        }

        It 'should throw with the Dataverse error for a response that is not multipart: <Description>' -ForEach @(
            @{ Description = 'a JSON error'; StatusCode = 403; Headers = @{ 'Content-Type' = @('application/json') }; Content = '{"error":{"code":"0x80040220","message":"Principal user is missing privileges."}}'; Message = ' Principal user is missing privileges. (code 0x80040220)'; Outcome = 'Dataverse saved none of the changes in this batch.' }
            @{ Description = 'no content type'; StatusCode = 403; Headers = $null; Content = ''; Message = ''; Outcome = 'Dataverse saved none of the changes in this batch.' }
            @{ Description = 'a 200'; StatusCode = 200; Headers = @{ 'Content-Type' = 'text/html' }; Content = '<html></html>'; Message = ' <html></html>'; Outcome = 'Dataverse might have saved the changes in this batch.' }
        ) {
            $script:response = @{ StatusCode = $StatusCode; Headers = $Headers; Content = $Content; RetryText = '' }
            Mock _sendDataverseRequest { $script:response }

            $thrown = { _invokeDataverseBatch -EnvironmentUrl $environmentUrl -Requests (New-Upserts 1) } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeExactly "The Dataverse Web API returned $StatusCode for batch 1 of 1 (POST $apiRoot/`$batch).$Message $Outcome No earlier batch saved any changes."
        }
    }
}
