# <copyright file="safety.tasks.Tests.ps1" company="Endjin Limited">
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
    function Register-OnExitAction { param ([scriptblock] $Action) }
    . (Join-Path $PSScriptRoot '../functions/_newPowerPlatformChange.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformEnvironmentSafety.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformChangeSummary.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $task = $script:tasks['initPowerPlatformSafety']
    $taskAction = $task.Jobs | Where-Object { $_ -is [scriptblock] }
}

Describe 'Safety properties' {

    BeforeEach {
        $script:environmentVariables = @{}
        Remove-Variable PowerPlatformWhatIf, PowerPlatformAllowDestructive -ErrorAction Ignore
    }

    It 'should default both properties to false' {
        . (Join-Path $PSScriptRoot 'safety.properties.ps1')

        $PowerPlatformWhatIf | Should -BeFalse
        $PowerPlatformAllowDestructive | Should -BeFalse
    }

    It 'should start an empty list of changes, so that a task can add to it even when Init did not run' {
        . (Join-Path $PSScriptRoot 'safety.properties.ps1')

        , $PowerPlatformChanges | Should -BeOfType [System.Collections.Generic.List[object]]
        $PowerPlatformChanges.Count | Should -Be 0
    }

    It 'should read both properties from their environment variables' {
        $script:environmentVariables = @{ ZF_DEPLOY_PP_WHAT_IF = 'true'; ZF_DEPLOY_PP_ALLOW_DESTRUCTIVE = '1' }

        . (Join-Path $PSScriptRoot 'safety.properties.ps1')

        $PowerPlatformWhatIf | Should -BeTrue
        $PowerPlatformAllowDestructive | Should -BeTrue
    }

    It "should turn what-if mode on when the deployment script's switch is <switch> and the environment variable is '<variable>'" -ForEach @(
        @{ Switch = $true; Variable = ''; Expected = $true }
        @{ Switch = $true; Variable = 'false'; Expected = $true }
        @{ Switch = $false; Variable = 'yes'; Expected = $true }
        @{ Switch = $false; Variable = ''; Expected = $false }
    ) {
        $PowerPlatformWhatIf = [switch]$Switch
        $script:environmentVariables = @{ ZF_DEPLOY_PP_WHAT_IF = $Variable }

        . (Join-Path $PSScriptRoot 'safety.properties.ps1')

        $PowerPlatformWhatIf | Should -Be $Expected
        $PowerPlatformWhatIf | Should -BeOfType [bool]
    }

    It 'should reject an environment variable that is not true or false' {
        $script:environmentVariables = @{ ZF_DEPLOY_PP_ALLOW_DESTRUCTIVE = 'maybe' }

        { . (Join-Path $PSScriptRoot 'safety.properties.ps1') } | Should -Throw "*'ZF_DEPLOY_PP_ALLOW_DESTRUCTIVE' is 'maybe'*"
    }
}

Describe 'initPowerPlatformSafety' {

    BeforeEach {
        Mock Write-Build {}
        Mock Write-Warning {}
        Mock Register-OnExitAction {}
        $PowerPlatformWhatIf = $false
        $PowerPlatformAllowDestructive = $false
        $script:DeploymentConfig = @{ ppEnvironment = @{ isProduction = $false; adoptExisting = $false } }
        $script:PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
    }

    Context 'Task position' {
        It 'should run in the Init stage, after validatePowerPlatformConfig, with no condition' {
            $task.After | Should -Be @('InitCore')
            $task.Jobs[0] | Should -Be 'validatePowerPlatformConfig'
            $task.If | Should -BeNullOrEmpty
        }
    }

    Context 'Running the task' {
        It 'should say nothing about the safeguards when none applies' {
            & $taskAction

            Should -Invoke Write-Build -Exactly -Times 0
            Should -Invoke Write-Warning -Exactly -Times 0
        }

        It 'should say so when <description>' -ForEach @(
            @{ Description = 'what-if mode is on'; WhatIf = $true; Environment = @{}; Expected = 'What-if mode:*' }
            @{ Description = 'the environment is production'; WhatIf = $false; Environment = @{ isProduction = $true }; Expected = '*production environment*never overwrites it*' }
            @{ Description = "the environment's type is Production"; WhatIf = $false; Environment = @{ type = 'Production' }; Expected = '*production environment*never overwrites it*' }
            @{ Description = 'the environment is adopted'; WhatIf = $false; Environment = @{ adoptExisting = $true }; Expected = '*adopted*never creates it*' }
        ) {
            $PowerPlatformWhatIf = $WhatIf
            $script:DeploymentConfig = @{ ppEnvironment = $Environment }

            & $taskAction

            Should -Invoke Write-Build -Exactly -Times 1 -ParameterFilter { $Text -like $Expected }
        }

        It 'should read a configuration that is an object rather than a hashtable' {
            $script:DeploymentConfig = [pscustomobject]@{ ppEnvironment = @{ isProduction = $true } }

            & $taskAction

            Should -Invoke Write-Build -Exactly -Times 1 -ParameterFilter { $Text -like '*production environment*' }
        }

        It 'should throw when adoptExisting is not true or false' {
            $script:DeploymentConfig = @{ ppEnvironment = @{ adoptExisting = 'yes' } }

            { & $taskAction } | Should -Throw "*'ppEnvironment.adoptExisting' is 'yes'*"
        }

        It 'should warn when PowerPlatformAllowDestructive is true' {
            $PowerPlatformAllowDestructive = $true

            & $taskAction

            Should -Invoke Write-Warning -Exactly -Times 1 -ParameterFilter { $Message -like "*'PowerPlatformAllowDestructive' is true*" }
        }

        It 'should work when the configuration has no ppEnvironment section, or was not read' -ForEach @(
            @{ Config = @{} }
            @{ Config = $null }
        ) {
            $script:DeploymentConfig = $Config

            { & $taskAction } | Should -Not -Throw
            Should -Invoke Write-Build -Exactly -Times 0
        }
    }

    Context 'At the end of the run' {
        BeforeEach {
            Mock Register-OnExitAction { $script:exitAction = $Action }
        }

        It 'should register one exit action' {
            & $taskAction

            Should -Invoke Register-OnExitAction -Exactly -Times 1
        }

        It 'should write the summary of the changes that the tasks recorded' {
            & $taskAction
            $script:PowerPlatformChanges.Add((_newPowerPlatformChange -Action Update -Target "team 'Makers'" -Mode WhatIf))
            $PowerPlatformChanges = $script:PowerPlatformChanges

            & $script:exitAction

            Should -Invoke Write-Build -Exactly -Times 1 -ParameterFilter { $Text -eq 'Power Platform changes: 1 that a real run would make.' }
            Should -Invoke Write-Build -Exactly -Times 1 -ParameterFilter { $Text -eq "  What if: would update team 'Makers'" }
        }

        It 'should write that there are no changes when no task recorded one' {
            & $taskAction
            $PowerPlatformChanges = $script:PowerPlatformChanges

            & $script:exitAction

            Should -Invoke Write-Build -Exactly -Times 1 -ParameterFilter { $Text -eq 'Power Platform changes: none.' }
        }
    }
}
