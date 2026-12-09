# <copyright file="_isConfigNumber.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_isConfigNumber' {
    It 'should accept a <Type>' -ForEach @(
        @{ Type = 'byte'; Value = [byte] 1 }
        @{ Type = 'sbyte'; Value = [sbyte] 1 }
        @{ Type = 'short'; Value = [short] 1 }
        @{ Type = 'ushort'; Value = [ushort] 1 }
        @{ Type = 'int'; Value = 1 }
        @{ Type = 'uint'; Value = [uint] 1 }
        @{ Type = 'long'; Value = [long] 1 }
        @{ Type = 'ulong'; Value = [ulong] 1 }
        @{ Type = 'float'; Value = [float] 1 }
        @{ Type = 'double'; Value = 1.5 }
        @{ Type = 'decimal'; Value = [decimal] 1 }
    ) {
        _isConfigNumber $Value | Should -BeTrue
    }

    It 'should reject <Description>' -ForEach @(
        @{ Description = '$null'; Value = $null }
        @{ Description = 'digits as text'; Value = '1' }
        @{ Description = 'a Boolean'; Value = $true }
        @{ Description = 'a character'; Value = [char] 'a' }
        @{ Description = 'a date'; Value = [datetime] '2026-12-09' }
    ) {
        _isConfigNumber $Value | Should -BeFalse
    }
}
