# <copyright file="Assert-PowerPlatformBillingPolicy.Tests.ps1" company="Endjin Limited">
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
    function _findPowerPlatformBillingPolicy { param ($Name, [switch] $All) }
    function _findPowerPlatformBillingPolicyOfEnvironment { param ($EnvironmentId) }
    function _invokePowerPlatformApi { param ($Method, $Path, $Body, $ApiVersion, [switch] $All) }

    $subscriptionId = '00000000-0000-0000-0000-000000000001'

    function New-Settings {
        param ([hashtable] $Settings = @{})
        $policy = @{ name = 'Contoso PAYG'; location = 'unitedkingdom'; subscriptionId = $subscriptionId; resourceGroup = 'contoso-billing' }
        foreach ($key in $Settings.Keys) { $policy[$key] = $Settings[$key] }
        $policy
    }

    # A billing policy as the Power Platform API returns it. The property names are from BillingPolicyResponseModel in
    # https://learn.microsoft.com/rest/api/power-platform/licensing/billing-policy/get-billing-policy
    function New-Found {
        param ([hashtable] $Settings = @{}, [hashtable] $Instrument = @{})
        $instrumentModel = @{ id = 'instrument-1'; subscriptionId = $subscriptionId; resourceGroup = 'contoso-billing' }
        foreach ($key in $Instrument.Keys) { $instrumentModel[$key] = $Instrument[$key] }
        $found = @{ id = 'policy-1'; name = 'Contoso PAYG'; location = 'unitedkingdom'; status = 'Enabled'; billingInstrument = $instrumentModel }
        foreach ($key in $Settings.Keys) { $found[$key] = $Settings[$key] }
        $found
    }
}

Describe 'Assert-PowerPlatformBillingPolicy' {

    BeforeEach {
        Mock Write-Warning {}
        Mock _invokePowerPlatformApi { @{ id = 'policy-new'; name = 'Contoso PAYG' } }
        $environment = @{ domain = 'contoso-test'; type = 'Sandbox'; isProduction = $false; adoptExisting = $false }
    }

    Context 'A policy that exists' {

        BeforeEach {
            Mock _findPowerPlatformBillingPolicy { New-Found }
            Mock _findPowerPlatformBillingPolicyOfEnvironment { $null }
        }

        It 'should return the policy, with no changes, when it matches the configuration' {
            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment

            $result.Id | Should -Be 'policy-1'
            $result.Name | Should -Be 'Contoso PAYG'
            $result.Exists | Should -BeTrue
            $result.Changes | Should -HaveCount 0
            Should -Invoke _findPowerPlatformBillingPolicy -Times 1 -ParameterFilter { $Name -eq 'Contoso PAYG' }
            Should -Invoke _invokePowerPlatformApi -Times 0
        }

        It 'should ignore case and spaces at either end when it compares the settings' {
            $settings = New-Settings @{ name = ' Contoso PAYG '; location = 'UnitedKingdom'; subscriptionId = $subscriptionId.ToUpperInvariant(); resourceGroup = 'Contoso-Billing ' }

            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy $settings -Environment $environment

            $result.Changes | Should -HaveCount 0
            Should -Invoke _findPowerPlatformBillingPolicy -Times 1 -ParameterFilter { $Name -eq 'Contoso PAYG' }
        }

        It 'should throw, listing every difference, when the location, subscription or resource group differ' {
            Mock _findPowerPlatformBillingPolicy { New-Found @{ location = 'europe' } -Instrument @{ resourceGroup = 'other-rg' } }

            { Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment } |
                Should -Throw "The billing policy 'Contoso PAYG' doesn't have the settings in the configuration, and the deployment can't change them:`n- location: the policy has 'europe', and the configuration has 'unitedkingdom'`n- resourceGroup: the policy has 'other-rg', and the configuration has 'contoso-billing'`nCorrect the configuration, or give the policy another name so that the deployment creates a new one."
            Should -Invoke _invokePowerPlatformApi -Times 0
        }

        It 'should treat a policy with no billing instrument as having a different subscription and resource group' {
            Mock _findPowerPlatformBillingPolicy { New-Found @{ billingInstrument = $null } }

            { Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment } |
                Should -Throw "*- subscriptionId: the policy has '', *- resourceGroup: the policy has '', *"
        }

        It 'should warn, and report changes that a real run would stop at, for the differences in what-if mode' {
            Mock _findPowerPlatformBillingPolicy { New-Found -Instrument @{ subscriptionId = '00000000-0000-0000-0000-000000000002' } }

            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment -WhatIfMode

            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*subscriptionId: the policy has '00000000-0000-0000-0000-000000000002'*A real run would stop here." }
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Action | Should -Be 'Update'
            $result.Changes[0].Target | Should -Be "billing policy 'Contoso PAYG'"
            $result.Changes[0].Description | Should -Be "subscriptionId '00000000-0000-0000-0000-000000000002' to '$subscriptionId'"
            $result.Changes[0].Status | Should -Be 'WouldStop'
            $result.Exists | Should -BeTrue
        }

        It 'should enable a disabled policy, with its name and the status only' {
            Mock _findPowerPlatformBillingPolicy { New-Found @{ id = 'policy 1'; name = 'CONTOSO PAYG'; status = 'Disabled' } }

            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment

            Should -Invoke _invokePowerPlatformApi -Times 1 -ParameterFilter {
                $Method -eq 'PUT' -and $Path -eq 'licensing/billingPolicies/policy%201' -and $Body.Count -eq 2 -and $Body.name -ceq 'CONTOSO PAYG' -and $Body.status -eq 'Enabled'
            }
            $result.Name | Should -BeExactly 'CONTOSO PAYG'
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Action | Should -Be 'Update'
            $result.Changes[0].Description | Should -Be "status 'Disabled' to 'Enabled'"
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should check that no other policy has the environment before it enables the policy' {
            Mock _findPowerPlatformBillingPolicy { New-Found @{ status = 'Disabled' } }
            Mock _findPowerPlatformBillingPolicyOfEnvironment { @{ id = 'policy-2'; name = 'Fabrikam PAYG' } }

            { Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -EnvironmentId 'env-1' -Domain 'contoso-test' -Environment $environment } |
                Should -Throw "The environment 'contoso-test' is linked to the billing policy 'Fabrikam PAYG', not to 'Contoso PAYG'.*"
            Should -Invoke _invokePowerPlatformApi -Times 0
        }

        It 'should enable the policy when the environment is already linked to it' {
            Mock _findPowerPlatformBillingPolicy { New-Found @{ status = 'Disabled' } }
            Mock _findPowerPlatformBillingPolicyOfEnvironment { @{ id = 'policy-1'; name = 'Contoso PAYG' } }

            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -EnvironmentId 'env-1' -Domain 'contoso-test' -Environment $environment

            Should -Invoke _invokePowerPlatformApi -Times 1 -ParameterFilter { $Method -eq 'PUT' }
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should name the environment by its ID in the message when there is no domain' {
            Mock _findPowerPlatformBillingPolicy { New-Found @{ status = 'Disabled' } }
            Mock _findPowerPlatformBillingPolicyOfEnvironment { @{ id = 'policy-2'; name = 'Fabrikam PAYG' } }

            { Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -EnvironmentId 'env-1' -Environment $environment } |
                Should -Throw "The environment 'env-1' is linked to*"
        }

        It 'should report that it would enable a disabled policy in what-if mode' {
            Mock _findPowerPlatformBillingPolicy { New-Found @{ status = 'Disabled' } }

            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment -WhatIfMode

            Should -Invoke _invokePowerPlatformApi -Times 0
            $result.Changes[0].Status | Should -Be 'WouldChange'
        }
    }

    Context 'A policy that does not exist' {

        BeforeEach {
            Mock _findPowerPlatformBillingPolicy { $null }
            Mock _findPowerPlatformBillingPolicyOfEnvironment { $null }
        }

        It 'should check that no other policy has the environment before it creates the policy' {
            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -EnvironmentId 'env-1' -Domain 'contoso-test' -Environment $environment

            Should -Invoke _findPowerPlatformBillingPolicyOfEnvironment -Times 1 -ParameterFilter { $EnvironmentId -eq 'env-1' }
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should throw, without creating the policy, when another policy has the environment' {
            Mock _findPowerPlatformBillingPolicyOfEnvironment { @{ id = 'policy-2'; name = 'Fabrikam PAYG' } }

            { Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -EnvironmentId 'env-1' -Domain 'contoso-test' -Environment $environment } |
                Should -Throw "The environment 'contoso-test' is linked to the billing policy 'Fabrikam PAYG', not to 'Contoso PAYG'.*"
            Should -Invoke _invokePowerPlatformApi -Times 0
        }

        It "should not check the environment's policy in what-if mode, because the link function reports it" {
            Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -EnvironmentId 'env-1' -Domain 'contoso-test' -Environment $environment -WhatIfMode

            Should -Invoke _findPowerPlatformBillingPolicyOfEnvironment -Times 0
        }

        It 'should not check the environment when it has no ID' {
            Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment

            Should -Invoke _findPowerPlatformBillingPolicyOfEnvironment -Times 0
        }

        It 'should create the policy, enabled, with the settings in the configuration' {
            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings @{ name = ' Contoso PAYG ' }) -Environment $environment

            # The request body's property names are from BillingPolicyPostRequestModel in
            # https://learn.microsoft.com/rest/api/power-platform/licensing/billing-policy/create-billing-policy
            Should -Invoke _invokePowerPlatformApi -Times 1 -ParameterFilter {
                $Method -eq 'POST' -and $Path -eq 'licensing/billingPolicies' -and
                $Body.name -eq 'Contoso PAYG' -and $Body.location -eq 'unitedkingdom' -and $Body.status -eq 'Enabled' -and
                $Body.billingInstrument.subscriptionId -eq $subscriptionId -and $Body.billingInstrument.resourceGroup -eq 'contoso-billing'
            }
            $result.Id | Should -Be 'policy-new'
            $result.Name | Should -Be 'Contoso PAYG'
            $result.Exists | Should -BeTrue
            $result.Changes | Should -HaveCount 1
            $result.Changes[0].Action | Should -Be 'Create'
            $result.Changes[0].Description | Should -Be "location 'unitedkingdom', subscription '$subscriptionId', resource group 'contoso-billing'"
            $result.Changes[0].Status | Should -Be 'Changed'
        }

        It 'should report the policy that it would create in what-if mode, without creating it' {
            $result = Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment -WhatIfMode

            Should -Invoke _invokePowerPlatformApi -Times 0
            $result.Id | Should -BeNullOrEmpty
            $result.Name | Should -Be 'Contoso PAYG'
            $result.Exists | Should -BeFalse
            $result.Changes[0].Status | Should -Be 'WouldChange'
        }

        It 'should throw when the API does not return the new policy ID, because <description>' -ForEach @(
            @{ Description = 'there is no body'; Response = $null }
            @{ Description = 'the body has no ID'; Response = @{ name = 'Contoso PAYG' } }
        ) {
            Mock _invokePowerPlatformApi { $Response }

            { Assert-PowerPlatformBillingPolicy -BillingPolicy (New-Settings) -Environment $environment } |
                Should -Throw "The Power Platform API created the billing policy 'Contoso PAYG', but didn't return its ID."
        }
    }

    It "should throw when the settings have no '<name>'" -ForEach @(
        @{ Name = 'name' }
        @{ Name = 'location' }
        @{ Name = 'subscriptionId' }
        @{ Name = 'resourceGroup' }
    ) {
        $settings = New-Settings
        $settings[$name] = ' '
        Mock _findPowerPlatformBillingPolicy {}

        { Assert-PowerPlatformBillingPolicy -BillingPolicy $settings -Environment $environment } |
            Should -Throw "'ppBillingPolicy' must have 'name', 'location', 'subscriptionId' and 'resourceGroup'. It has no '$name'."
        Should -Invoke _findPowerPlatformBillingPolicy -Times 0
    }
}
