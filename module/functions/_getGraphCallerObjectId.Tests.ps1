# <copyright file="_getGraphCallerObjectId.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _getPowerPlatformAccessToken { param ($ResourceUrl) }

    # A token with the claims, in base64url without padding, as Entra ID writes it
    function New-Token {
        param ([hashtable] $Claims)
        $encode = { param ($text) [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($text)).TrimEnd('=').Replace('+', '-').Replace('/', '_') }
        "$(& $encode '{"alg":"RS256"}').$(& $encode ($Claims | ConvertTo-Json -Compress)).signature"
    }

    $objectId = '11111111-2222-3333-4444-555555555555'
}

Describe '_getGraphCallerObjectId' {

    It 'should return the oid claim of the token for Microsoft Graph, <description>' -ForEach @(
        @{ Description = 'with no padding'; Claims = @{ oid = '11111111-2222-3333-4444-555555555555' } }
        @{ Description = 'with padding and base64url characters'; Claims = @{ oid = '11111111-2222-3333-4444-555555555555'; name = '??>>a' } }
        @{ Description = 'with other padding'; Claims = @{ oid = '11111111-2222-3333-4444-555555555555'; x = 'ab' } }
    ) {
        $script:token = New-Token $claims
        Mock _getPowerPlatformAccessToken { $script:token }

        _getGraphCallerObjectId | Should -Be $objectId
        Should -Invoke _getPowerPlatformAccessToken -Times 1 -ParameterFilter { $ResourceUrl -eq 'https://graph.microsoft.com' }
    }

    It 'should return $null when <description>' -ForEach @(
        @{ Description = 'the token has no oid claim'; Token = $null; Claims = @{ sub = 'x' } }
        @{ Description = 'the oid claim is not a GUID'; Token = $null; Claims = @{ oid = 'x' } }
        @{ Description = 'the token is not a JSON web token'; Token = 'opaque'; Claims = $null }
        @{ Description = 'the payload is not JSON'; Token = 'a.bm90IGpzb24.c'; Claims = $null }
    ) {
        $script:token = $token ? $token : (New-Token $claims)
        Mock _getPowerPlatformAccessToken { $script:token }

        _getGraphCallerObjectId | Should -BeNullOrEmpty
    }
}
