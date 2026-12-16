# <copyright file="_resolveDataverseOwners.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _findDataverseRecords { param ($EnvironmentUrl, $EntitySetName, $PrimaryIdAttribute, $Ids, $Filter) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    $place = "the environment 'contoso-test'"
    $user1 = '00000000-0000-0000-0000-0000000000a1'
    $user2 = '00000000-0000-0000-0000-0000000000a2'
    $team1 = '00000000-0000-0000-0000-0000000000b1'
    $default = '00000000-0000-0000-0000-0000000000d1'

    function Invoke-Resolve {
        param ([object[]] $Owners, [hashtable] $OwnerMap = @{}, [string] $DefaultOwnerId)
        _resolveDataverseOwners -EnvironmentUrl $url -Owners $Owners -OwnerMap $OwnerMap -DefaultOwnerId $DefaultOwnerId -Place $place
    }
}

Describe '_resolveDataverseOwners' {

    BeforeEach {
        # Enabled users and teams in the target
        $script:inTarget = @{ systemusers = @($user1, $default); teams = @($team1) }
        Mock _findDataverseRecords {
            $found = @{}
            foreach ($id in $Ids) { if ($script:inTarget[$EntitySetName] -contains $id) { $found[$id] = @{} } }
            $found
        }
    }

    It 'should keep the owners that exist, checking enabled users and teams' {
        $result = Invoke-Resolve @(@{ Type = 'systemuser'; Id = $user1.ToUpperInvariant() }, @{ Type = 'team'; Id = $team1 })

        $result["systemuser:$user1"].Id | Should -Be $user1
        $result["team:$team1"].Type | Should -Be 'team'
        Should -Invoke _findDataverseRecords -Times 1 -ParameterFilter { $EntitySetName -eq 'systemusers' -and $PrimaryIdAttribute -eq 'systemuserid' -and $Filter -eq 'isdisabled eq false' }
        Should -Invoke _findDataverseRecords -Times 1 -ParameterFilter { $EntitySetName -eq 'teams' -and $PrimaryIdAttribute -eq 'teamid' -and $Filter -eq 'teamtype ne 1' }
    }

    It 'should map an owner onto another owner of the same kind' {
        $result = Invoke-Resolve @(@{ Type = 'systemuser'; Id = $user2 }) -OwnerMap @{ $user2.ToUpperInvariant() = " $user1 " }

        $result["systemuser:$user2"].Id | Should -Be $user1
        Should -Invoke _findDataverseRecords -Times 1 -ParameterFilter { $Ids -contains $user1 }
    }

    It 'should throw for a value in the owner map that is not a GUID' {
        { Invoke-Resolve @() -OwnerMap @{ $user2 = 'someone' } } |
            Should -Throw "The owner map maps '$user2' onto 'someone', which isn't the ID of a user or team. Each value must be a GUID."
    }

    It 'should throw, even with a default owner, when the owner map maps an owner onto one that does not exist' {
        { Invoke-Resolve @(@{ Type = 'systemuser'; Id = $user1 }) -OwnerMap @{ $user1 = $user2 } -DefaultOwnerId $default } |
            Should -Throw "The owner map maps owners onto IDs that aren't enabled users, or teams that can own records, in ${place}: '$user1' onto '$user2'. Correct the owner map."
    }

    It 'should throw for an owner ID that is not a GUID' {
        { Invoke-Resolve @(@{ Type = 'systemuser'; Id = "x') or (1 eq 1" }) } |
            Should -Throw "A record in the data has the owner 'x') or (1 eq 1', which isn't the ID of a user or team. Each owner ID must be a GUID."
        Should -Invoke _findDataverseRecords -Times 0
    }

    It 'should throw for an owner that is not a user or a team' {
        { Invoke-Resolve @(@{ Type = 'account'; Id = $user1 }) } |
            Should -Throw "A record in the data is owned by a 'account', but Dataverse records can only be owned by a user ('systemuser') or a team."
    }

    It 'should give the records of a missing owner to the default owner' {
        $result = Invoke-Resolve @(@{ Type = 'systemuser'; Id = $user2 }, @{ Type = 'systemuser'; Id = $user1 }) -DefaultOwnerId $default.ToUpperInvariant()

        $result["systemuser:$user2"].Id | Should -Be $default
        $result["systemuser:$user1"].Id | Should -Be $user1
    }

    It 'should throw, listing the missing owners, without a default owner' {
        { Invoke-Resolve @(@{ Type = 'systemuser'; Id = $user2 }, @{ Type = 'team'; Id = $user1 }) } |
            Should -Throw "These owners of the records aren't enabled users, or teams that can own records, in $place, so the restore can't give them the records: systemuser $user2, team $user1. Map them onto owners in the target, or give a default owner."
    }

    It 'should list only the first 10 missing owners' {
        $owners = 1..12 | ForEach-Object { @{ Type = 'systemuser'; Id = '00000000-0000-0000-0000-{0:d12}' -f $_ } }

        { Invoke-Resolve $owners } | Should -Throw '*, and 2 more. Map them onto*'
    }

    It 'should throw when the default owner is not a GUID, or not an enabled user' {
        { Invoke-Resolve @(@{ Type = 'systemuser'; Id = $user2 }) -DefaultOwnerId 'admin' } |
            Should -Throw "The default owner 'admin' isn't the ID of a user. It must be a GUID."
        { Invoke-Resolve @(@{ Type = 'systemuser'; Id = $user2 }) -DefaultOwnerId $team1 } |
            Should -Throw "The default owner '$team1' isn't an enabled user in $place."
    }
}
