# <copyright file="pac.tasks.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # Stand-in for the InvokeBuild 'task' command, which records each task's condition and jobs
    $script:tasks = @{}
    function Add-TestTask {
        param (
            [Parameter(Position = 0)] [string] $Name,
            [Parameter(Position = 1)] [object[]] $Jobs,
            [scriptblock] $If,
            [string[]] $After
        )
        $script:tasks[$Name] = @{ If = $If; Jobs = $Jobs; After = $After }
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
    function Install-DotNetTool { param ($Name, $Version, [switch] $Global) }
    function _getPacCliVersion {}

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $taskCondition = $script:tasks['ensurePacCli'].If
    $taskAction = $script:tasks['ensurePacCli'].Jobs | Where-Object { $_ -is [scriptblock] }
}

Describe 'ensurePacCli' {

    BeforeEach {
        Mock Install-DotNetTool {}
        Mock _getPacCliVersion { [version]'2.16.1' }
        $PacCliMinimumVersion = '2.16.1'
        $PacCliVersion = ''
    }

    Context 'Task condition' {
        It 'should not run in a stage, so that only a deployment that uses pac installs it' {
            $script:tasks['ensurePacCli'].After | Should -BeNullOrEmpty
        }

        It 'should run by default' {
            $SkipEnsurePacCli = $false

            & $taskCondition | Should -BeTrue
        }

        It 'should not run when SkipEnsurePacCli is true' {
            $SkipEnsurePacCli = $true

            & $taskCondition | Should -BeFalse
        }
    }

    Context 'When pac is installed' {
        BeforeEach {
            Mock Get-Command { [pscustomobject]@{ Name = 'pac' } } -ParameterFilter { $Name -eq 'pac' }
        }

        It 'should not install it' {
            & $taskAction

            Should -Invoke Install-DotNetTool -Exactly -Times 0
        }

        It 'should succeed when it is newer than the minimum version' {
            Mock _getPacCliVersion { [version]'2.17.0' }

            { & $taskAction } | Should -Not -Throw
        }

        It 'should succeed when it is the minimum version, written with four parts' {
            $PacCliMinimumVersion = '2.16.1.0'

            { & $taskAction } | Should -Not -Throw
        }

        It 'should warn when it is not the version in PacCliVersion' {
            Mock Write-Warning {}
            $PacCliVersion = '2.17.0'

            & $taskAction

            Should -Invoke Write-Warning -Exactly -Times 1 -ParameterFilter { $Message -like "*version 2.16.1, but 'PacCliVersion' is 2.17.0*" }
        }

        It 'should not warn when it is the version in PacCliVersion' {
            Mock Write-Warning {}
            $PacCliVersion = '2.16.1'

            & $taskAction

            Should -Invoke Write-Warning -Exactly -Times 0
        }

        It 'should throw when it is older than the minimum version' {
            Mock _getPacCliVersion { [version]'1.43.6' }

            { & $taskAction } | Should -Throw '*version 1.43.6, but the deployment needs 2.16.1 or later*'
        }
    }

    Context 'When pac is not installed' {
        BeforeEach {
            Mock Get-Command {} -ParameterFilter { $Name -eq 'pac' }
            Mock Get-Command { [pscustomobject]@{ Name = 'dotnet' } } -ParameterFilter { $Name -eq 'dotnet' }
        }

        It 'should throw a clear error, without trying to install it, when the .NET SDK is not installed' {
            Mock Get-Command {} -ParameterFilter { $Name -eq 'dotnet' }

            { & $taskAction } | Should -Throw "*can't install it, because the .NET SDK ('dotnet') isn't installed*"
            Should -Invoke Install-DotNetTool -Exactly -Times 0
        }

        It 'should install the latest version as a .NET global tool' {
            & $taskAction

            Should -Invoke Install-DotNetTool -Exactly -Times 1 -ParameterFilter {
                $Name -eq 'Microsoft.PowerApps.CLI.Tool' -and $Global -and !$Version
            }
        }

        It 'should install the version in PacCliVersion, when it is set' {
            $PacCliVersion = '2.16.1'

            & $taskAction

            Should -Invoke Install-DotNetTool -Exactly -Times 1 -ParameterFilter {
                $Name -eq 'Microsoft.PowerApps.CLI.Tool' -and $Global -and $Version -eq '2.16.1'
            }
        }

        It 'should check the version of the CLI it installed' {
            Mock _getPacCliVersion { [version]'1.0.0' }

            { & $taskAction } | Should -Throw '*version 1.0.0*'
        }
    }
}
