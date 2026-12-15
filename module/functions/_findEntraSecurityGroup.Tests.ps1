# <copyright file="_findEntraSecurityGroup.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeGraphApi { param ($Method, $Path, $Body, [switch] $All) }

    function New-Group {
        param ([string] $Name = 'Contoso makers', [hashtable] $Settings = @{})
        $group = @{ id = 'g1'; displayName = $Name; description = $null; securityEnabled = $true; mailEnabled = $false; groupTypes = @() }
        foreach ($key in $Settings.Keys) { $group[$key] = $Settings[$key] }
        $group
    }
}

Describe '_findEntraSecurityGroup' {

    It 'should find the group by its display name' {
        Mock _invokeGraphApi { , @(New-Group) }

        $group = _findEntraSecurityGroup -Name 'Contoso makers'

        $group['id'] | Should -Be 'g1'
        Should -Invoke _invokeGraphApi -Times 1 -ParameterFilter {
            $Method -eq 'GET' -and $All -and
            $Path -eq 'groups?$filter=displayName%20eq%20%27Contoso%20makers%27&$select=id,displayName,description,securityEnabled,mailEnabled,groupTypes'
        }
    }

    It 'should write a single quote in the name as two, and encode the filter' {
        Mock _invokeGraphApi { , @() }

        $null = _findEntraSecurityGroup -Name "O'Brien & co"

        Should -Invoke _invokeGraphApi -Times 1 -ParameterFilter { $Path -like 'groups?$filter=displayName%20eq%20%27O%27%27Brien%20%26%20co%27&*' }
    }

    It 'should return $null when there is no group with the name' {
        Mock _invokeGraphApi { , @() }

        _findEntraSecurityGroup -Name 'Contoso makers' | Should -BeNullOrEmpty
    }

    It 'should throw when more than one group has the name' {
        Mock _invokeGraphApi { , @((New-Group), (New-Group -Settings @{ id = 'g2' })) }

        { _findEntraSecurityGroup -Name 'Contoso makers' } |
            Should -Throw "There are 2 groups named 'Contoso makers' in Entra ID, so the deployment can't tell which one to use. Give the group a name that no other group has."
    }

    It 'should throw when the group is not a security group, because <description>' -ForEach @(
        @{ Description = 'it is not security-enabled'; Settings = @{ securityEnabled = $false; mailEnabled = $true } }
        @{ Description = 'it is a Microsoft 365 group'; Settings = @{ groupTypes = @('Unified'); mailEnabled = $true } }
    ) {
        Mock _invokeGraphApi { , @(New-Group -Settings $settings) }

        { _findEntraSecurityGroup -Name 'Contoso makers' } |
            Should -Throw "The group 'Contoso makers' in Entra ID isn't a security group. Use a security group, or give the configuration's group a name that no other group has."
    }
}
