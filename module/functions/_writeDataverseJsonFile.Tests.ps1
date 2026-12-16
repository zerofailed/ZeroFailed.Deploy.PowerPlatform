# <copyright file="_writeDataverseJsonFile.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_writeDataverseJsonFile' {

    It 'should create the folder, and write indented UTF-8 without a byte order mark, with LF line endings' {
        $file = Join-Path $TestDrive 'a/b/records.json'

        _writeDataverseJsonFile -Path $file -Value @([ordered]@{ name = 'Café' })

        $bytes = [System.IO.File]::ReadAllBytes($file)
        $bytes[0] | Should -Be ([byte][char]'[')
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)
        $text | Should -Be "[`n  {`n    `"name`": `"Café`"`n  }`n]`n"
    }

    It 'should write an empty array' {
        $file = Join-Path $TestDrive 'empty.json'

        _writeDataverseJsonFile -Path $file -Value @()

        Get-Content -Raw -Path $file | Should -Be "[]`n"
    }
}
