# <copyright file="_invokeAzureBlobApi.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _sendDataverseRequest { param ($ResourceUrl, $Method, $Uri, $Body, $ContentType, $Headers, $SafeToRepeat, [switch] $ReturnErrorResponse, $ServiceName, $TimeoutSeconds) }

    $blob = 'https://contosodata.blob.core.windows.net/backups/prod/manifest.json'
    function New-ErrorResponse {
        param ([int] $Status, [string] $Code, [string] $Message)
        # Blob Storage starts its XML with a byte order mark
        @{ StatusCode = $Status; RetryText = ''; Content = "$([char] 0xFEFF)<?xml version=`"1.0`" encoding=`"utf-8`"?><Error><Code>$Code</Code><Message>$Message`nRequestId:1234`nTime:2026-12-16T12:00:00Z</Message></Error>" }
    }
}

Describe '_invokeAzureBlobApi' {

    It 'should send the request with a Storage token, the version header and retries, and return the response' {
        Mock _sendDataverseRequest { @{ StatusCode = 201; Content = '' } }

        $response = _invokeAzureBlobApi -Method PUT -Uri $blob -Body '{}' -ContentType 'application/json; charset=utf-8' -Headers @{ 'x-ms-blob-type' = 'BlockBlob' }

        $response.StatusCode | Should -Be 201
        Should -Invoke _sendDataverseRequest -Times 1 -ParameterFilter {
            $ResourceUrl -eq 'https://storage.azure.com' -and $Method -eq 'PUT' -and $Uri -eq $blob -and $Body -eq '{}' -and
            $ContentType -eq 'application/json; charset=utf-8' -and $Headers['x-ms-version'] -eq '2023-11-03' -and $Headers['x-ms-blob-type'] -eq 'BlockBlob' -and
            $SafeToRepeat -and $ReturnErrorResponse -and $ServiceName -eq 'Azure Blob Storage' -and $TimeoutSeconds -eq 3600
        }
    }

    It 'should remove a byte order mark from the content' {
        Mock _sendDataverseRequest { @{ StatusCode = 200; Content = "$([char] 0xFEFF)<EnumerationResults />" } }

        (_invokeAzureBlobApi -Method GET -Uri $blob).Content | Should -Be '<EnumerationResults />'
    }

    It 'should send no body for a GET' {
        Mock _sendDataverseRequest { @{ StatusCode = 200; Content = '{}' } }

        $null = _invokeAzureBlobApi -Method GET -Uri $blob

        Should -Invoke _sendDataverseRequest -Times 1 -ParameterFilter { !$PSBoundParameters.ContainsKey('Body') }
    }

    It 'should return $null for a 404 with AllowNotFound' {
        Mock _sendDataverseRequest { New-ErrorResponse 404 'BlobNotFound' 'The specified blob does not exist.' }

        _invokeAzureBlobApi -Method GET -Uri $blob -AllowNotFound | Should -BeNullOrEmpty
    }

    It 'should throw with the code and the first line of the message, even with AllowNotFound, for a missing container' {
        Mock _sendDataverseRequest { New-ErrorResponse 404 'ContainerNotFound' 'The specified container does not exist.' }

        { _invokeAzureBlobApi -Method GET -Uri $blob -AllowNotFound } |
            Should -Throw "Azure Blob Storage returned 404 for GET $blob. The specified container does not exist. (code ContainerNotFound)"
    }

    It 'should say which role the identity needs for a 403' {
        Mock _sendDataverseRequest { New-ErrorResponse 403 'AuthorizationPermissionMismatch' 'This request is not authorized to perform this operation using this permission.' }

        { _invokeAzureBlobApi -Method PUT -Uri $blob -Body '{}' } |
            Should -Throw "Azure Blob Storage returned 403 for PUT $blob. This request is not authorized to perform this operation using this permission. (code AuthorizationPermissionMismatch) The deployment's identity needs a data role on the storage account or the container: 'Storage Blob Data Contributor' to write, or 'Storage Blob Data Reader' to read. Roles such as Owner and Contributor aren't enough, because they only manage the account."
    }

    It 'should suggest the network rules for another 403' {
        Mock _sendDataverseRequest { New-ErrorResponse 403 'AuthorizationFailure' 'This request is not authorized to perform this operation.' }

        { _invokeAzureBlobApi -Method GET -Uri $blob } |
            Should -Throw "Azure Blob Storage returned 403 for GET $blob. This request is not authorized to perform this operation. (code AuthorizationFailure) Check that the storage account's network rules allow the network that the deployment runs on, and that the identity has a data role, such as 'Storage Blob Data Contributor'."
    }

    It 'should keep the start of a body that is not XML' {
        Mock _sendDataverseRequest { @{ StatusCode = 502; RetryText = ', after 5 retries'; Content = 'Bad gateway' + ('x' * 600) } }

        $failure = $null
        try { _invokeAzureBlobApi -Method GET -Uri $blob } catch { $failure = $_.Exception.Message }

        $failure | Should -BeLike "Azure Blob Storage returned 502 for GET $blob, after 5 retries. Bad gatewayxxx*"
        $failure.Length | Should -BeLessThan 650
    }
}
