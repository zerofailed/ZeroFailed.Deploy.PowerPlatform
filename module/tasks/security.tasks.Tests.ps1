# <copyright file="security.tasks.Tests.ps1" company="Endjin Limited">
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
    function Assert-EntraSecurityGroup { param ($Group, [switch] $LookupOnly, [switch] $WhatIfMode) }
    function Assert-DataverseGroupTeam { param ($EnvironmentUrl, $Team, $GroupId, $Environment, [switch] $NewEnvironment, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    function _findEntraSecurityGroup { param ($Name) }
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformConfigSchema.ps1')
    . (Join-Path $PSScriptRoot '../functions/_testConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_describeConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_isConfigNumber.ps1')
    . (Join-Path $PSScriptRoot '../functions/_newPowerPlatformChange.ps1')
    . (Join-Path $PSScriptRoot '../functions/_writePowerPlatformObjectChanges.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $groupsTask = $script:tasks['ensureEntraSecurityGroups']
    $teamsTask = $script:tasks['ensureDataverseTeams']
    $checkTask = $script:tasks['checkPowerPlatformSecurity']
    $runGroupsTask = $script:tasks['runEnsureEntraSecurityGroups']
    $runTeamsTask = $script:tasks['runEnsureDataverseTeams']
    $checkAction = $checkTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $groupsAction = $runGroupsTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $teamsAction = $runTeamsTask.Jobs | Where-Object { $_ -is [scriptblock] }

    $groupId = '11111111-1111-1111-1111-111111111111'

    function New-Change {
        param ([string] $Action = 'Create', [string] $Status = 'Changed', [string] $Description = '')
        [pscustomobject]@{ Action = $Action; Target = 'target'; Description = $Description; Status = $Status }
    }
}

Describe 'Security properties' {

    BeforeEach {
        $script:environmentVariables = @{}
        Remove-Variable SkipEnsureEntraSecurityGroups, EntraGroupsLookupOnly, SkipEnsureDataverseTeams -ErrorAction Ignore
    }

    It 'should ensure groups and teams, and be able to create groups, by default' {
        . (Join-Path $PSScriptRoot 'security.properties.ps1')

        $SkipEnsureEntraSecurityGroups | Should -BeFalse
        $EntraGroupsLookupOnly | Should -BeFalse
        $SkipEnsureDataverseTeams | Should -BeFalse
    }

    It 'should read the properties from their environment variables' {
        $script:environmentVariables = @{
            ZF_DEPLOY_PP_SKIP_ENSURE_ENTRA_GROUPS = 'true'
            ZF_DEPLOY_PP_ENTRA_GROUPS_LOOKUP_ONLY = 'yes'
            ZF_DEPLOY_PP_SKIP_ENSURE_TEAMS = '1'
        }

        . (Join-Path $PSScriptRoot 'security.properties.ps1')

        $SkipEnsureEntraSecurityGroups | Should -BeTrue
        $EntraGroupsLookupOnly | Should -BeTrue
        $SkipEnsureDataverseTeams | Should -BeTrue
    }
}

Describe 'ensureEntraSecurityGroups and ensureDataverseTeams' {

    BeforeEach {
        $script:DeploymentConfig = @{
            ppEnvironment = @{ domain = 'contoso-test'; type = 'Sandbox'; isProduction = $false }
            entraGroups = @(@{ name = 'Contoso makers'; description = 'Makers' })
            dataverseTeams = @(@{ name = 'Makers'; entraGroup = 'Contoso makers'; roles = @('Environment Maker') })
        }
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = 'env-1'; Url = 'https://contoso-test.crm11.dynamics.com'; Exists = $true }
        $script:EntraSecurityGroups = $null
        $PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
        $PowerPlatformWhatIf = $false
        $PowerPlatformAllowDestructive = $false
        $SkipEnsureEntraSecurityGroups = $false
        $SkipEnsureDataverseTeams = $false
        $EntraGroupsLookupOnly = $false
        Mock Write-Build {}
        Mock Write-Warning {}
        Mock Assert-EntraSecurityGroup { [pscustomobject]@{ Name = "$($Group.name)".Trim(); Id = $groupId; Exists = $true; Changes = @() } }
        Mock Assert-DataverseGroupTeam { [pscustomobject]@{ Name = $Team.name; Id = 't1'; Changes = @() } }
        Mock _findEntraSecurityGroup { @{ id = 'found-id'; displayName = $Name } }
    }

    Context 'Task definitions' {

        It 'should ensure the groups after ProvisionCore, reading the configuration and checking the settings first' {
            $groupsTask.After | Should -Be 'ProvisionCore'
            $groupsTask.Jobs | Should -Be @('readConfiguration', 'checkPowerPlatformSecurity', 'runEnsureEntraSecurityGroups')
        }

        It 'should ensure the teams after DeployCore, reading the configuration and checking the settings first' {
            $teamsTask.After | Should -Be 'DeployCore'
            $teamsTask.Jobs | Should -Be @('readConfiguration', 'checkPowerPlatformSecurity', 'runEnsureDataverseTeams')
        }

        It 'should check the settings in the Init stage, after reading the configuration and before connectAzure signs in' {
            $checkTask.After | Should -Be 'InitCore'
            $checkTask.Before | Should -Be 'connectAzure'
            $checkTask.Jobs.Count | Should -Be 2
            $checkTask.Jobs[0] | Should -Be 'readConfiguration'
        }

        It 'should run each task unless it is skipped, and check the settings unless both are, when <description>' -ForEach @(
            @{ Description = 'neither is skipped'; Groups = $false; Teams = $false }
            @{ Description = 'the groups are skipped'; Groups = $true; Teams = $false }
            @{ Description = 'the teams are skipped'; Groups = $false; Teams = $true }
            @{ Description = 'both are skipped'; Groups = $true; Teams = $true }
        ) {
            $SkipEnsureEntraSecurityGroups = $groups
            $SkipEnsureDataverseTeams = $teams

            [bool] (& $groupsTask.If) | Should -Be (!$groups)
            [bool] (& $teamsTask.If) | Should -Be (!$teams)
            [bool] (& $checkTask.If) | Should -Be (!($groups -and $teams))
        }

        It 'should sign in before it ensures the groups' {
            $runGroupsTask.Jobs.Count | Should -Be 3
            $runGroupsTask.Jobs[0..1] | Should -Be @('initPowerPlatformSafety', 'connectAzure')
        }

        It 'should ensure the teams after the environment, the groups and the solution imports' {
            $runTeamsTask.Jobs.Count | Should -Be 7
            $runTeamsTask.Jobs[0..5] | Should -Be @('initPowerPlatformSafety', 'connectAzure', 'ensurePowerPlatformEnvironment', 'resolvePowerPlatformEnvironment', 'ensureEntraSecurityGroups', 'importSolutions')
        }

        It 'should run each run task only when the configuration has its items' {
            & $checkAction
            & $runGroupsTask.If | Should -BeTrue
            & $runTeamsTask.If | Should -BeTrue

            $script:DeploymentConfig.Remove('entraGroups')
            & $checkAction
            & $runGroupsTask.If | Should -BeFalse
            & $runTeamsTask.If | Should -BeTrue

            $script:DeploymentConfig.Remove('dataverseTeams')
            & $checkAction
            & $runTeamsTask.If | Should -BeFalse
            $script:PowerPlatformSecuritySettings | Should -BeNullOrEmpty

            $script:DeploymentConfig = $null
            & $checkAction
            $script:PowerPlatformSecuritySettings | Should -BeNullOrEmpty
        }
    }

    Context 'Checking the settings' {

        It 'should put the settings in their normal form' {
            $script:DeploymentConfig.dataverseTeams = @(@{ name = 'Makers'; entraGroup = 'Contoso makers'; membershipType = 'owners' })

            & $checkAction

            $script:PowerPlatformSecuritySettings.Groups[0].name | Should -Be 'Contoso makers'
            $script:PowerPlatformSecuritySettings.Teams[0].membershipType | Should -BeExactly 'Owners'
        }

        It 'should throw, listing the problems, when <description>' -ForEach @(
            @{ Description = 'a group has no name'; Change = { $script:DeploymentConfig.entraGroups = @(@{ description = 'x' }) }; Expected = "*- 'entraGroups``[0``].name' is required.*" }
            @{ Description = 'two teams have the same name'; Change = { $script:DeploymentConfig.dataverseTeams = @(@{ name = 'A'; entraGroup = 'G1' }, @{ name = 'A'; entraGroup = 'G2' }) }; Expected = "*- 'dataverseTeams' has 2 teams named 'A'.*" }
            @{ Description = 'there are teams but no environment domain'; Change = { $script:DeploymentConfig.Remove('ppEnvironment') }; Expected = "*- 'dataverseTeams' needs 'ppEnvironment.domain', to find the environment that the teams are in.*" }
        ) {
            & $change

            { & $checkAction } | Should -Throw "The 'entraGroups' and 'dataverseTeams' settings have problems:*$expected"
        }

        It 'should not need the environment domain when the teams are skipped' {
            $script:DeploymentConfig.Remove('ppEnvironment')
            $SkipEnsureDataverseTeams = $true

            { & $checkAction } | Should -Not -Throw
        }
    }

    Context 'Ensuring the groups' {

        BeforeEach {
            & $checkAction
        }

        It 'should pass each group and the safeguards, and keep each result by name' {
            $script:DeploymentConfig.entraGroups = @(@{ name = 'Contoso makers' }, @{ name = 'Contoso stewards' })
            & $checkAction
            $EntraGroupsLookupOnly = $true
            $PowerPlatformWhatIf = $true

            & $groupsAction

            Should -Invoke Assert-EntraSecurityGroup -Times 2 -ParameterFilter { $LookupOnly -and $WhatIfMode }
            $script:EntraSecurityGroups['contoso STEWARDS'].Id | Should -Be $groupId
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Found the security group 'Contoso makers' in Entra ID" }
        }

        It 'should add the changes to the list, and report them' {
            Mock Assert-EntraSecurityGroup { [pscustomobject]@{ Name = 'Contoso makers'; Id = $groupId; Exists = $true; Changes = @(New-Change -Description 'security group') } }

            & $groupsAction

            $PowerPlatformChanges.Count | Should -Be 1
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Created the security group 'Contoso makers' in Entra ID: security group" }
        }
    }

    Context 'Ensuring the teams' {

        BeforeEach {
            & $checkAction
        }

        It 'should use the ID of a group that ensureEntraSecurityGroups found, and pass the safeguards' {
            $script:EntraSecurityGroups = @{ 'Contoso makers' = [pscustomobject]@{ Name = 'Contoso makers'; Id = 'from-groups-task' } }
            $PowerPlatformAllowDestructive = $true

            & $teamsAction

            Should -Invoke _findEntraSecurityGroup -Times 0
            Should -Invoke Assert-DataverseGroupTeam -Times 1 -ParameterFilter {
                $EnvironmentUrl -eq 'https://contoso-test.crm11.dynamics.com' -and $Team.name -eq 'Makers' -and $GroupId -eq 'from-groups-task' -and
                $Environment.domain -eq 'contoso-test' -and !$NewEnvironment -and $AllowDestructive -and !$WhatIfMode
            }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "The team 'Makers' in the environment 'contoso-test' matches the configuration" }
        }

        It 'should pass an empty group ID when the group would be created, in what-if mode' {
            $script:EntraSecurityGroups = @{ 'Contoso makers' = [pscustomobject]@{ Name = 'Contoso makers'; Id = $null } }
            $PowerPlatformWhatIf = $true

            & $teamsAction

            Should -Invoke Assert-DataverseGroupTeam -Times 1 -ParameterFilter { !$GroupId -and $WhatIfMode }
        }

        It 'should report a change that would stop a real run, without checking the team, when the group is missing with EntraGroupsLookupOnly in what-if mode' {
            $script:DeploymentConfig.dataverseTeams = @(@{ name = 'Owners'; entraGroup = 'Contoso makers'; membershipType = 'Owners' })
            & $checkAction
            $script:EntraSecurityGroups = @{ 'Contoso makers' = [pscustomobject]@{ Name = 'Contoso makers'; Id = $null; Exists = $false; Changes = @(New-Change -Status WouldStop) } }
            $PowerPlatformWhatIf = $true

            & $teamsAction

            Should -Invoke Assert-DataverseGroupTeam -Times 0
            $PowerPlatformChanges.Count | Should -Be 1
            $PowerPlatformChanges[0].Target | Should -Be "team 'Owners' in the environment 'contoso-test'"
            $PowerPlatformChanges[0].Description | Should -Be "group team for 'Contoso makers' (Owners)"
            $PowerPlatformChanges[0].Status | Should -Be 'WouldStop'
        }

        It 'should look up a group that ensureEntraSecurityGroups did not ensure' {
            & $teamsAction

            Should -Invoke _findEntraSecurityGroup -Times 1 -ParameterFilter { $Name -eq 'Contoso makers' }
            Should -Invoke Assert-DataverseGroupTeam -Times 1 -ParameterFilter { $GroupId -eq 'found-id' }
        }

        It 'should throw when a group that it looks up does not exist' {
            Mock _findEntraSecurityGroup { $null }

            { & $teamsAction } | Should -Throw "There's no security group named 'Contoso makers' in Entra ID, so the deployment can't create the team 'Makers'. Add the group to 'entraGroups', or create it."
            Should -Invoke Assert-DataverseGroupTeam -Times 0
        }

        It 'should warn, and report a change that would stop a real run, when that group does not exist in what-if mode' {
            Mock _findEntraSecurityGroup { $null }
            $PowerPlatformWhatIf = $true

            & $teamsAction

            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "There's no security group named 'Contoso makers'*A real run would stop here." }
            Should -Invoke Assert-DataverseGroupTeam -Times 0
            $PowerPlatformChanges.Count | Should -Be 1
            $PowerPlatformChanges[0].Status | Should -Be 'WouldStop'
        }

        It 'should tell the function when the environment would be created' {
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }
            $PowerPlatformWhatIf = $true

            & $teamsAction

            Should -Invoke Assert-DataverseGroupTeam -Times 1 -ParameterFilter { $NewEnvironment -and $WhatIfMode }
        }

        It 'should report the changes that the function made before an error, and rethrow it' {
            Mock Assert-DataverseGroupTeam {
                $exception = [System.Exception]::new('The Dataverse Web API returned 403.')
                $exception.Data['PowerPlatformChanges'] = @(New-Change)
                throw $exception
            }

            { & $teamsAction } | Should -Throw 'The Dataverse Web API returned 403.'
            $PowerPlatformChanges.Count | Should -Be 1
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Created the team 'Makers' in the environment 'contoso-test'" }
        }

        It 'should add the changes to the list, and report them' {
            Mock Assert-DataverseGroupTeam { [pscustomobject]@{ Name = 'Makers'; Id = 't1'; Changes = @(New-Change -Action Update -Status WouldStop -Description "remove the role 'System Administrator'") } }

            & $teamsAction

            $PowerPlatformChanges.Count | Should -Be 1
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: a real run would stop at the team 'Makers' in the environment 'contoso-test': remove the role 'System Administrator'" }
        }
    }
}
