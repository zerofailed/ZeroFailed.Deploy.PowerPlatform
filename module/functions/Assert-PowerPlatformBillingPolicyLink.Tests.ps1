# <copyright file="Assert-PowerPlatformBillingPolicyLink.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1

    . $PSScriptRoot/_getPowerPlatformBillingPolicyMoveMessage.ps1

    # Make other functions available for mocking
    function _findPowerPlatformBillingPolicyOfEnvironment { param ($EnvironmentId) }
    function _getPowerPlatformBillingPolicyEnvironments { param ($BillingPolicyId) }
    function _invokePowerPlatformApi { param ($Method, $Path, $Body, $ApiVersion, [switch] $All) }
}

Describe 'Assert-PowerPlatformBillingPolicyLink' {

    BeforeEach {
        Mock Write-Warning {}
        Mock _invokePowerPlatformApi {}
        Mock _findPowerPlatformBillingPolicyOfEnvironment { $null }
        Mock _getPowerPlatformBillingPolicyEnvironments { , [string[]] @() }
        $link = @{
            BillingPolicyId = 'policy 1'
            BillingPolicyName = 'Contoso PAYG'
            EnvironmentId = 'env-1'
            Domain = 'contoso-test'
            Environment = @{ domain = 'contoso-test'; type = 'Sandbox'; isProduction = $false; adoptExisting = $false }
        }
    }

    It "should do nothing, without reading the other policies, when the policy's list has the environment, ignoring case" {
        Mock _getPowerPlatformBillingPolicyEnvironments { , [string[]] @('env-0', 'ENV-1') }

        $result = Assert-PowerPlatformBillingPolicyLink @link

        $result.Changes | Should -HaveCount 0
        Should -Invoke _getPowerPlatformBillingPolicyEnvironments -Times 1 -ParameterFilter { $BillingPolicyId -eq 'policy 1' }
        Should -Invoke _findPowerPlatformBillingPolicyOfEnvironment -Times 0
        Should -Invoke _invokePowerPlatformApi -Times 0
    }

    It 'should do nothing when the search of every policy finds the environment in the policy' {
        Mock _findPowerPlatformBillingPolicyOfEnvironment { @{ id = 'policy 1'; name = 'Contoso PAYG' } }

        $result = Assert-PowerPlatformBillingPolicyLink @link

        $result.Changes | Should -HaveCount 0
        Should -Invoke _findPowerPlatformBillingPolicyOfEnvironment -Times 1 -ParameterFilter { $EnvironmentId -eq 'env-1' }
        Should -Invoke _invokePowerPlatformApi -Times 0
    }

    It 'should add the environment to the policy when no policy has it' {
        $result = Assert-PowerPlatformBillingPolicyLink @link

        # The request body's property name is from BillingPolicyEnvironmentAddRequestModel in
        # https://learn.microsoft.com/rest/api/power-platform/licensing/billing-policy-environment/add-billing-policy-environment
        Should -Invoke _invokePowerPlatformApi -Times 1 -ParameterFilter {
            $Method -eq 'POST' -and $Path -eq 'licensing/billingPolicies/policy%201/environments/add' -and @($Body.environmentIds).Count -eq 1 -and $Body.environmentIds[0] -eq 'env-1'
        }
        $result.Changes | Should -HaveCount 1
        $result.Changes[0].Action | Should -Be 'Create'
        $result.Changes[0].Target | Should -Be "billing policy link of the environment 'contoso-test'"
        $result.Changes[0].Description | Should -Be "to the billing policy 'Contoso PAYG'"
        $result.Changes[0].Status | Should -Be 'Changed'
    }

    It 'should report the link that it would add in what-if mode, without adding it' {
        $result = Assert-PowerPlatformBillingPolicyLink @link -WhatIfMode

        Should -Invoke _invokePowerPlatformApi -Times 0
        $result.Changes[0].Status | Should -Be 'WouldChange'
    }

    It 'should throw when another policy has the environment' {
        Mock _findPowerPlatformBillingPolicyOfEnvironment { @{ id = 'policy-2'; name = 'Fabrikam PAYG' } }

        { Assert-PowerPlatformBillingPolicyLink @link } |
            Should -Throw "The environment 'contoso-test' is linked to the billing policy 'Fabrikam PAYG', not to 'Contoso PAYG'. The deployment doesn't move an environment to another billing policy, because that changes which Azure subscription pays for it. Remove the environment from 'Fabrikam PAYG', or set 'ppBillingPolicy' to that policy's settings."
        Should -Invoke _invokePowerPlatformApi -Times 0
    }

    It 'should warn, and report a change that a real run would stop at, when another policy has the environment in what-if mode, <description>' -ForEach @(
        @{ Description = 'when the policy exists'; PolicyId = 'policy 1' }
        @{ Description = 'even when the policy would be created'; PolicyId = $null }
    ) {
        $link.BillingPolicyId = $policyId
        Mock _findPowerPlatformBillingPolicyOfEnvironment { @{ id = 'policy-2'; name = 'Fabrikam PAYG' } }

        $result = Assert-PowerPlatformBillingPolicyLink @link -WhatIfMode

        Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*linked to the billing policy 'Fabrikam PAYG'*A real run would stop here." }
        Should -Invoke _invokePowerPlatformApi -Times 0
        $result.Changes | Should -HaveCount 1
        $result.Changes[0].Action | Should -Be 'Update'
        $result.Changes[0].Description | Should -Be "from the billing policy 'Fabrikam PAYG' to the billing policy 'Contoso PAYG'"
        $result.Changes[0].Status | Should -Be 'WouldStop'
    }

    It 'should report the link in what-if mode when the billing policy would be created, after checking that no policy has the environment' {
        $link.BillingPolicyId = $null

        $result = Assert-PowerPlatformBillingPolicyLink @link -WhatIfMode

        Should -Invoke _findPowerPlatformBillingPolicyOfEnvironment -Times 1
        Should -Invoke _getPowerPlatformBillingPolicyEnvironments -Times 0
        $result.Changes | Should -HaveCount 1
        $result.Changes[0].Action | Should -Be 'Create'
        $result.Changes[0].Status | Should -Be 'WouldChange'
    }

    It 'should report the link without reading anything in what-if mode when the environment would be created' {
        $link.EnvironmentId = $null

        $result = Assert-PowerPlatformBillingPolicyLink @link -WhatIfMode

        Should -Invoke _findPowerPlatformBillingPolicyOfEnvironment -Times 0
        $result.Changes | Should -HaveCount 1
        $result.Changes[0].Status | Should -Be 'WouldChange'
    }

    It 'should throw without the <missing> ID outside what-if mode' -ForEach @(
        @{ Missing = 'billing policy'; Key = 'BillingPolicyId' }
        @{ Missing = 'environment'; Key = 'EnvironmentId' }
    ) {
        $link[$key] = ''

        { Assert-PowerPlatformBillingPolicyLink @link } |
            Should -Throw "The deployment can't link the environment 'contoso-test' to the billing policy 'Contoso PAYG', because it has no ID for the $missing."
        Should -Invoke _invokePowerPlatformApi -Times 0
    }
}
