# <copyright file="auth.tasks.Tests.ps1" company="Endjin Limited">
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

    $functionsPath = Join-Path $PSScriptRoot '../functions'
    . (Join-Path $functionsPath '_invokePac.ps1')
    . (Join-Path $functionsPath '_resolvePowerPlatformAuthMode.ps1')
    . (Join-Path $functionsPath '_getPacAuthCreateArguments.ps1')
    . (Join-Path $functionsPath '_removePacAuthProfile.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $connectTask = $script:tasks['connectPowerPlatform']
    $connectAction = $connectTask.Jobs | Where-Object { $_ -is [scriptblock] }

    # Placeholder IDs, not real ones
    $tenantId = '00000000-0000-0000-0000-000000000001'
    $clientId = '00000000-0000-0000-0000-000000000002'
}

Describe 'connectPowerPlatform' {

    BeforeEach {
        $PowerPlatformAuthMode = 'DeviceCode'
        $PowerPlatformTenantId = $tenantId
        $PowerPlatformClientId = $clientId
        $PowerPlatformAuthProfileName = 'zf-deploy'
        $script:PowerPlatformResolvedAuthMode = $null
        $script:DeploymentConfig = @{}

        # Every 'pac' call is mocked, so no test signs in. By default, no profile exists.
        Mock _invokePac {
            if ($Arguments[1] -eq 'delete') { throw "'pac auth delete' failed with exit code 1:`nError: AuthProfileNameDoesNotExist" }
            if ($Arguments[1] -eq 'list') { "No profiles were found on this computer. Please run 'pac auth create' to create one." }
        }
    }

    Context 'Task definition' {
        It 'should depend only on ensurePacCli and readConfiguration, and not run in a stage, so that it runs only for a task that needs pac' {
            $connectTask.Jobs[0..1] | Should -Be @('ensurePacCli', 'readConfiguration')
            $connectTask.Jobs.Count | Should -Be 3
            $connectTask.After | Should -BeNullOrEmpty
            $connectTask.If | Should -BeNullOrEmpty
        }

        It 'should default to the Auto mode and the profile zf-deploy' {
            Remove-Variable PowerPlatformAuthMode, PowerPlatformAuthProfileName

            . (Join-Path $PSScriptRoot 'auth.properties.ps1')

            $PowerPlatformAuthMode | Should -Be 'Auto'
            $PowerPlatformAuthProfileName | Should -Be 'zf-deploy'
        }
    }

    Context 'Signing in' {
        It 'should replace the profile, and sign in with <mode>' -ForEach @(
            @{ Mode = 'DeviceCode'; Expected = 'auth create --name zf-deploy --deviceCode --tenant 00000000-0000-0000-0000-000000000001' }
            @{ Mode = 'ManagedIdentity'; Expected = 'auth create --name zf-deploy --managedIdentity --applicationId 00000000-0000-0000-0000-000000000002' }
        ) {
            $PowerPlatformAuthMode = $Mode

            & $connectAction

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'auth delete --name zf-deploy' }
            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq $Expected }
            $script:PowerPlatformResolvedAuthMode | Should -Be $Mode
        }

        It 'should sign in again when the profile already exists' {
            Mock _invokePac {}

            & $connectAction

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { $Arguments[1] -eq 'delete' }
            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { $Arguments[1] -eq 'create' }
        }

        It 'should ignore spaces around the client ID and the profile name' {
            $PowerPlatformAuthMode = 'ManagedIdentity'
            $PowerPlatformClientId = " $clientId "
            $PowerPlatformAuthProfileName = ' zf-deploy '

            & $connectAction

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'auth delete --name zf-deploy' }
            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq "auth create --name zf-deploy --managedIdentity --applicationId $clientId" }
        }

        It 'should throw, before it calls pac, when a federated mode has a client ID of only spaces' {
            $PowerPlatformAuthMode = 'AzureDevOpsFederated'
            $PowerPlatformClientId = '   '

            { & $connectAction } | Should -Throw "*Set 'PowerPlatformClientId'.*"
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It 'should ignore spaces around the mode' {
            $PowerPlatformAuthMode = ' DeviceCode '

            & $connectAction

            $script:PowerPlatformResolvedAuthMode | Should -Be 'DeviceCode'
        }

        It 'should throw, before it calls pac, when a federated mode has no client ID' {
            $PowerPlatformAuthMode = 'AzureDevOpsFederated'
            $PowerPlatformClientId = ''

            { & $connectAction } | Should -Throw "*needs a tenant ID and a client ID*"
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It 'should throw, before it calls pac, when the profile name is not valid' {
            $PowerPlatformAuthProfileName = ''

            { & $connectAction } | Should -Throw "*must have from 1 to 30 characters*"
            Should -Invoke _invokePac -Exactly -Times 0
        }
    }

    Context 'Choosing the tenant' {
        It "should use 'azureTenantId' from the configuration when PowerPlatformTenantId is <description>" -ForEach @(
            @{ Description = 'empty'; Value = '' }
            @{ Description = 'only spaces'; Value = '   ' }
        ) {
            $PowerPlatformTenantId = $Value
            $script:DeploymentConfig = @{ azureTenantId = ' 00000000-0000-0000-0000-000000000003 ' }

            & $connectAction

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'auth create --name zf-deploy --deviceCode --tenant 00000000-0000-0000-0000-000000000003' }
        }

        It 'should prefer PowerPlatformTenantId to the configuration' {
            $script:DeploymentConfig = @{ azureTenantId = '00000000-0000-0000-0000-000000000003' }

            & $connectAction

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq "auth create --name zf-deploy --deviceCode --tenant $tenantId" }
        }

        It 'should sign in without a tenant when neither sets one, and the mode does not need one' {
            $PowerPlatformTenantId = ''
            $script:DeploymentConfig = $null

            & $connectAction

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'auth create --name zf-deploy --deviceCode' }
        }

        It 'should throw, before it calls pac, when a federated mode has no tenant in either place' {
            $PowerPlatformAuthMode = 'AzureDevOpsFederated'
            $PowerPlatformTenantId = ''

            { & $connectAction } | Should -Throw "*Set 'PowerPlatformTenantId' (or 'azureTenantId' in the environment's configuration).*"
            Should -Invoke _invokePac -Exactly -Times 0
        }
    }

    Context "With 'Existing'" {
        BeforeEach {
            $PowerPlatformAuthMode = 'Existing'
        }

        It 'should use the active profile, without creating or deleting one' {
            Mock _invokePac {
                'Profiles (* indicates active):'
                '[1]   *   UNIVERSAL  zf-deploy  person@example.invalid  Public'
            }

            & $connectAction

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'auth list' -and $PassThru }
            Should -Invoke _invokePac -Exactly -Times 0 -ParameterFilter { $Arguments[1] -in 'create', 'delete' }
            $script:PowerPlatformResolvedAuthMode | Should -Be 'Existing'
        }

        It 'should throw when pac has no profile, in <language>' -ForEach @(
            @{ Language = 'English'; Output = "No profiles were found on this computer. Please run 'pac auth create' to create one." }
            @{ Language = 'another language'; Output = 'Auf diesem Computer wurden keine Profile gefunden.' }
        ) {
            Mock _invokePac { $Output }

            { & $connectAction } | Should -Throw "*'Existing', but 'pac' has no authentication profile*"
        }
    }
}
