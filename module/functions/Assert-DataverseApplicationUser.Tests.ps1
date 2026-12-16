# <copyright file="Assert-DataverseApplicationUser.Tests.ps1" company="Endjin Limited">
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
    $appId = '33333333-3333-3333-3333-333333333333'
    $unitId = '22222222-2222-2222-2222-222222222222'
    $environment = @{ domain = 'contoso-test'; isProduction = $false; adoptExisting = $false }

    function New-AppUser {
        param ([hashtable] $Settings = @{})
        $user = @{ appId = $appId; name = 'Contoso pipeline'; roles = @('System Customizer') }
        foreach ($key in $Settings.Keys) { $user[$key] = $Settings[$key] }
        $user
    }

    function Set-Environment {
        param ($User = @{ systemuserid = 'u1'; isdisabled = $false; _businessunitid_value = $unitId }, [object[]] $Assigned = @())
        $script:userRecords = $User ? @($User) : @()
        $script:assigned = $Assigned
    }

    function Invoke-Assert {
        param ([hashtable] $User = (New-AppUser), [hashtable] $Options = @{})
        Assert-DataverseApplicationUser -EnvironmentUrl $url -ApplicationUser $User -Environment $environment @Options
    }
}

Describe 'Assert-DataverseApplicationUser' {

    BeforeEach {
        Mock Write-Warning {}
        Set-Environment
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'systemusers`?*' } { , $script:userRecords }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'systemusers(*)/systemuserroles_association`?*' } { , $script:assigned }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'roles`?*' } {
            , @(@{ roleid = 'r-cust'; name = 'System Customizer' }, @{ roleid = 'r-admin'; name = 'System Administrator' })
        }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'businessunits`?*' } { , @(@{ businessunitid = $unitId }) }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -ne 'GET' } {}
    }

    It 'should throw when appId is not a GUID' {
        { Invoke-Assert -User (New-AppUser @{ appId = 'pipeline' }) } |
            Should -Throw "Each item of 'applicationUsers' must have 'appId': the client ID of an Entra ID application, which is a GUID. 'pipeline' isn't one."
    }

    It 'should throw without the URL' {
        { Assert-DataverseApplicationUser -EnvironmentUrl ' ' -ApplicationUser (New-AppUser) -Environment $environment } |
            Should -Throw "The deployment needs the URL of the environment 'contoso-test' to check the application user 'Contoso pipeline ($appId)'."
    }

    It 'should find the user by the application ID, and change nothing when it matches' {
        Set-Environment -Assigned @(@{ roleid = 'r-cust'; name = 'System Customizer' })

        $result = Invoke-Assert

        $result.Name | Should -Be "Contoso pipeline ($appId)"
        $result.Id | Should -Be 'u1'
        $result.Changes | Should -HaveCount 0
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $All -and $Path -eq "systemusers?`$select=systemuserid,isdisabled,_businessunitid_value&`$filter=applicationid eq $appId"
        }
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -eq "systemusers(u1)/systemuserroles_association?`$select=roleid,name" }
        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
    }

    It 'should name the user by its application ID when the configuration has no name' {
        Set-Environment -Assigned @(@{ roleid = 'r-cust'; name = 'System Customizer' })

        (Invoke-Assert -User (New-AppUser @{ name = $null })).Name | Should -Be $appId
    }

    It 'should throw when there is more than one application user' {
        $script:userRecords = @(@{ systemuserid = 'u1' }, @{ systemuserid = 'u2' })

        { Invoke-Assert } | Should -Throw "The environment 'contoso-test' has 2 application users for the application '$appId', so the deployment can't tell which one to use."
    }

    It 'should enable a disabled user, then add its roles' {
        Set-Environment -User @{ systemuserid = 'u1'; isdisabled = $true; _businessunitid_value = $unitId }

        $result = Invoke-Assert

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'PATCH' -and $Path -eq 'systemusers(u1)' -and $Body.isdisabled -eq $false -and $Headers['If-Match'] -eq '*' }
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $Method -eq 'POST' -and $Path -eq 'systemusers(u1)/systemuserroles_association/$ref' -and $Body['@odata.id'] -eq "$url/api/data/v9.2/roles(r-cust)"
        }
        $result.Changes.Description | Should -Be @('status: disabled to enabled', "add the role 'System Customizer'")
        $result.Changes[0].Target | Should -Be "application user 'Contoso pipeline ($appId)' in the environment 'contoso-test'"
    }

    It 'should not read or change the roles when the configuration does not give them' {
        $result = Invoke-Assert -User (New-AppUser @{ roles = $null })

        $result.Changes | Should -HaveCount 0
        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Path -like 'roles`?*' -or $Path -like '*systemuserroles_association*' }
    }

    Context 'A role that the configuration does not list' {

        BeforeEach {
            Set-Environment -User @{ systemuserid = 'u1'; isdisabled = $true; _businessunitid_value = $unitId } -Assigned @(@{ roleid = 'r-admin'; name = 'System Administrator' })
        }

        It 'should throw without AllowDestructive, before it changes anything' {
            { Invoke-Assert } |
                Should -Throw "The deployment can't remove the role 'System Administrator' from the application user 'Contoso pipeline ($appId)' in the environment 'contoso-test' unless 'PowerPlatformAllowDestructive' is true*"
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
        }

        It 'should remove the role with AllowDestructive' {
            $result = Invoke-Assert -Options @{ AllowDestructive = $true }

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'DELETE' -and $Path -eq 'systemusers(u1)/systemuserroles_association(r-admin)/$ref' }
            $result.Changes.Description | Should -Be @('status: disabled to enabled', "add the role 'System Customizer'", "remove the role 'System Administrator'")
        }
    }

    Context 'A user that does not exist' {

        BeforeEach {
            Set-Environment -User $null
        }

        It 'should create the user for the application in the root business unit, then add its roles' {
            $result = Invoke-Assert

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
                $Method -eq 'POST' -and $Path -eq 'systemusers' -and $Body.applicationid -eq $appId -and
                $Body['businessunitid@odata.bind'] -eq "/businessunits($unitId)" -and $Body.systemuserid -match '^[0-9a-f-]{36}$'
            }
            $userId = $result.Id
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'POST' -and $Path -eq "systemusers($userId)/systemuserroles_association/`$ref" }
            $result.Changes.Description | Should -Be @('application user', "add the role 'System Customizer'")
            $result.Changes[0].Action | Should -Be 'Create'
        }

        It 'should report the user and its roles in what-if mode, without creating them' {
            $result = Invoke-Assert -Options @{ WhatIfMode = $true }

            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
            $result.Id | Should -BeNullOrEmpty
            $result.Changes.Status | Should -Be @('WouldChange', 'WouldChange')
        }

        It 'should attach the changes that it made to the error when a later change fails' {
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'POST' -and $Path -like '*systemuserroles_association*' } { throw 'The Dataverse Web API returned 403.' }

            $failure = $null
            try { Invoke-Assert } catch { $failure = $_ }

            $failure.Exception.Message | Should -Be 'The Dataverse Web API returned 403.'
            $failure.Exception.Data['PowerPlatformChanges'] | Should -HaveCount 1
        }
    }

    Context 'An environment that the deployment would create' {

        It 'should report the user and its roles in what-if mode, without reading anything' {
            $result = Assert-DataverseApplicationUser -EnvironmentUrl '' -ApplicationUser (New-AppUser) -Environment $environment -NewEnvironment -WhatIfMode

            Should -Invoke _invokeDataverseWebApi -Times 0
            $result.Changes.Description | Should -Be @('application user', "add the role 'System Customizer'")
        }

        It 'should report only the user when the configuration does not give roles' {
            $result = Assert-DataverseApplicationUser -EnvironmentUrl '' -ApplicationUser (New-AppUser @{ roles = $null }) -Environment $environment -NewEnvironment -WhatIfMode

            $result.Changes | Should -HaveCount 1
        }

        It 'should throw outside what-if mode' {
            { Assert-DataverseApplicationUser -EnvironmentUrl $url -ApplicationUser (New-AppUser) -Environment $environment -NewEnvironment } |
                Should -Throw "The deployment can't create the application user 'Contoso pipeline ($appId)', because the environment doesn't exist."
        }
    }
}
