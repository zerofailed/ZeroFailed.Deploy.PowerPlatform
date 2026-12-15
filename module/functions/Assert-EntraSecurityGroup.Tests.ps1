# <copyright file="Assert-EntraSecurityGroup.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1

    # Make other functions available for mocking
    function _findEntraSecurityGroup { param ($Name) }
    function _invokeGraphApi { param ($Method, $Path, $Body, [switch] $All) }
    function _getGraphCallerObjectId {}

    $ownerId = '99999999-9999-9999-9999-999999999999'

    function New-Group {
        param ([hashtable] $Settings = @{})
        $group = @{ id = 'g1'; displayName = 'Contoso makers'; description = 'Makers'; securityEnabled = $true; mailEnabled = $false; groupTypes = @() }
        foreach ($key in $Settings.Keys) { $group[$key] = $Settings[$key] }
        $group
    }
}

Describe 'Assert-EntraSecurityGroup' {

    BeforeEach {
        Mock Write-Warning {}
        Mock _findEntraSecurityGroup { New-Group }
        Mock _getGraphCallerObjectId { $ownerId }
        Mock _invokeGraphApi -ParameterFilter { $Method -eq 'POST' } { @{ id = 'g-new' } }
        Mock _invokeGraphApi -ParameterFilter { $Method -eq 'PATCH' } {}
    }

    It 'should throw when the group has no name' {
        { Assert-EntraSecurityGroup -Group @{ name = ' ' } } | Should -Throw "Each item of 'entraGroups' must have 'name'."
    }

    Context 'A group that exists' {

        It 'should return the group, and change nothing, when it matches' {
            $result = Assert-EntraSecurityGroup -Group @{ name = ' Contoso makers '; description = 'Makers' }

            $result.Name | Should -Be 'Contoso makers'
            $result.Id | Should -Be 'g1'
            $result.Exists | Should -BeTrue
            $result.Changes | Should -HaveCount 0
            Should -Invoke _findEntraSecurityGroup -Times 1 -ParameterFilter { $Name -eq 'Contoso makers' }
            Should -Invoke _invokeGraphApi -Times 0
        }

        It 'should leave the description when the configuration does not give one' {
            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers' }

            $result.Changes | Should -HaveCount 0
        }

        It 'should update a description that differs, <description>' -ForEach @(
            @{ Description = 'from text'; Current = 'Makers'; Expected = "description: 'Makers' to 'Makers of apps'" }
            @{ Description = 'from none'; Current = $null; Expected = "description: none to 'Makers of apps'" }
        ) {
            Mock _findEntraSecurityGroup { New-Group @{ description = $current } }

            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers'; description = 'Makers of apps' }

            Should -Invoke _invokeGraphApi -Times 1 -ParameterFilter { $Method -eq 'PATCH' -and $Path -eq 'groups/g1' -and $Body.description -eq 'Makers of apps' }
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Action | Should -Be 'Update'
            $result.Changes[0].Target | Should -Be "Entra security group 'Contoso makers'"
            $result.Changes[0].Description | Should -Be $expected
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should report a different description in what-if mode, without changing it' {
            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers'; description = 'Makers of apps' } -WhatIfMode

            Should -Invoke _invokeGraphApi -Times 0
            $result.Changes[0].Status | Should -Be 'WouldChange'
        }

        It 'should report a different description, and leave it, with LookupOnly' {
            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers'; description = 'Makers of apps' } -LookupOnly

            Should -Invoke _invokeGraphApi -Times 0
            $result.Changes[0].Status | Should -Be 'NotChanged'
            $result.Exists | Should -BeTrue
        }
    }

    Context 'A group that does not exist' {

        BeforeEach {
            Mock _findEntraSecurityGroup { $null }
        }

        It 'should create a security group that is not mail-enabled, and return its ID' {
            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers'; description = 'Makers' }

            Should -Invoke _invokeGraphApi -Times 1 -ParameterFilter {
                $Method -eq 'POST' -and $Path -eq 'groups' -and
                $Body.displayName -eq 'Contoso makers' -and $Body.mailEnabled -eq $false -and $Body.securityEnabled -eq $true -and
                $Body.mailNickname -eq 'Contosomakers' -and $Body.description -eq 'Makers' -and
                "$($Body['owners@odata.bind'])" -eq "https://graph.microsoft.com/v1.0/directoryObjects/$ownerId"
            }
            $result.Id | Should -Be 'g-new'
            $result.Exists | Should -BeTrue
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Action | Should -Be 'Create'
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should use the mail nickname in the configuration, and send no description when there is none' {
            $null = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers'; mailNickname = 'contoso-makers' }

            Should -Invoke _invokeGraphApi -Times 1 -ParameterFilter { $Body.mailNickname -eq 'contoso-makers' -and !$Body.Contains('description') }
        }

        It 'should make a mail nickname of at most 64 characters, <description>' -ForEach @(
            @{ Description = 'from a long name'; Name = ('a' * 70); Expected = ('a' * 64) }
            @{ Description = 'when the name has no letters or digits'; Name = '£ € !'; Expected = 'group' }
        ) {
            $null = Assert-EntraSecurityGroup -Group @{ name = $name }

            Should -Invoke _invokeGraphApi -Times 1 -ParameterFilter { $Body.mailNickname -eq $expected }
        }

        It 'should warn, and create the group without an owner, when it cannot find its own object ID' {
            Mock _getGraphCallerObjectId { $null }

            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers' }

            Should -Invoke _invokeGraphApi -Times 1 -ParameterFilter { $Method -eq 'POST' -and !$Body.Contains('owners@odata.bind') }
            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*can't make the identity an owner of the security group 'Contoso makers'*" }
            $result.Exists | Should -BeTrue
        }

        It 'should not read its own object ID in what-if mode' {
            $null = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers' } -WhatIfMode

            Should -Invoke _getGraphCallerObjectId -Times 0
        }

        It 'should throw when Microsoft Graph returns no ID' {
            Mock _invokeGraphApi -ParameterFilter { $Method -eq 'POST' } { @{} }

            { Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers' } } |
                Should -Throw "Microsoft Graph created the security group 'Contoso makers', but returned no object ID for it."
        }

        It 'should report the group in what-if mode, without creating it' {
            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers' } -WhatIfMode

            Should -Invoke _invokeGraphApi -Times 0
            $result.Id | Should -BeNullOrEmpty
            $result.Exists | Should -BeFalse
            $result.Changes[0].Status | Should -Be 'WouldChange'
        }

        It 'should throw with LookupOnly' {
            { Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers' } -LookupOnly } |
                Should -Throw "There's no security group named 'Contoso makers' in Entra ID, and 'EntraGroupsLookupOnly' is true, so the deployment can't create it. Create the group, or set 'EntraGroupsLookupOnly' to false."
            Should -Invoke _invokeGraphApi -Times 0
        }

        It 'should warn, and report a change that would stop a real run, with LookupOnly in what-if mode' {
            $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso makers' } -LookupOnly -WhatIfMode

            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "There's no security group named 'Contoso makers'*A real run would stop here." }
            $result.Exists | Should -BeFalse
            $result.Changes[0].Status | Should -Be 'WouldStop'
        }
    }
}
