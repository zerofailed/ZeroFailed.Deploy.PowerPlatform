# <copyright file="_newDataverseBatchContent.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    $root = 'https://contoso-dev.crm.dynamics.com'
}

Describe '_newDataverseBatchContent' {

    It 'should write one change set with a part for each change, in order, with CRLF line endings' {
        $content = _newDataverseBatchContent -EnvironmentRoot $root -Requests @(
            @{ Method = 'PATCH'; Path = 'accounts(1)'; Body = @{ name = 'Café' }; Headers = @{ 'If-Match' = '*' } }
            @{ Method = 'DELETE'; Path = '/accounts(2)' }
        )

        $content.ContentType | Should -Match '^multipart/mixed; boundary=batch_[0-9a-f-]{36}$'
        $batch = $content.ContentType.Split('=')[1]
        $changeSet = [regex]::Match($content.Body, 'boundary=(changeset_[0-9a-f-]{36})').Groups[1].Value
        $content.Body | Should -Not -Match '[^\r]\n'
        $content.Body.Split("`r`n") | Should -Be @(
            "--$batch"
            "Content-Type: multipart/mixed; boundary=$changeSet"
            ''
            "--$changeSet"
            'Content-Type: application/http'
            'Content-Transfer-Encoding: binary'
            'Content-ID: 1'
            ''
            "PATCH $root/api/data/v9.2/accounts(1) HTTP/1.1"
            'If-Match: *'
            'Content-Type: application/json; type=entry'
            ''
            '{"name":"Café"}'
            "--$changeSet"
            'Content-Type: application/http'
            'Content-Transfer-Encoding: binary'
            'Content-ID: 2'
            ''
            "DELETE $root/api/data/v9.2/accounts(2) HTTP/1.1"
            ''
            "--$changeSet--"
            ''
            "--$batch--"
            ''
        )
    }

    It 'should use new boundaries each time' {
        $first = _newDataverseBatchContent -EnvironmentRoot $root -Requests @(@{ Method = 'DELETE'; Path = 'accounts(1)' })
        $second = _newDataverseBatchContent -EnvironmentRoot $root -Requests @(@{ Method = 'DELETE'; Path = 'accounts(1)' })

        $first.ContentType | Should -Not -Be $second.ContentType
    }

    It 'should send a text body as it is' {
        $content = _newDataverseBatchContent -EnvironmentRoot $root -Requests @(@{ Method = 'POST'; Path = 'accounts'; Body = '{"name":"Contoso"}' })

        $content.Body | Should -Match "type=entry\r\n\r\n\{`"name`":`"Contoso`"\}\r\n--changeset_"
    }

    It 'should encode a space in the path, so that it does not end the URL' {
        $content = _newDataverseBatchContent -EnvironmentRoot $root -Requests @(@{ Method = 'PATCH'; Path = "accounts(name='A B')" })

        $content.Body | Should -Match ([regex]::Escape("PATCH $root/api/data/v9.2/accounts(name='A%20B') HTTP/1.1"))
    }

    It 'should write the method in capitals' {
        (_newDataverseBatchContent -EnvironmentRoot $root -Requests @(@{ Method = 'patch'; Path = 'accounts(1)' })).Body | Should -Match "\r\nPATCH https://"
    }

    It 'should use the content type of the change, rather than adding its own' {
        $content = _newDataverseBatchContent -EnvironmentRoot $root -Requests @(@{ Method = 'PATCH'; Path = 'accounts(1)'; Body = '{}'; Headers = @{ 'content-type' = 'application/json' } })

        ([regex]::Matches($content.Body, '(?i)^content-type: application/json', 'Multiline')).Count | Should -Be 1
    }

    It 'should throw for a <Part> with a line break' -ForEach @(
        @{ Part = 'path'; Request = @{ Method = 'PATCH'; Path = "accounts(1)`r`nIf-Match: *" } }
        @{ Part = 'method'; Request = @{ Method = "PATCH`n"; Path = 'accounts(1)' } }
    ) {
        { _newDataverseBatchContent -EnvironmentRoot $root -Requests @($Request) } |
            Should -Throw "The method or path of request 1 has a line break, which a batch request can't hold."
    }

    It 'should throw for a header with a line break in its <Part>' -ForEach @(
        @{ Part = 'value'; Headers = @{ 'Prefer' = "return=representation`r`nX-Other: 1" } }
        @{ Part = 'name'; Headers = @{ "Pre`nfer" = 'x' } }
    ) {
        { _newDataverseBatchContent -EnvironmentRoot $root -Requests @(@{ Method = 'PATCH'; Path = 'accounts(1)'; Headers = $Headers }) } |
            Should -Throw "The header '*' of request 1 has a line break, which a batch request can't hold."
    }
}
