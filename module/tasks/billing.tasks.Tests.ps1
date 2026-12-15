# <copyright file="billing.tasks.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # Stand-in for the InvokeBuild 'task' command, which records each task's condition, jobs and position
    $script:tasks = @{}
    function Add-TestTask {
        param (
            [Parameter(Position = 0)] [string] $Name,
            [Parameter(Position = 1)] [object[]] $Jobs,
            [scriptblock] $If,
            [string[]] $After,
            [string[]] $Before
        )
        $script:tasks[$Name] = @{ If = $If; Jobs = $Jobs; After = $After; Before = $Before }
    }

    # Stand-in for the InvokeBuild 'property' command, which reads the values that a test puts in $script:environmentVariables
    $script:environmentVariables = @{}
    function Get-TestProperty {
        param ($Name, $Default)
        $script:environmentVariables.ContainsKey($Name) ? $script:environmentVariables[$Name] : $Default
    }

    # InvokeBuild defines 'task' and 'property' as aliases when these tests run as part of a build.
    # Aliases take precedence over functions, so use local aliases to replace them.
    Set-Alias -Name task -Value Add-TestTask -Scope Local
    Set-Alias -Name property -Value Get-TestProperty -Scope Local

    function Write-Build { param ($Color, $Text) }

    # Make other functions available for mocking
    function Assert-PowerPlatformBillingPolicy { param ($BillingPolicy, $EnvironmentId, $Domain, $Environment, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    function Assert-PowerPlatformBillingPolicyLink { param ($BillingPolicyId, $BillingPolicyName, $EnvironmentId, $Domain, $Environment, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    function _findPowerPlatformEnvironment { param ($Domain, [switch] $NumberedCopies) }
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformConfigSchema.ps1')
    . (Join-Path $PSScriptRoot '../functions/_testConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_describeConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_isConfigNumber.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $task = $script:tasks['ensurePowerPlatformBillingPolicy']
    $checkTask = $script:tasks['checkPowerPlatformBillingPolicy']
    $runTask = $script:tasks['runEnsurePowerPlatformBillingPolicy']
    $checkAction = $checkTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $ensureAction = $runTask.Jobs | Where-Object { $_ -is [scriptblock] }

    $subscriptionId = '00000000-0000-0000-0000-000000000001'

    function New-Change {
        param ([string] $Action = 'Create', [string] $Status)
        [pscustomobject]@{ Action = $Action; Target = 'target'; Description = 'description'; Status = $Status }
    }
}

Describe 'Billing properties' {

    BeforeEach {
        $script:environmentVariables = @{}
        Remove-Variable SkipEnsurePowerPlatformBillingPolicy -ErrorAction Ignore
    }

    It 'should check the billing policy by default' {
        . (Join-Path $PSScriptRoot 'billing.properties.ps1')

        $SkipEnsurePowerPlatformBillingPolicy | Should -BeFalse
    }

    It 'should read the property from its environment variable' {
        $script:environmentVariables = @{ ZF_DEPLOY_PP_SKIP_ENSURE_BILLING_POLICY = 'true' }

        . (Join-Path $PSScriptRoot 'billing.properties.ps1')

        $SkipEnsurePowerPlatformBillingPolicy | Should -BeTrue
    }
}

Describe 'ensurePowerPlatformBillingPolicy' {

    BeforeEach {
        $script:DeploymentConfig = @{
            azureSubscriptionId = $subscriptionId
            ppEnvironment = @{ domain = 'contoso-test'; type = 'Sandbox' }
            ppBillingPolicy = @{ name = 'Contoso PAYG'; location = 'unitedkingdom'; resourceGroup = 'contoso-billing' }
        }
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = 'env-1'; Url = 'https://contoso-test.crm11.dynamics.com'; Exists = $true }
        $PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
        $PowerPlatformWhatIf = $false
        $PowerPlatformAllowDestructive = $false
        Mock Write-Build {}
        Mock Assert-PowerPlatformBillingPolicy { [pscustomobject]@{ Id = 'policy-1'; Name = 'Contoso PAYG'; Exists = $true; Changes = @() } }
        Mock Assert-PowerPlatformBillingPolicyLink { [pscustomobject]@{ Changes = @() } }
        Mock _findPowerPlatformEnvironment { @{ id = 'env-found'; domainName = 'contoso-test' } }
    }

    Context 'Task definition' {

        It 'should run after ProvisionCore, reading the configuration and checking the settings first' {
            $task.After | Should -Be 'ProvisionCore'
            $task.Jobs | Should -Be @('readConfiguration', 'checkPowerPlatformBillingPolicy', 'runEnsurePowerPlatformBillingPolicy')
        }

        It 'should run unless SkipEnsurePowerPlatformBillingPolicy is true' {
            $SkipEnsurePowerPlatformBillingPolicy = $false
            & $task.If | Should -BeTrue
            & $checkTask.If | Should -BeTrue

            $SkipEnsurePowerPlatformBillingPolicy = $true
            & $task.If | Should -BeFalse
            & $checkTask.If | Should -BeFalse
        }

        It 'should check the settings in the Init stage, after reading the configuration and before connectAzure signs in' {
            $checkTask.After | Should -Be 'InitCore'
            $checkTask.Before | Should -Be 'connectAzure'
            $checkTask.Jobs.Count | Should -Be 2
            $checkTask.Jobs[0] | Should -Be 'readConfiguration'
        }

        It 'should sign in, and make sure that the environment exists, before it links the environment' {
            $runTask.After | Should -BeNullOrEmpty
            $runTask.Jobs.Count | Should -Be 5
            $runTask.Jobs[0..3] | Should -Be @('initPowerPlatformSafety', 'connectAzure', 'ensurePowerPlatformEnvironment', 'resolvePowerPlatformEnvironment')
        }

        It 'should run only when the configuration has ppBillingPolicy' {
            & $checkAction
            & $runTask.If | Should -BeTrue

            $script:DeploymentConfig.Remove('ppBillingPolicy')
            & $checkAction
            & $runTask.If | Should -BeFalse

            $script:DeploymentConfig = $null
            & $checkAction
            & $runTask.If | Should -BeFalse
        }
    }

    Context 'Checking the settings' {

        It 'should put the settings in their normal form, with the subscription from azureSubscriptionId' {
            $script:DeploymentConfig.ppBillingPolicy.name = ' Contoso PAYG '
            $script:DeploymentConfig.azureSubscriptionId = " $subscriptionId "

            & $checkAction

            $settings = $script:PowerPlatformBillingPolicySettings
            $settings.name | Should -BeExactly 'Contoso PAYG'
            $settings.subscriptionId | Should -Be $subscriptionId
            $settings.resourceGroup | Should -Be 'contoso-billing'
        }

        It "should use ppBillingPolicy.subscriptionId rather than azureSubscriptionId" {
            $script:DeploymentConfig.ppBillingPolicy.subscriptionId = '00000000-0000-0000-0000-000000000002'

            & $checkAction

            $script:PowerPlatformBillingPolicySettings.subscriptionId | Should -Be '00000000-0000-0000-0000-000000000002'
        }

        It 'should throw, listing the problems, when <description>' -ForEach @(
            @{ Description = 'a setting is not valid'; Change = { $script:DeploymentConfig.ppBillingPolicy.location = 'UK South' }; Expected = "*'ppBillingPolicy.location'*" }
            @{ Description = 'a required setting is missing'; Change = { $script:DeploymentConfig.ppBillingPolicy.Remove('resourceGroup') }; Expected = "*'ppBillingPolicy.resourceGroup' is required.*" }
            @{ Description = 'azureSubscriptionId is not a subscription ID'; Change = { $script:DeploymentConfig.azureSubscriptionId = 'contoso' }; Expected = "*'azureSubscriptionId'*" }
            @{ Description = 'there is no subscription ID'; Change = { $script:DeploymentConfig.Remove('azureSubscriptionId') }; Expected = "*'ppBillingPolicy.subscriptionId' is required, because the configuration has no 'azureSubscriptionId'.*" }
            @{ Description = 'there is no ppEnvironment'; Change = { $script:DeploymentConfig.Remove('ppEnvironment') }; Expected = "*'ppBillingPolicy' needs 'ppEnvironment.domain', to find the environment to link to the policy.*" }
            @{ Description = 'ppEnvironment has no domain'; Change = { $script:DeploymentConfig.ppEnvironment.domain = ' ' }; Expected = "*'ppBillingPolicy' needs 'ppEnvironment.domain'*" }
            @{ Description = 'the environment is a developer environment'; Change = { $script:DeploymentConfig.ppEnvironment.type = 'Developer ' }; Expected = "*'ppBillingPolicy' can't be used with a 'Developer' environment. Only production and sandbox environments can use pay-as-you-go billing.*" }
        ) {
            . $change

            $thrown = { & $checkAction } | Should -Throw -PassThru
            $thrown.Exception.Message | Should -BeLike "The 'ppBillingPolicy' settings have problems:*"
            $thrown.Exception.Message | Should -BeLike $expected
            $script:PowerPlatformBillingPolicySettings | Should -BeNullOrEmpty
        }

        It 'should accept a production environment' {
            $script:DeploymentConfig.ppEnvironment.type = 'Production'

            & $checkAction

            $script:PowerPlatformBillingPolicySettings | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Making sure of the policy and the link' {

        BeforeEach {
            & $checkAction
        }

        It 'should pass the settings and safeguards to both functions' {
            $PowerPlatformWhatIf = $true
            $PowerPlatformAllowDestructive = $true

            & $ensureAction

            Should -Invoke Assert-PowerPlatformBillingPolicy -Times 1 -ParameterFilter {
                $BillingPolicy.name -eq 'Contoso PAYG' -and $BillingPolicy.subscriptionId -eq $subscriptionId -and $EnvironmentId -eq 'env-1' -and $Domain -eq 'contoso-test' -and $Environment.domain -eq 'contoso-test' -and $AllowDestructive -and $WhatIfMode
            }
            Should -Invoke Assert-PowerPlatformBillingPolicyLink -Times 1 -ParameterFilter {
                $BillingPolicyId -eq 'policy-1' -and $BillingPolicyName -eq 'Contoso PAYG' -and $EnvironmentId -eq 'env-1' -and $Domain -eq 'contoso-test' -and $Environment.domain -eq 'contoso-test' -and $AllowDestructive -and $WhatIfMode
            }
            Should -Invoke _findPowerPlatformEnvironment -Times 0
        }

        It 'should report a policy that it found and an environment that is already linked' {
            & $ensureAction

            $PowerPlatformChanges.Count | Should -Be 0
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Found the billing policy 'Contoso PAYG'" }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "The environment 'contoso-test' is linked to the billing policy 'Contoso PAYG'" }
        }

        It 'should add the changes to the list, and report a new policy and link' {
            Mock Assert-PowerPlatformBillingPolicy { [pscustomobject]@{ Id = 'policy-1'; Name = 'Contoso PAYG'; Exists = $true; Changes = @(New-Change -Status Changed) } }
            Mock Assert-PowerPlatformBillingPolicyLink { [pscustomobject]@{ Changes = @(New-Change -Status Changed) } }

            & $ensureAction

            $PowerPlatformChanges.Count | Should -Be 2
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Created the billing policy 'Contoso PAYG'" }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Linked the environment 'contoso-test' to the billing policy 'Contoso PAYG'" }
        }

        It 'should say that a real run would stop at a policy whose settings differ, rather than that it found the policy' {
            Mock Assert-PowerPlatformBillingPolicy { [pscustomobject]@{ Id = 'policy-1'; Name = 'Contoso PAYG'; Exists = $true; Changes = @(New-Change -Action Update -Status WouldStop) } }

            & $ensureAction

            $PowerPlatformChanges.Count | Should -Be 1
            Should -Invoke Write-Build -Times 0 -ParameterFilter { $Text -like 'Found the billing policy*' }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "What-if: a real run would stop at the billing policy 'Contoso PAYG', because its settings differ from the configuration" }
        }

        It 'should report each update to the policy, <status>' -ForEach @(
            @{ Status = 'Changed'; Expected = "Updated the billing policy 'Contoso PAYG': description" }
            @{ Status = 'WouldChange'; Expected = "What-if: would update the billing policy 'Contoso PAYG': description" }
        ) {
            Mock Assert-PowerPlatformBillingPolicy { [pscustomobject]@{ Id = 'policy-1'; Name = 'Contoso PAYG'; Exists = $true; Changes = @(New-Change -Action Update -Status $Status) } }

            & $ensureAction

            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Found the billing policy 'Contoso PAYG'" }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq $Expected }
        }

        It 'should report what it would do in what-if mode, when the policy and the environment would be created' {
            $PowerPlatformWhatIf = $true
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }
            Mock Assert-PowerPlatformBillingPolicy { [pscustomobject]@{ Id = $null; Name = 'Contoso PAYG'; Exists = $false; Changes = @(New-Change -Status WouldChange) } }
            Mock Assert-PowerPlatformBillingPolicyLink { [pscustomobject]@{ Changes = @(New-Change -Status WouldChange) } }

            & $ensureAction

            $PowerPlatformChanges.Count | Should -Be 2
            Should -Invoke _findPowerPlatformEnvironment -Times 0
            Should -Invoke Assert-PowerPlatformBillingPolicyLink -Times 1 -ParameterFilter { !$BillingPolicyId -and !$EnvironmentId }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: would create the billing policy 'Contoso PAYG'" }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: would link the environment 'contoso-test' to the billing policy 'Contoso PAYG'" }
        }

        It "should look the environment's ID up when the URL came from the configuration" {
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = 'https://contoso-test.crm11.dynamics.com'; Exists = $true }

            & $ensureAction

            Should -Invoke _findPowerPlatformEnvironment -Times 1 -ParameterFilter { $Domain -eq 'contoso-test' }
            Should -Invoke Assert-PowerPlatformBillingPolicy -Times 1 -ParameterFilter { $EnvironmentId -eq 'env-found' }
            Should -Invoke Assert-PowerPlatformBillingPolicyLink -Times 1 -ParameterFilter { $EnvironmentId -eq 'env-found' }
            $script:PowerPlatformEnvironment.Id | Should -Be 'env-found'
        }

        It "should throw when it can't find the environment's ID" {
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = 'https://contoso-test.crm11.dynamics.com'; Exists = $true }
            Mock _findPowerPlatformEnvironment { $null }

            { & $ensureAction } | Should -Throw "There's no environment with the domain 'contoso-test' that the deployment can see, so it can't link the environment to the billing policy 'Contoso PAYG'. Check that the deployment's identity can see the environment."
            Should -Invoke Assert-PowerPlatformBillingPolicy -Times 0
            Should -Invoke Assert-PowerPlatformBillingPolicyLink -Times 0
        }
    }
}
