# <copyright file="config.tasks.Tests.ps1" company="Endjin Limited">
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

    # Stand-in for the InvokeBuild 'property' command
    function Get-TestProperty {
        param ($Name, $Default)
        $Default
    }

    # InvokeBuild defines 'task' and 'property' as aliases when these tests run as part of a build.
    # Aliases take precedence over functions, so use local aliases to replace them.
    Set-Alias -Name task -Value Add-TestTask -Scope Local
    Set-Alias -Name property -Value Get-TestProperty -Scope Local

    function Write-Build { param ($Color, $Text) }

    # Make other functions available for mocking
    function Confirm-PowerPlatformDeploymentConfig { param ($DeploymentConfig, $EnvironmentName) }

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $task = $script:tasks['validatePowerPlatformConfig']
    $taskAction = $task.Jobs | Where-Object { $_ -is [scriptblock] }
}

Describe 'validatePowerPlatformConfig' {

    It 'should default SkipValidatePowerPlatformConfig to false' {
        $SkipValidatePowerPlatformConfig | Should -BeFalse
    }

    Context 'Task position' {
        It 'should run in the Init stage, after readConfiguration' {
            $task.After | Should -Be @('InitCore')
            $task.Jobs[0] | Should -Be 'readConfiguration'
        }

        It 'should run before connectAzure signs in' {
            $task.Before | Should -Be @('connectAzure')
        }
    }

    Context 'Task condition' {
        It 'should run by default' {
            $SkipValidatePowerPlatformConfig = $false
            $SkipReadConfiguration = $false

            & $task.If | Should -BeTrue
        }

        It 'should not run when SkipValidatePowerPlatformConfig is true' {
            $SkipValidatePowerPlatformConfig = $true
            $SkipReadConfiguration = $false

            & $task.If | Should -BeFalse
        }

        It 'should not run when the configuration is not read' {
            $SkipValidatePowerPlatformConfig = $false
            $SkipReadConfiguration = $true

            & $task.If | Should -BeFalse
        }
    }

    Context 'Task action' {
        It 'should replace the configuration with the checked copy' {
            Mock Confirm-PowerPlatformDeploymentConfig { @{ checked = $true } }
            $script:DeploymentConfig = @{ ppEnvironment = @{} }
            $EnvironmentName = 'test'

            . $taskAction

            $script:DeploymentConfig.checked | Should -BeTrue
            Should -Invoke Confirm-PowerPlatformDeploymentConfig -Times 1 -ParameterFilter {
                $DeploymentConfig.ContainsKey('ppEnvironment') -and $EnvironmentName -eq 'test'
            }
        }

        It 'should let the error stop the deployment' {
            Mock Confirm-PowerPlatformDeploymentConfig { throw 'bad config' }
            $script:DeploymentConfig = @{}

            { . $taskAction } | Should -Throw 'bad config'
        }
    }
}
