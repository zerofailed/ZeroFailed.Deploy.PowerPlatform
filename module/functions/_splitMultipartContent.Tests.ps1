# <copyright file="_splitMultipartContent.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_splitMultipartContent' {

    It 'should return each part with its headers and content, ignoring the text around the boundaries' {
        $content = "preamble`r`n--b1`r`nContent-Type: application/http`r`nContent-ID: 1`r`n`r`nHTTP/1.1 204 No Content`r`n`r`n--b1`r`nContent-Type: text/plain`r`n`r`nline 1`r`nline 2`r`n--b1--`r`nepilogue`r`n--b1`r`nignored`r`n"

        $parts = _splitMultipartContent -ContentType 'multipart/mixed; boundary=b1' -Content $content

        $parts | Should -HaveCount 2
        $parts[0].Headers['content-id'] | Should -Be '1'
        $parts[0].Headers['Content-Type'] | Should -Be 'application/http'
        $parts[0].Content | Should -Be "HTTP/1.1 204 No Content`r`n"
        $parts[1].Content | Should -Be "line 1`r`nline 2"
    }

    It 'should read the boundary from a content type written as <ContentType>' -ForEach @(
        @{ ContentType = 'multipart/mixed; boundary="b 2"' ; Boundary = 'b 2' }
        @{ ContentType = 'multipart/mixed;BOUNDARY=b2;charset=utf-8'; Boundary = 'b2' }
    ) {
        $parts = _splitMultipartContent -ContentType $ContentType -Content "--$Boundary`r`nX-A: 1`r`n`r`ntext`r`n--$Boundary--"

        $parts | Should -HaveCount 1
        $parts[0].Headers['X-A'] | Should -Be '1'
    }

    It 'should accept LF line endings, and a body with no closing boundary' {
        $parts = _splitMultipartContent -ContentType 'multipart/mixed; boundary=b3' -Content "--b3`nX-A: 1`n`ntext"

        $parts | Should -HaveCount 1
        $parts[0].Content | Should -Be 'text'
    }

    It 'should not treat a line that only starts with the boundary as a boundary' {
        $parts = _splitMultipartContent -ContentType 'multipart/mixed; boundary=b4' -Content "--b4`r`n`r`n--b4x`r`n--b4--"

        $parts | Should -HaveCount 1
        $parts[0].Content | Should -Be '--b4x'
    }

    It 'should return an empty array for a body with no parts' {
        $parts = _splitMultipartContent -ContentType 'multipart/mixed; boundary=b5' -Content ''

        , $parts | Should -BeOfType [object[]]
        $parts | Should -HaveCount 0
    }

    It 'should throw for a content type with no boundary' {
        { _splitMultipartContent -ContentType 'application/json' -Content '{}' } | Should -Throw "The content type 'application/json' has no multipart boundary."
    }
}
