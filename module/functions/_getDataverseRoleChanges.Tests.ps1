# <copyright file="_getDataverseRoleChanges.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $environment = @{ domain = 'contoso-test'; isProduction = $false; adoptExisting = $false }

    function Get-Plan {
        param ([string[]] $RoleNames, [object[]] $CurrentRoles = @(), [bool] $AllowDestructive = $false, [bool] $WhatIfMode = $false)
        _getDataverseRoleChanges -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -BusinessUnitId 'bu1' -RoleNames $RoleNames -CurrentRoles $CurrentRoles `
            -Owner "the team 'Makers'" -Place "the environment 'contoso-test'" -Environment $environment -AllowDestructive $AllowDestructive -WhatIfMode $WhatIfMode
    }
}

Describe '_getDataverseRoleChanges' {

    BeforeEach {
        Mock Write-Warning {}
        Mock _invokeDataverseWebApi { , @(@{ roleid = 'r-basic'; name = 'Basic User' }, @{ roleid = 'r-cust'; name = 'System Customizer' }) }
    }

    It 'should look for the roles in the business unit' {
        $null = Get-Plan -RoleNames @('Basic User')

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'GET' -and $All -and $Path -eq 'roles?$select=roleid,name&$filter=_businessunitid_value eq bu1' }
    }

    It 'should add the roles that the team does not have, ignoring the case of the names' {
        $plan = Get-Plan -RoleNames @('basic user', 'System Customizer') -CurrentRoles @(@{ roleid = 'r-cust'; name = 'System Customizer' })

        $plan.ToAdd | Should -HaveCount 1
        $plan.ToAdd[0].Id | Should -Be 'r-basic'
        $plan.ToAdd[0].Name | Should -Be 'Basic User'
        $plan.ToRemove | Should -HaveCount 0
    }

    It 'should remove a role that the configuration does not list, with AllowDestructive' {
        $plan = Get-Plan -RoleNames @() -CurrentRoles @(@{ roleid = 'r-cust'; name = 'System Customizer' }) -AllowDestructive $true

        $plan.ToRemove | Should -HaveCount 1
        $plan.ToRemove[0].Id | Should -Be 'r-cust'
        $plan.ToRemove[0].Mode | Should -Be 'Apply'
    }

    It 'should throw when removing a role is not allowed' {
        { Get-Plan -RoleNames @() -CurrentRoles @(@{ roleid = 'r-cust'; name = 'System Customizer' }) } |
            Should -Throw "The deployment can't remove the role 'System Customizer' from the team 'Makers' in the environment 'contoso-test' unless*"
    }

    It 'should throw when two roles have the name' {
        Mock _invokeDataverseWebApi { , @(@{ roleid = 'r1'; name = 'Basic User' }, @{ roleid = 'r2'; name = 'Basic User' }) }

        { Get-Plan -RoleNames @('Basic User') } |
            Should -Throw "The environment 'contoso-test' has 2 security roles named 'Basic User' in the business unit of the team 'Makers', so the deployment can't tell which one to give it."
    }

    It 'should throw when there is no role with the name' {
        { Get-Plan -RoleNames @('Auditor') } |
            Should -Throw "The environment 'contoso-test' has no security role named 'Auditor' in the business unit of the team 'Makers'. Check the name, and that a solution that the deployment imports adds the role."
    }

    It 'should warn, and add the role without an ID, when there is no role with the name in what-if mode' {
        $plan = Get-Plan -RoleNames @('Auditor') -WhatIfMode $true

        $plan.ToAdd | Should -HaveCount 1
        $plan.ToAdd[0].Id | Should -BeNullOrEmpty
        Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*A real run would stop here if the role still doesn't exist." }
    }
}
