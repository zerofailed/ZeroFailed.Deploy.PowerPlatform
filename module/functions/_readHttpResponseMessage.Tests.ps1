# <copyright file="_readHttpResponseMessage.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_readHttpResponseMessage' {

    It 'should read the status code, the headers and the body' {
        $message = _readHttpResponseMessage -Message "HTTP/1.1 400 Bad Request`r`nContent-Type: application/json`r`nOData-Version: 4.0`r`n`r`n{`"error`":{}}`r`n"

        $message.StatusCode | Should -Be 400
        $message.Headers['content-type'] | Should -Be 'application/json'
        $message.Headers['OData-Version'] | Should -Be '4.0'
        $message.Content | Should -Be '{"error":{}}'
    }

    It 'should return an empty body for <Description>' -ForEach @(
        @{ Description = 'a response with headers and no body'; Message = "HTTP/1.1 204 No Content`r`nOData-EntityId: https://contoso.example/api/data/v9.2/accounts(1)`r`n`r`n" }
        @{ Description = 'a status line only'; Message = 'HTTP/1.1 204 No Content' }
    ) {
        $message = _readHttpResponseMessage -Message $Message

        $message.StatusCode | Should -Be 204
        $message.Content | Should -BeExactly ''
    }

    It 'should keep a colon in a header value' {
        (_readHttpResponseMessage -Message "HTTP/1.1 204 No Content`nLocation: https://contoso.example/x`n").Headers['Location'] | Should -Be 'https://contoso.example/x'
    }

    It 'should throw for a message that does not start with an HTTP status line' {
        { _readHttpResponseMessage -Message "<html>`r`n</html>" } | Should -Throw "The batch response has a part that isn't an HTTP response. It starts with '<html>'."
    }
}
