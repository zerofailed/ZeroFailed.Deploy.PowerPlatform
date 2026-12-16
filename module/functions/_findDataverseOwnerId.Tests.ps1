# <copyright file="_findDataverseOwnerId.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    $place = "the environment 'contoso-test'"
    $userId = '00000000-0000-0000-0000-00000000000A'
    $appId = '11111111-1111-1111-1111-111111111111'
    $splat = @{ EnvironmentUrl = $url; Setting = 'dataRestore.defaultOwner'; Place = $place }
}

Describe '_findDataverseOwnerId' {

    It 'should find a user by the sign-in name, and return the ID in lowercase' {
        Mock _invokeDataverseWebApi { , @(@{ systemuserid = $userId; isdisabled = $false }) }

        $result = _findDataverseOwnerId @splat -User ' restore@contoso.com '

        $result | Should -BeExactly $userId.ToLowerInvariant()
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
            $Path -eq "systemusers?`$select=systemuserid,isdisabled&`$filter=domainname eq @p1&@p1=%27restore%40contoso.com%27"
        }
    }

    It 'should encode the characters of a sign-in name that a URL or OData would change' {
        Mock _invokeDataverseWebApi { , @(@{ systemuserid = $userId; isdisabled = $false }) }

        $null = _findDataverseOwnerId @splat -User "o'neil+restore&x@contoso.com"

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like "*@p1=%27o%27%27neil%2Brestore%26x%40contoso.com%27" }
    }

    It 'should find an application user by the client ID of its application' {
        Mock _invokeDataverseWebApi { , @(@{ systemuserid = $userId; isdisabled = $false }) }

        $result = _findDataverseOwnerId @splat -User $appId

        $result | Should -BeExactly $userId.ToLowerInvariant()
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "systemusers?`$select=systemuserid,isdisabled&`$filter=applicationid eq $appId" }
    }

    It 'should find a team that can own records by its name' {
        Mock _invokeDataverseWebApi { , @(@{ teamid = $userId }) }

        $result = _findDataverseOwnerId @splat -Team ' Contoso & makers '

        $result | Should -BeExactly $userId.ToLowerInvariant()
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "teams?`$select=teamid&`$filter=name eq @p1&@p1=%27Contoso%20%26%20makers%27 and teamtype ne 1" }
    }

    It 'should throw when <Case>' -ForEach @(
        @{ Case = 'there is no such user'; Owners = @(); Owner = @{ User = 'restore@contoso.com' }; Expected = "'dataRestore.defaultOwner' names a user with the sign-in name 'restore@contoso.com', but there's no such user in the environment 'contoso-test'." }
        @{ Case = 'there is no such team'; Owners = @(); Owner = @{ Team = 'Makers' }; Expected = "'dataRestore.defaultOwner' names the team 'Makers', but there's no such team that can own records in the environment 'contoso-test'." }
        @{ Case = 'there is more than one'; Owners = @(@{ systemuserid = '1'; isdisabled = $false }, @{ systemuserid = '2'; isdisabled = $false }); Owner = @{ User = '11111111-1111-1111-1111-111111111111' }; Expected = "'dataRestore.defaultOwner' names an application user for the application '11111111-1111-1111-1111-111111111111', but the environment 'contoso-test' has 2 of them, so the deployment can't tell which one to use." }
        @{ Case = 'the user is disabled'; Owners = @(@{ systemuserid = '1'; isdisabled = $true }); Owner = @{ User = 'restore@contoso.com' }; Expected = "'dataRestore.defaultOwner' names a user with the sign-in name 'restore@contoso.com', but the user is disabled in the environment 'contoso-test', so Dataverse can't give records to it." }
    ) {
        $script:owners = $Owners
        Mock _invokeDataverseWebApi { , @($script:owners) }

        { _findDataverseOwnerId @splat @Owner } | Should -Throw $Expected
    }
}
