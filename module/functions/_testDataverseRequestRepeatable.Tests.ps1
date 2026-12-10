# <copyright file="_testDataverseRequestRepeatable.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_testDataverseRequestRepeatable' {

    It 'should return <Expected> for <Method> with <Description>' -ForEach @(
        @{ Method = 'GET'; Description = 'no headers'; Headers = @{}; Expected = $true }
        @{ Method = 'PATCH'; Description = 'no headers'; Headers = @{}; Expected = $true }
        @{ Method = 'PUT'; Description = 'no headers'; Headers = @{}; Expected = $true }
        @{ Method = 'DELETE'; Description = 'no headers'; Headers = @{}; Expected = $true }
        @{ Method = 'POST'; Description = 'no headers'; Headers = @{}; Expected = $false }
        @{ Method = 'PATCH'; Description = 'If-Match: *'; Headers = @{ 'If-Match' = ' * ' }; Expected = $true }
        @{ Method = 'PATCH'; Description = 'an ETag in If-Match'; Headers = @{ 'if-match' = 'W/"12345"' }; Expected = $false }
        @{ Method = 'DELETE'; Description = 'an ETag in If-Match'; Headers = @{ 'If-Match' = 'W/"12345"' }; Expected = $false }
        @{ Method = 'PATCH'; Description = 'If-None-Match'; Headers = @{ 'If-None-Match' = '*' }; Expected = $false }
        @{ Method = 'GET'; Description = 'If-None-Match'; Headers = @{ 'If-None-Match' = 'W/"12345"' }; Expected = $true }
        @{ Method = 'PATCH'; Description = 'other headers'; Headers = @{ 'Prefer' = 'return=representation' }; Expected = $true }
    ) {
        _testDataverseRequestRepeatable -Method $Method -Headers $Headers | Should -Be $Expected
    }

    It 'should treat missing headers as none' {
        _testDataverseRequestRepeatable -Method PATCH | Should -BeTrue
    }
}
