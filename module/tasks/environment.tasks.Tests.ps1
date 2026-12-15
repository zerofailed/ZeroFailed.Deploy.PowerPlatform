# <copyright file="environment.tasks.Tests.ps1" company="Endjin Limited">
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
    function Assert-PowerPlatformEnvironment { param ($Environment, $TimeoutMinutes, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    function _findPowerPlatformEnvironment { param ($Domain, [switch] $NumberedCopies) }
    function Assert-PowerPlatformManagedEnvironment { param ($Environment, [switch] $NewEnvironment, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    function Assert-DataverseAuditSettings { param ($EnvironmentUrl, $Environment, [switch] $NewEnvironment, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    . (Join-Path $PSScriptRoot '../functions/_writePowerPlatformEnvironmentChanges.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformEnvironmentUrl.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformConfigSchema.ps1')
    . (Join-Path $PSScriptRoot '../functions/_testConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_describeConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_isConfigNumber.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $task = $script:tasks['ensurePowerPlatformEnvironment']
    $checkTask = $script:tasks['checkPowerPlatformEnvironment']
    $runTask = $script:tasks['runEnsurePowerPlatformEnvironment']
    $resolveTask = $script:tasks['resolvePowerPlatformEnvironment']
    $checkAction = $checkTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $ensureAction = $runTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $resolveAction = $resolveTask.Jobs | Where-Object { $_ -is [scriptblock] }

    function New-Change {
        param ([string] $Action = 'Create', [string] $Description = 'environment', [string] $Status)
        [pscustomobject]@{ Action = $Action; Target = "environment 'contoso-test'"; Description = $Description; Status = $Status }
    }
}

Describe 'Environment properties' {

    BeforeEach {
        $script:environmentVariables = @{}
        Remove-Variable SkipEnsurePowerPlatformEnvironment, PowerPlatformEnvironmentTimeoutMinutes, SkipEnsurePowerPlatformManagedEnvironment, SkipEnsureDataverseAuditSettings -ErrorAction Ignore
    }

    It 'should check the environment, and wait up to 60 minutes for a new one, by default' {
        . (Join-Path $PSScriptRoot 'environment.properties.ps1')

        $SkipEnsurePowerPlatformEnvironment | Should -BeFalse
        $PowerPlatformEnvironmentTimeoutMinutes | Should -Be 60
        $SkipEnsurePowerPlatformManagedEnvironment | Should -BeFalse
        $SkipEnsureDataverseAuditSettings | Should -BeFalse
    }

    It 'should read the properties from their environment variables' {
        $script:environmentVariables = @{
            ZF_DEPLOY_PP_SKIP_ENSURE_ENVIRONMENT = 'true'
            ZF_DEPLOY_PP_ENVIRONMENT_TIMEOUT_MINUTES = '90'
            ZF_DEPLOY_PP_SKIP_ENSURE_MANAGED_ENVIRONMENT = 'yes'
            ZF_DEPLOY_PP_SKIP_ENSURE_AUDIT_SETTINGS = '1'
        }

        . (Join-Path $PSScriptRoot 'environment.properties.ps1')

        $SkipEnsurePowerPlatformEnvironment | Should -BeTrue
        $PowerPlatformEnvironmentTimeoutMinutes | Should -Be '90'
        $SkipEnsurePowerPlatformManagedEnvironment | Should -BeTrue
        $SkipEnsureDataverseAuditSettings | Should -BeTrue
    }
}

Describe 'ensurePowerPlatformEnvironment' {

    BeforeEach {
        $script:DeploymentConfig = @{ ppEnvironment = @{ domain = 'contoso-test'; displayName = 'Contoso Test'; type = 'Sandbox'; region = 'unitedkingdom'; language = 1033; currency = 'GBP' } }
        $script:PowerPlatformEnvironment = $null
        $PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
        $PowerPlatformEnvironmentTimeoutMinutes = 60
        $PowerPlatformWhatIf = $false
        $PowerPlatformAllowDestructive = $false
        Mock Write-Build {}
        # 'checkPowerPlatformEnvironment' runs in the Init stage, before 'runEnsurePowerPlatformEnvironment'
        & $checkAction
        Mock Assert-PowerPlatformEnvironment {
            [pscustomobject]@{ Id = 'env-1'; Url = 'https://contoso-test.crm11.dynamics.com'; DisplayName = 'Contoso Test'; Exists = $true; Changes = @() }
        }
    }

    Context 'Task definition' {

        It 'should run after ProvisionCore, reading the configuration and checking the properties first' {
            $task.After | Should -Be 'ProvisionCore'
            $task.Jobs | Should -Be @('readConfiguration', 'checkPowerPlatformEnvironment', 'runEnsurePowerPlatformEnvironment')
        }

        It 'should check the settings in the Init stage, after reading the configuration and before connectAzure signs in' {
            $checkTask.After | Should -Be 'InitCore'
            $checkTask.Before | Should -Be 'connectAzure'
            $checkTask.Jobs.Count | Should -Be 2
            $checkTask.Jobs[0] | Should -Be 'readConfiguration'
        }

        It 'should check the settings unless all the tasks that use them are skipped, when <description>' -ForEach @(
            @{ Description = 'none is skipped'; Environment = $false; Managed = $false; Audit = $false; Expected = $true }
            @{ Description = 'only the environment task runs'; Environment = $false; Managed = $true; Audit = $true; Expected = $true }
            @{ Description = 'only the Managed Environment task runs'; Environment = $true; Managed = $false; Audit = $true; Expected = $true }
            @{ Description = 'only the audit task runs'; Environment = $true; Managed = $true; Audit = $false; Expected = $true }
            @{ Description = 'all are skipped'; Environment = $true; Managed = $true; Audit = $true; Expected = $false }
        ) {
            $SkipEnsurePowerPlatformEnvironment = $environment
            $SkipEnsurePowerPlatformManagedEnvironment = $managed
            $SkipEnsureDataverseAuditSettings = $audit

            [bool] (& $checkTask.If) | Should -Be $expected
        }

        It "should not check the timeout when 'ensurePowerPlatformEnvironment' is skipped" {
            $SkipEnsurePowerPlatformEnvironment = $true
            $PowerPlatformEnvironmentTimeoutMinutes = 'sixty'

            & $checkAction

            $script:PowerPlatformEnvironmentSettings.Environment.domain | Should -Be 'contoso-test'
        }

        It 'should run unless SkipEnsurePowerPlatformEnvironment is true' {
            $SkipEnsurePowerPlatformEnvironment = $false
            & $task.If | Should -BeTrue

            $SkipEnsurePowerPlatformEnvironment = $true
            & $task.If | Should -BeFalse
        }

        It 'should set up the safeguards, and sign in to Azure and pac, before it checks the environment' {
            $runTask.After | Should -BeNullOrEmpty
            $runTask.Jobs.Count | Should -Be 4
            $runTask.Jobs[0..2] | Should -Be @('initPowerPlatformSafety', 'connectAzure', 'connectPowerPlatform')
        }

        It 'should check the environment only when the configuration has ppEnvironment' {
            & $runTask.If | Should -BeTrue

            $script:DeploymentConfig = @{}
            & $checkAction
            & $runTask.If | Should -BeFalse

            $script:DeploymentConfig = $null
            & $checkAction
            & $runTask.If | Should -BeFalse
        }

        It 'should not check the timeout when the configuration has no ppEnvironment' {
            $script:DeploymentConfig = @{}
            $PowerPlatformEnvironmentTimeoutMinutes = 'sixty'

            & $checkAction

            $script:PowerPlatformEnvironmentSettings | Should -BeNullOrEmpty
        }
    }

    Context 'Checking the settings' {

        It 'should put the ppEnvironment settings in their normal form, for a run that skips validatePowerPlatformConfig' {
            $script:DeploymentConfig.ppEnvironment.domain = ' contoso-test '
            $script:DeploymentConfig.ppEnvironment.type = 'Sandbox '
            $script:DeploymentConfig.ppEnvironment.language = '1033'

            & $checkAction

            $settings = $script:PowerPlatformEnvironmentSettings.Environment
            $settings.domain | Should -BeExactly 'contoso-test'
            $settings.type | Should -BeExactly 'Sandbox'
            $settings.language | Should -Be 1033
            $settings.adoptExisting | Should -BeFalse
        }

        It 'should throw, listing each problem, when the ppEnvironment settings are not valid' {
            $script:DeploymentConfig.ppEnvironment.type = 'Sandbx'
            $script:DeploymentConfig.ppEnvironment.Remove('currency')

            $thrown = { & $checkAction } | Should -Throw -PassThru
            $thrown.Exception.Message | Should -BeLike "The 'ppEnvironment' settings have problems:*ppEnvironment.type*"
            $script:PowerPlatformEnvironmentSettings | Should -BeNullOrEmpty
        }
    }

    Context 'Checking the environment' {

        It 'should pass the environment, timeout and safeguards to Assert-PowerPlatformEnvironment' {
            $PowerPlatformEnvironmentTimeoutMinutes = ' 90 '
            & $checkAction
            $PowerPlatformWhatIf = $true
            $PowerPlatformAllowDestructive = $true

            & $ensureAction

            Should -Invoke Assert-PowerPlatformEnvironment -Times 1 -ParameterFilter {
                $Environment.domain -eq 'contoso-test' -and $TimeoutMinutes -eq 90 -and $AllowDestructive -and $WhatIfMode
            }
        }

        It 'should not allow destructive changes, or use what-if mode, when the properties are false' {
            & $ensureAction

            Should -Invoke Assert-PowerPlatformEnvironment -Times 1 -ParameterFilter { !$AllowDestructive -and !$WhatIfMode }
        }

        It "should throw when the timeout is '<value>'" -ForEach @(
            @{ Value = '0' }
            @{ Value = '1441' }
            @{ Value = '1.5' }
            @{ Value = 'sixty' }
            @{ Value = '' }
        ) {
            $PowerPlatformEnvironmentTimeoutMinutes = $value

            { & $checkAction } | Should -Throw "'PowerPlatformEnvironmentTimeoutMinutes' is '$value'. It must be a whole number of minutes, from 1 to 1440."
        }

        It 'should accept a timeout of <value> minutes' -ForEach @(
            @{ Value = 1 }
            @{ Value = '1440' }
        ) {
            $PowerPlatformEnvironmentTimeoutMinutes = $value

            & $checkAction

            $script:PowerPlatformEnvironmentSettings.TimeoutMinutes | Should -Be ([int] $value)
        }

        It 'should record the domain without spaces at either end' {
            $script:DeploymentConfig.ppEnvironment.domain = ' contoso-test '
            & $checkAction

            & $ensureAction

            $script:PowerPlatformEnvironment.Domain | Should -Be 'contoso-test'
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -like "Found the environment 'contoso-test',*" }
        }

        It 'should record the environment that it found, for the tasks that work in it' {
            & $ensureAction

            $script:PowerPlatformEnvironment.Domain | Should -Be 'contoso-test'
            $script:PowerPlatformEnvironment.Id | Should -Be 'env-1'
            $script:PowerPlatformEnvironment.Url | Should -Be 'https://contoso-test.crm11.dynamics.com'
            $script:PowerPlatformEnvironment.Exists | Should -BeTrue
            $PowerPlatformChanges.Count | Should -Be 0
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Found the environment 'contoso-test', at https://contoso-test.crm11.dynamics.com" }
        }

        It 'should add the change to the list, and report the new environment, when it creates the environment' {
            Mock Assert-PowerPlatformEnvironment {
                [pscustomobject]@{ Id = 'env-1'; Url = 'https://contoso-test.crm11.dynamics.com'; DisplayName = 'Contoso Test'; Exists = $true; Changes = @(New-Change -Status Changed) }
            }

            & $ensureAction

            $PowerPlatformChanges.Count | Should -Be 1
            $PowerPlatformChanges[0].Status | Should -Be 'Changed'
            $script:PowerPlatformEnvironment.Exists | Should -BeTrue
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Created the environment 'contoso-test', at https://contoso-test.crm11.dynamics.com" }
        }

        It 'should record that the environment does not exist yet, in what-if mode' {
            Mock Assert-PowerPlatformEnvironment {
                [pscustomobject]@{ Id = $null; Url = $null; DisplayName = 'Contoso Test'; Exists = $false; Changes = @(New-Change -Status WouldChange) }
            }

            & $ensureAction

            $PowerPlatformChanges.Count | Should -Be 1
            $PowerPlatformChanges[0].Status | Should -Be 'WouldChange'
            $script:PowerPlatformEnvironment.Exists | Should -BeFalse
            $script:PowerPlatformEnvironment.Url | Should -BeNullOrEmpty
            $script:PowerPlatformEnvironment.Domain | Should -Be 'contoso-test'
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: would create the environment 'contoso-test'" }
        }

        It "should warn about each difference that it left unchanged, but not repeat the function's warnings about the differences that would stop a real run" {
            Mock Assert-PowerPlatformEnvironment {
                [pscustomobject]@{
                    Id = 'env-1'; Url = 'https://contoso-test.crm11.dynamics.com'; DisplayName = 'Contoso'; Exists = $true
                    Changes = @(
                        (New-Change -Action Update -Description "display name 'Contoso' to 'Contoso Test', which the deployment can't change" -Status NotChanged)
                        (New-Change -Action Update -Description "type 'Production' to 'Sandbox'" -Status WouldStop)
                    )
                }
            }

            & $ensureAction

            $PowerPlatformChanges.Count | Should -Be 2
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Yellow' -and $Text -eq "Left the environment 'contoso-test' unchanged: would update its display name 'Contoso' to 'Contoso Test', which the deployment can't change" }
            Should -Invoke Write-Build -Times 0 -ParameterFilter { $Text -like "*type 'Production'*" }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -like 'Found the environment*' }
        }
    }
}

Describe 'resolvePowerPlatformEnvironment' {

    BeforeEach {
        $script:DeploymentConfig = @{ ppEnvironment = @{ domain = 'contoso-test'; url = 'https://contoso-test.crm11.dynamics.com/' } }
        $script:PowerPlatformEnvironment = $null
        Mock Write-Build {}
        Mock _findPowerPlatformEnvironment {
            @{ id = 'env-1'; domainName = 'contoso-test'; url = 'https://contoso-test.crm11.dynamics.com/' }
        }
    }

    It 'should read the configuration, and sign in to Azure, but not run in a stage of its own' {
        $resolveTask.After | Should -BeNullOrEmpty
        $resolveTask.Before | Should -BeNullOrEmpty
        $resolveTask.If | Should -BeNullOrEmpty
        $resolveTask.Jobs.Count | Should -Be 3
        $resolveTask.Jobs[0..1] | Should -Be @('readConfiguration', 'connectAzure')
    }

    It "should use the result of 'ensurePowerPlatformEnvironment' when that task has run" {
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }

        & $resolveAction

        $script:PowerPlatformEnvironment.Exists | Should -BeFalse
        Should -Invoke _findPowerPlatformEnvironment -Times 0
        Should -Invoke Write-Build -Times 0
    }

    It 'should use the URL in the configuration, without looking the environment up' {
        & $resolveAction

        $script:PowerPlatformEnvironment.Domain | Should -Be 'contoso-test'
        $script:PowerPlatformEnvironment.Id | Should -BeNullOrEmpty
        $script:PowerPlatformEnvironment.Url | Should -Be 'https://contoso-test.crm11.dynamics.com'
        $script:PowerPlatformEnvironment.Exists | Should -BeTrue
        Should -Invoke _findPowerPlatformEnvironment -Times 0
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Using the environment 'contoso-test', at https://contoso-test.crm11.dynamics.com" }
    }

    It 'should throw when the URL in the configuration is not valid' {
        $script:DeploymentConfig.ppEnvironment.url = 'http://contoso-test.crm11.dynamics.com'

        { & $resolveAction } | Should -Throw "'ppEnvironment.url' is 'http://contoso-test.crm11.dynamics.com'. It must be *"
        $script:PowerPlatformEnvironment | Should -BeNullOrEmpty
    }

    It 'should look the environment up from its domain when the configuration has no URL' {
        $script:DeploymentConfig.ppEnvironment.Remove('url')
        $script:DeploymentConfig.ppEnvironment.domain = ' contoso-test '

        & $resolveAction

        Should -Invoke _findPowerPlatformEnvironment -Times 1 -ParameterFilter { $Domain -eq 'contoso-test' -and !$NumberedCopies }
        $script:PowerPlatformEnvironment.Domain | Should -Be 'contoso-test'
        $script:PowerPlatformEnvironment.Id | Should -Be 'env-1'
        $script:PowerPlatformEnvironment.Url | Should -Be 'https://contoso-test.crm11.dynamics.com'
        $script:PowerPlatformEnvironment.Exists | Should -BeTrue
    }

    It 'should throw when there is no environment with the domain' {
        $script:DeploymentConfig.ppEnvironment.Remove('url')
        Mock _findPowerPlatformEnvironment { $null }

        { & $resolveAction } | Should -Throw "There's no environment with the domain 'contoso-test' that the deployment can see. The 'ensurePowerPlatformEnvironment' task creates it, in the Provision stage."
        $script:PowerPlatformEnvironment | Should -BeNullOrEmpty
    }

    It 'should throw when the environment has no Dataverse database' {
        $script:DeploymentConfig.ppEnvironment.Remove('url')
        Mock _findPowerPlatformEnvironment { @{ id = 'env-1'; domainName = 'contoso-test'; url = $null } }

        { & $resolveAction } | Should -Throw "The environment 'contoso-test' has no Dataverse database, so the deployment can't use it."
        $script:PowerPlatformEnvironment | Should -BeNullOrEmpty
    }

    It 'should throw when the configuration has no domain, because <description>' -ForEach @(
        @{ Description = 'there is no configuration'; Config = $null }
        @{ Description = 'there is no ppEnvironment'; Config = @{} }
        @{ Description = 'the domain is missing'; Config = @{ ppEnvironment = @{ url = 'https://contoso-test.crm11.dynamics.com' } } }
        @{ Description = 'the domain is blank'; Config = @{ ppEnvironment = @{ domain = '  ' } } }
    ) {
        $script:DeploymentConfig = $config

        { & $resolveAction } | Should -Throw "The deployment needs 'ppEnvironment.domain' in the environment's configuration, to find the environment."
        Should -Invoke _findPowerPlatformEnvironment -Times 0
    }
}

Describe 'ensurePowerPlatformManagedEnvironment and ensureDataverseAuditSettings' {

    BeforeEach {
        $script:DeploymentConfig = @{ ppEnvironment = @{ domain = 'contoso-test'; displayName = 'Contoso Test'; type = 'Sandbox'; region = 'unitedkingdom'; language = 1033; currency = 'GBP'; managed = $true; auditEnabled = $false } }
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = 'env-1'; Url = 'https://contoso-test.crm11.dynamics.com'; Exists = $true }
        $PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
        $PowerPlatformEnvironmentTimeoutMinutes = 60
        $PowerPlatformWhatIf = $false
        $PowerPlatformAllowDestructive = $false
        Mock Write-Build {}
        Mock Assert-PowerPlatformManagedEnvironment { [pscustomobject]@{ Changes = @(New-Change -Action Update -Description 'Managed Environment: off to on' -Status Changed) } }
        Mock Assert-DataverseAuditSettings { [pscustomobject]@{ Changes = @() } }
        & $checkAction
    }

    It 'should define both tasks in the Provision stage, with the Init check first, and a run task for each, <name>' -ForEach @(
        @{ Name = 'ensurePowerPlatformManagedEnvironment'; Run = 'runEnsurePowerPlatformManagedEnvironment'; Skip = 'SkipEnsurePowerPlatformManagedEnvironment' }
        @{ Name = 'ensureDataverseAuditSettings'; Run = 'runEnsureDataverseAuditSettings'; Skip = 'SkipEnsureDataverseAuditSettings' }
    ) {
        $outer = $script:tasks[$name]
        $outer.After | Should -Be 'ProvisionCore'
        $outer.Jobs | Should -Be @('readConfiguration', 'checkPowerPlatformEnvironment', $run)

        Set-Variable -Name $skip -Value $false
        & $outer.If | Should -BeTrue
        Set-Variable -Name $skip -Value $true
        & $outer.If | Should -BeFalse
    }

    It 'should sign pac in for the Managed Environment setting, and make sure that the environment exists first' {
        $script:tasks['runEnsurePowerPlatformManagedEnvironment'].Jobs[0..4] | Should -Be @('initPowerPlatformSafety', 'connectAzure', 'connectPowerPlatform', 'ensurePowerPlatformEnvironment', 'resolvePowerPlatformEnvironment')
    }

    It 'should not sign pac in for the audit settings, but make sure that the environment exists first' {
        $script:tasks['runEnsureDataverseAuditSettings'].Jobs[0..3] | Should -Be @('initPowerPlatformSafety', 'connectAzure', 'ensurePowerPlatformEnvironment', 'resolvePowerPlatformEnvironment')
        $script:tasks['runEnsureDataverseAuditSettings'].Jobs.Count | Should -Be 5
    }

    It 'should run the Managed Environment task only when the configuration sets managed, <description>' -ForEach @(
        @{ Description = 'true'; Managed = $true; Expected = $true }
        @{ Description = 'false'; Managed = $false; Expected = $true }
        @{ Description = 'not set'; Managed = $null; Expected = $false }
    ) {
        $script:DeploymentConfig.ppEnvironment.managed = $managed
        & $checkAction

        [bool] (& $script:tasks['runEnsurePowerPlatformManagedEnvironment'].If) | Should -Be $expected
    }

    It 'should run the audit task only when the configuration sets an audit setting, <description>' -ForEach @(
        @{ Description = 'auditing off'; Settings = @{ auditEnabled = $false }; Expected = $true }
        @{ Description = 'only the retention'; Settings = @{ auditEnabled = $null; auditRetentionDays = -1 }; Expected = $true }
        @{ Description = 'only user access logging off'; Settings = @{ auditEnabled = $null; auditUserAccess = $false }; Expected = $true }
        @{ Description = 'none'; Settings = @{ auditEnabled = $null }; Expected = $false }
    ) {
        foreach ($key in $settings.Keys) { $script:DeploymentConfig.ppEnvironment[$key] = $settings[$key] }
        & $checkAction

        [bool] (& $script:tasks['runEnsureDataverseAuditSettings'].If) | Should -Be $expected
    }

    It 'should not run either task when there is no ppEnvironment' {
        $script:DeploymentConfig = @{}
        & $checkAction

        [bool] (& $script:tasks['runEnsurePowerPlatformManagedEnvironment'].If) | Should -BeFalse
        [bool] (& $script:tasks['runEnsureDataverseAuditSettings'].If) | Should -BeFalse
    }

    It 'should pass the normal-form settings and safeguards to Assert-PowerPlatformManagedEnvironment, and add its changes' {
        $script:DeploymentConfig.ppEnvironment.managed = 'yes'
        & $checkAction
        $PowerPlatformWhatIf = $true
        $PowerPlatformAllowDestructive = $true

        & ($script:tasks['runEnsurePowerPlatformManagedEnvironment'].Jobs | Where-Object { $_ -is [scriptblock] })

        Should -Invoke Assert-PowerPlatformManagedEnvironment -Times 1 -ParameterFilter { $Environment.managed -eq $true -and $Environment.managed -is [bool] -and !$NewEnvironment -and $AllowDestructive -and $WhatIfMode }
        $PowerPlatformChanges.Count | Should -Be 1
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Updated the Managed Environment setting of the environment 'contoso-test': Managed Environment: off to on" }
    }

    It 'should pass the URL and settings to Assert-DataverseAuditSettings, and report when the environment already has them' {
        & ($script:tasks['runEnsureDataverseAuditSettings'].Jobs | Where-Object { $_ -is [scriptblock] })

        Should -Invoke Assert-DataverseAuditSettings -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq 'https://contoso-test.crm11.dynamics.com' -and $Environment.auditEnabled -eq $false -and !$NewEnvironment -and !$AllowDestructive -and !$WhatIfMode
        }
        $PowerPlatformChanges.Count | Should -Be 0
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "The environment 'contoso-test' already has the audit settings in the configuration" }
    }

    It 'should tell both functions when the environment would be created in what-if mode' {
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }

        & ($script:tasks['runEnsurePowerPlatformManagedEnvironment'].Jobs | Where-Object { $_ -is [scriptblock] })
        & ($script:tasks['runEnsureDataverseAuditSettings'].Jobs | Where-Object { $_ -is [scriptblock] })

        Should -Invoke Assert-PowerPlatformManagedEnvironment -Times 1 -ParameterFilter { $NewEnvironment }
        Should -Invoke Assert-DataverseAuditSettings -Times 1 -ParameterFilter { $NewEnvironment -and !$EnvironmentUrl }
    }
}
