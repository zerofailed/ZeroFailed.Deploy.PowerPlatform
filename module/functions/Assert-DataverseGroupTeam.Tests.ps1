# <copyright file="Assert-DataverseGroupTeam.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1
    . $PSScriptRoot/_getDataverseEnvironmentRoot.ps1
    . $PSScriptRoot/_getDataverseRootBusinessUnitId.ps1
    . $PSScriptRoot/_getDataverseRoleChanges.ps1
    . $PSScriptRoot/_setDataverseRoles.ps1

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, $Headers, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    $groupId = '11111111-1111-1111-1111-111111111111'
    $unitId = '22222222-2222-2222-2222-222222222222'
    $environment = @{ domain = 'contoso-test'; isProduction = $false; adoptExisting = $false }

    function New-Team {
        param ([hashtable] $Settings = @{})
        $team = @{ name = 'Makers'; entraGroup = 'Contoso makers'; membershipType = 'Members'; roles = @('Environment Maker') }
        foreach ($key in $Settings.Keys) { $team[$key] = $Settings[$key] }
        $team
    }

    # The roles in the business unit, and the team in the environment
    function Set-Environment {
        param ($Team = @{ teamid = 't1'; name = 'Makers'; _businessunitid_value = $unitId }, [object[]] $Assigned = @(), [object[]] $Roles = @(
            @{ roleid = 'r-maker'; name = 'Environment Maker' }
            @{ roleid = 'r-basic'; name = 'Basic User' }
            @{ roleid = 'r-admin'; name = 'System Administrator' }
        ))
        $script:teamRecords = $Team ? @($Team) : @()
        $script:assigned = $Assigned
        $script:roles = $Roles
    }

    function Invoke-Assert {
        param ([hashtable] $Team = (New-Team), [hashtable] $Options = @{})
        Assert-DataverseGroupTeam -EnvironmentUrl $url -Team $Team -GroupId $groupId -Environment $environment @Options
    }
}

Describe 'Assert-DataverseGroupTeam' {

    BeforeEach {
        Mock Write-Warning {}
        Set-Environment
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'teams`?*' } { , $script:teamRecords }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'teams(*)/teamroles_association`?*' } { , $script:assigned }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'roles`?*' } { , $script:roles }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'businessunits`?*' } { , @(@{ businessunitid = $unitId }) }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -ne 'GET' } {}
    }

    Context 'Checking the settings' {

        It 'should throw without <setting>' -ForEach @(
            @{ Setting = 'name'; Team = @{ name = ' ' } }
            @{ Setting = 'entraGroup'; Team = @{ entraGroup = $null } }
        ) {
            { Invoke-Assert -Team (New-Team $team) } | Should -Throw "Each item of 'dataverseTeams' must have 'name' and 'entraGroup'."
        }

        It 'should throw for an unknown membership type' {
            { Invoke-Assert -Team (New-Team @{ membershipType = 'Everyone' }) } | Should -Throw "The team 'Makers' has the membership type 'Everyone'. It must be one of: Members, Owners, Guests, MembersAndGuests."
        }

        It 'should throw when the group ID is not a GUID' {
            { Assert-DataverseGroupTeam -EnvironmentUrl $url -Team (New-Team) -GroupId 'g1' -Environment $environment } |
                Should -Throw "The object ID of the security group 'Contoso makers' is 'g1', which isn't a GUID."
        }

        It 'should throw without the URL' {
            { Assert-DataverseGroupTeam -EnvironmentUrl ' ' -Team (New-Team) -GroupId $groupId -Environment $environment } |
                Should -Throw "The deployment needs the URL of the environment 'contoso-test' to check the team 'Makers'."
        }
    }

    Context 'Finding the team' {

        It 'should find the group team by its group and membership type, <type>' -ForEach @(
            @{ Type = 'MembersAndGuests'; Value = 0 }
            @{ Type = 'Members'; Value = 1 }
            @{ Type = 'Owners'; Value = 2 }
            @{ Type = 'Guests'; Value = 3 }
        ) {
            $null = Invoke-Assert -Team (New-Team @{ membershipType = $type })

            $filter = [uri]::EscapeDataString("azureactivedirectoryobjectid eq $groupId and teamtype eq 2 and membershiptype eq $value")
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
                $EnvironmentUrl -eq $url -and $All -and $Path -eq "teams?`$select=teamid,name,_businessunitid_value&`$filter=$filter"
            }
        }

        It 'should use the membership type Members when it is not set' {
            $null = Invoke-Assert -Team (New-Team @{ membershipType = $null })

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like 'teams`?*membershiptype%20eq%201' }
        }

        It 'should throw when there is more than one team' {
            Set-Environment -Team $null
            $script:teamRecords = @(@{ teamid = 't1'; name = 'A' }, @{ teamid = 't2'; name = 'B' })

            { Invoke-Assert } |
                Should -Throw "The environment 'contoso-test' has 2 group teams for the security group 'Contoso makers' with the membership type 'Members', so the deployment can't tell which one is the team 'Makers'."
        }
    }

    Context 'A team that exists' {

        It 'should change nothing when the team matches' {
            Set-Environment -Assigned @(@{ roleid = 'r-maker'; name = 'Environment Maker' })

            $result = Invoke-Assert

            $result.Name | Should -Be 'Makers'
            $result.Id | Should -Be 't1'
            $result.Changes | Should -HaveCount 0
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "roles?`$select=roleid,name&`$filter=_businessunitid_value eq $unitId" }
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "teams(t1)/teamroles_association?`$select=roleid,name" }
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
        }

        It 'should rename the team' {
            Set-Environment -Team @{ teamid = 't1'; name = 'makers (old)'; _businessunitid_value = $unitId } -Assigned @(@{ roleid = 'r-maker'; name = 'Environment Maker' })

            $result = Invoke-Assert

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'PATCH' -and $Path -eq 'teams(t1)' -and $Body.name -eq 'Makers' -and $Headers['If-Match'] -eq '*' }
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Target | Should -Be "team 'Makers' in the environment 'contoso-test'"
            $result.Changes[0].Description | Should -Be "name: 'makers (old)' to 'Makers'"
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should add a missing role, matching its name in any case' {
            $result = Invoke-Assert -Team (New-Team @{ roles = @('environment maker', ' Environment Maker ') })

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
                $Method -eq 'POST' -and $Path -eq 'teams(t1)/teamroles_association/$ref' -and $Body['@odata.id'] -eq "$url/api/data/v9.2/roles(r-maker)"
            }
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Description | Should -Be "add the role 'Environment Maker'"
        }

        It 'should not read or change the roles when the configuration does not give them' {
            Set-Environment -Assigned @(@{ roleid = 'r-admin'; name = 'System Administrator' })

            $result = Invoke-Assert -Team (New-Team @{ roles = $null })

            $result.Changes | Should -HaveCount 0
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Path -like 'roles`?*' -or $Path -like '*teamroles_association*' }
        }

        Context 'A role that the configuration does not list' {

            BeforeEach {
                Set-Environment -Team @{ teamid = 't1'; name = 'makers (old)'; _businessunitid_value = $unitId } -Assigned @(@{ roleid = 'r-admin'; name = 'System Administrator' })
            }

            It 'should throw without AllowDestructive, before it changes anything' {
                { Invoke-Assert } |
                    Should -Throw "The deployment can't remove the role 'System Administrator' from the team 'Makers' in the environment 'contoso-test' unless 'PowerPlatformAllowDestructive' is true*"
                Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
            }

            It 'should remove the role with AllowDestructive, after the other changes' {
                $result = Invoke-Assert -Options @{ AllowDestructive = $true }

                Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'DELETE' -and $Path -eq 'teams(t1)/teamroles_association(r-admin)/$ref' }
                $result.Changes.Description | Should -Be @("name: 'makers (old)' to 'Makers'", "add the role 'Environment Maker'", "remove the role 'System Administrator'")
                $result.Changes.Status | Should -Be @('Changed', 'Changed', 'Changed')
            }

            It 'should remove every role when the configuration gives an empty list' {
                $result = Invoke-Assert -Team (New-Team @{ roles = @() }) -Options @{ AllowDestructive = $true }

                $result.Changes[-1].Description | Should -Be "remove the role 'System Administrator'"
                Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -eq 'POST' }
            }

            It 'should warn, and report the removal as a change that would stop a real run, in what-if mode' {
                $result = Invoke-Assert -Options @{ WhatIfMode = $true }

                Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
                Should -Invoke Write-Warning -Times 1
                $result.Changes.Status | Should -Be @('WouldChange', 'WouldChange', 'WouldStop')
            }
        }
    }

    Context 'A team that does not exist' {

        BeforeEach {
            Set-Environment -Team $null
        }

        It 'should create the team in the root business unit, then add its roles' {
            $result = Invoke-Assert -Team (New-Team @{ membershipType = 'Owners' })

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "businessunits?`$select=businessunitid&`$filter=_parentbusinessunitid_value eq null" }
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
                $Method -eq 'POST' -and $Path -eq 'teams' -and
                $Body.name -eq 'Makers' -and $Body.teamtype -eq 2 -and $Body.membershiptype -eq 2 -and
                $Body.azureactivedirectoryobjectid -eq $groupId -and $Body['businessunitid@odata.bind'] -eq "/businessunits($unitId)" -and
                $Body.teamid -match '^[0-9a-f-]{36}$'
            }
            $result.Id | Should -Match '^[0-9a-f-]{36}$'
            $teamId = $result.Id
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'POST' -and $Path -eq "teams($teamId)/teamroles_association/`$ref" }
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Path -like '*teamroles_association`?*' }
            $result.Changes.Description | Should -Be @("group team for 'Contoso makers' (Owners)", "add the role 'Environment Maker'")
        }

        It 'should attach the changes that it made to the error when a later change fails' {
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'POST' -and $Path -like '*teamroles_association*' } { throw 'The Dataverse Web API returned 403.' }

            $failure = $null
            try { Invoke-Assert } catch { $failure = $_ }

            $failure.Exception.Message | Should -Be 'The Dataverse Web API returned 403.'
            $made = $failure.Exception.Data['PowerPlatformChanges']
            $made | Should -HaveCount 1
            $made[0].Action | Should -Be 'Create'
            $made[0].Status | Should -Be 'Changed'
        }

        It 'should throw when there is no root business unit' {
            Mock _invokeDataverseWebApi -ParameterFilter { $Path -like 'businessunits`?*' } { , @() }

            { Invoke-Assert } | Should -Throw "The Dataverse Web API of $url returned no root business unit, so the deployment can't create the team 'Makers'."
        }

        It 'should report the team and its roles in what-if mode, without creating them' {
            $result = Invoke-Assert -Options @{ WhatIfMode = $true }

            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
            $result.Id | Should -BeNullOrEmpty
            $result.Changes.Status | Should -Be @('WouldChange', 'WouldChange')
        }
    }

    Context 'A role that the environment does not have' {

        It 'should throw before it changes anything' {
            Set-Environment -Team $null

            { Invoke-Assert -Team (New-Team @{ roles = @('Environment Maker', 'Data Steward') }) } |
                Should -Throw "The environment 'contoso-test' has no security role named 'Data Steward' in the business unit of the team 'Makers'. Check the name, and that a solution that the deployment imports adds the role."
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
        }

        It 'should warn, and report the role, in what-if mode' {
            $result = Invoke-Assert -Team (New-Team @{ roles = @('Data Steward') }) -Options @{ WhatIfMode = $true }

            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*no security role named 'Data Steward'*A real run would stop here if the role still doesn't exist." }
            $result.Changes[0].Description | Should -Be "add the role 'Data Steward'"
            $result.Changes[0].Status | Should -Be 'WouldChange'
        }

        It 'should throw when more than one role has the name' {
            Set-Environment -Roles @(@{ roleid = 'r1'; name = 'Environment Maker' }, @{ roleid = 'r2'; name = 'Environment Maker' })

            { Invoke-Assert } | Should -Throw "The environment 'contoso-test' has 2 security roles named 'Environment Maker' in the business unit of the team 'Makers', so the deployment can't tell which one to give it."
        }
    }

    Context 'An environment or a group that the deployment would create' {

        It 'should report the team and its roles in what-if mode, without reading anything, <description>' -ForEach @(
            @{ Description = 'for a new environment'; Options = @{ NewEnvironment = $true; WhatIfMode = $true }; GroupId = $groupId }
            @{ Description = 'for a new group'; Options = @{ WhatIfMode = $true }; GroupId = '' }
        ) {
            $result = Assert-DataverseGroupTeam -EnvironmentUrl '' -Team (New-Team @{ roles = @('Environment Maker', 'Basic User') }) -GroupId $groupId -Environment $environment @options

            Should -Invoke _invokeDataverseWebApi -Times 0
            $result.Changes.Description | Should -Be @("group team for 'Contoso makers' (Members)", "add the role 'Environment Maker'", "add the role 'Basic User'")
            $result.Changes.Status | Should -Be @('WouldChange', 'WouldChange', 'WouldChange')
        }

        It 'should report only the team when the configuration does not give roles' {
            $result = Assert-DataverseGroupTeam -EnvironmentUrl '' -Team (New-Team @{ roles = $null }) -GroupId '' -Environment $environment -WhatIfMode

            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Action | Should -Be 'Create'
        }

        It 'should throw outside what-if mode, <description>' -ForEach @(
            @{ Description = 'for a new environment'; NewEnvironment = $true; GroupId = $groupId; Expected = "the environment doesn't exist" }
            @{ Description = 'for a new group'; NewEnvironment = $false; GroupId = $null; Expected = "the security group 'Contoso makers' doesn't exist" }
        ) {
            { Assert-DataverseGroupTeam -EnvironmentUrl $url -Team (New-Team) -GroupId $groupId -Environment $environment -NewEnvironment:$newEnvironment } |
                Should -Throw "The deployment can't create the team 'Makers', because $expected."
        }
    }
}
