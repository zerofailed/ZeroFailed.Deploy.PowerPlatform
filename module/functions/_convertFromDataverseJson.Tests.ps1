# <copyright file="_convertFromDataverseJson.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_convertJsonElement.ps1
}

Describe '_convertFromDataverseJson' {

    It 'should keep text that looks like a date as text' {
        $result = _convertFromDataverseJson '{"modifiedon":"2026-12-09T10:00:00Z","birthdate":"2026-12-09"}'

        $result.modifiedon | Should -BeOfType [string]
        $result.modifiedon | Should -BeExactly '2026-12-09T10:00:00Z'
        $result.birthdate | Should -BeExactly '2026-12-09'
    }

    It 'should return an object as a dictionary with case-sensitive names' {
        $result = _convertFromDataverseJson '{"zfs_Product":1,"zfs_product":2}'

        $result | Should -BeOfType ([System.Collections.Generic.Dictionary[string, object]])
        $result['zfs_Product'] | Should -Be 1
        $result['zfs_product'] | Should -Be 2
        $result.ContainsKey('ZFS_PRODUCT') | Should -BeFalse
    }

    It 'should let PowerShell read the entries as properties' {
        $result = _convertFromDataverseJson '{"value":[{"name":"a"}],"@odata.nextLink":"next"}'

        $result.value[0].name | Should -Be 'a'
        $result.'@odata.nextLink' | Should -Be 'next'
        $result.missing | Should -BeNullOrEmpty
    }

    It 'should return an array of <Count> items as an array' -ForEach @(
        @{ Json = '[]'; Count = 0 }
        @{ Json = '[1]'; Count = 1 }
        @{ Json = '[1,"a",null]'; Count = 3 }
    ) {
        $result = _convertFromDataverseJson $Json

        , $result | Should -BeOfType [object[]]
        $result | Should -HaveCount $Count
    }

    It 'should keep an empty array inside an object as an array' {
        $result = _convertFromDataverseJson '{"value":[]}'

        , $result.value | Should -BeOfType [object[]]
        $result.value | Should -HaveCount 0
    }

    It 'should read <Json> as <Expected> of type <Type>' -ForEach @(
        @{ Json = '42'; Expected = 42; Type = [long] }
        @{ Json = '-9007199254740993'; Expected = -9007199254740993; Type = [long] }
        @{ Json = '1e400'; Expected = [double]::PositiveInfinity; Type = [double] }
        @{ Json = 'true'; Expected = $true; Type = [bool] }
        @{ Json = 'false'; Expected = $false; Type = [bool] }
        @{ Json = '"text"'; Expected = 'text'; Type = [string] }
    ) {
        $result = _convertFromDataverseJson $Json

        $result | Should -Be $Expected
        $result | Should -BeOfType $Type
    }

    It 'should read a number with a fraction as a decimal, without losing digits' {
        $result = _convertFromDataverseJson '12.345678901234567890'

        $result | Should -BeOfType [decimal]
        $result.ToString([cultureinfo]::InvariantCulture) | Should -BeExactly '12.345678901234567890'
    }

    It 'should read null as $null' {
        _convertFromDataverseJson 'null' | Should -BeNullOrEmpty
        (_convertFromDataverseJson '{"a":null}').ContainsKey('a') | Should -BeTrue
    }

    It 'should throw for text that is not JSON' {
        { _convertFromDataverseJson '<html>' } | Should -Throw
    }
}
