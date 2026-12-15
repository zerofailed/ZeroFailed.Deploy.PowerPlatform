# <copyright file="security.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/security.properties.ps1

# Synopsis: Makes sure that the Entra ID security groups in 'entraGroups' exist. It runs in the Provision stage.
# InvokeBuild checks a task's condition before it runs the task's dependencies, so this condition can't read the configuration. 'runEnsureEntraSecurityGroups' runs only when 'checkPowerPlatformSecurity' found groups.
task ensureEntraSecurityGroups -If { !$SkipEnsureEntraSecurityGroups } -After ProvisionCore readConfiguration,checkPowerPlatformSecurity,runEnsureEntraSecurityGroups

# Synopsis: Checks the 'entraGroups' and 'dataverseTeams' settings. It runs in the Init stage, before 'connectAzure' signs in, so that a mistake stops the deployment before it changes anything.
# '-Before connectAzure' makes it run before the sign-in. '-After InitCore' makes it run when 'connectAzure' is skipped, because a skipped task skips its dependencies too. The tasks in this file depend on it as well, for a run that skips the Init stage.
task checkPowerPlatformSecurity -If { !$SkipEnsureEntraSecurityGroups -or !$SkipEnsureDataverseTeams } -After InitCore -Before connectAzure readConfiguration,{

    $script:PowerPlatformSecuritySettings = $null
    $config = $script:DeploymentConfig ? $script:DeploymentConfig : @{}
    if (!$config.entraGroups -and !$config.dataverseTeams) {
        return
    }

    # Apply the defaults and normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $schema = _getPowerPlatformConfigSchema
    $errors = [System.Collections.Generic.List[string]]::new()
    $groups = $config.entraGroups ? (_testConfigValue -Value $config.entraGroups -Schema $schema.entraGroups -Path 'entraGroups' -Errors $errors) : @()
    $teams = $config.dataverseTeams ? (_testConfigValue -Value $config.dataverseTeams -Schema $schema.dataverseTeams -Path 'dataverseTeams' -Errors $errors) : @()
    if (!$SkipEnsureDataverseTeams -and @($teams).Count -gt 0) {
        $environment = $config.ppEnvironment
        if (!$environment -or !"$($environment.domain)".Trim()) {
            $errors.Add("'dataverseTeams' needs 'ppEnvironment.domain', to find the environment that the teams are in.")
        }
    }
    if ($errors.Count -gt 0) {
        throw "The 'entraGroups' and 'dataverseTeams' settings have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    $script:PowerPlatformSecuritySettings = @{ Groups = @($groups); Teams = @($teams) }
}

# Synopsis: Signs in, and runs 'Assert-EntraSecurityGroup' for each group in 'entraGroups', for 'ensureEntraSecurityGroups'. It runs only when the configuration has groups.
# It keeps each group's object ID, for 'runEnsureDataverseTeams'.
task runEnsureEntraSecurityGroups -If { $script:PowerPlatformSecuritySettings -and @($script:PowerPlatformSecuritySettings.Groups).Count -gt 0 } initPowerPlatformSafety,connectAzure,{

    # Names of groups in Entra ID ignore case, and so do the keys of a PowerShell hashtable
    $script:EntraSecurityGroups = @{}
    foreach ($group in $script:PowerPlatformSecuritySettings.Groups) {
        $result = Assert-EntraSecurityGroup -Group $group -LookupOnly:($EntraGroupsLookupOnly -eq $true) -WhatIfMode:($PowerPlatformWhatIf -eq $true)
        $script:EntraSecurityGroups[$result.Name] = $result
        $subject = "the security group '$($result.Name)' in Entra ID"
        _writePowerPlatformObjectChanges -Changes $result.Changes -Subject $subject -Unchanged "Found $subject" -List $PowerPlatformChanges
    }
}

# Synopsis: Makes sure that the Dataverse group teams in 'dataverseTeams' exist, with the security roles in the configuration. It runs in the Deploy stage, after 'importSolutions', because a team's roles may come from a solution.
task ensureDataverseTeams -If { !$SkipEnsureDataverseTeams } -After DeployCore readConfiguration,checkPowerPlatformSecurity,runEnsureDataverseTeams

# Synopsis: Signs in, and runs 'Assert-DataverseGroupTeam' for each team in 'dataverseTeams', for 'ensureDataverseTeams'. It runs only when the configuration has teams.
# It depends on 'importSolutions', so that the solutions' roles exist before it gives them to the teams, and on 'ensureEntraSecurityGroups', for the groups' object IDs. When a team's group isn't in 'entraGroups', or that task is skipped, it looks the group up.
task runEnsureDataverseTeams -If { $script:PowerPlatformSecuritySettings -and @($script:PowerPlatformSecuritySettings.Teams).Count -gt 0 } initPowerPlatformSafety,connectAzure,ensurePowerPlatformEnvironment,resolvePowerPlatformEnvironment,ensureEntraSecurityGroups,importSolutions,{

    $environment = $script:PowerPlatformEnvironment
    $whatIf = $PowerPlatformWhatIf -eq $true
    $groups = $script:EntraSecurityGroups ? $script:EntraSecurityGroups : @{}
    foreach ($team in $script:PowerPlatformSecuritySettings.Teams) {
        $teamName = "$($team.name)".Trim()
        $groupName = "$($team.entraGroup)".Trim()
        $target = "team '$teamName' in the environment '$($environment.Domain)'"
        $subject = "the $target"
        # A change for a team that a real run would stop at, because its group doesn't exist
        $blocked = { _newPowerPlatformChange -Action Create -Target $target -Description "group team for '$groupName' ($($team.membershipType))" -Mode Blocked }

        $groupId = $null
        if ($groups.ContainsKey($groupName)) {
            $group = $groups[$groupName]
            if (!$group.Exists -and @($group.Changes | Where-Object Status -eq 'WouldStop').Count -gt 0) {
                # 'Assert-EntraSecurityGroup' has already warned that a real run would stop at the group
                _writePowerPlatformObjectChanges -Changes @(& $blocked) -Subject $subject -List $PowerPlatformChanges
                continue
            }
            # Empty when the group would be created, in what-if mode
            $groupId = $group.Id
        }
        else {
            $found = _findEntraSecurityGroup -Name $groupName
            if (!$found) {
                $message = "There's no security group named '$groupName' in Entra ID, so the deployment can't create the team '$teamName'. Add the group to 'entraGroups', or create it."
                if (!$whatIf) {
                    throw $message
                }
                Write-Warning "$message A real run would stop here."
                _writePowerPlatformObjectChanges -Changes @(& $blocked) -Subject $subject -List $PowerPlatformChanges
                continue
            }
            $groupId = "$($found['id'])"
        }

        $splat = @{
            EnvironmentUrl = $environment.Url
            Team = $team
            GroupId = $groupId
            Environment = $script:DeploymentConfig.ppEnvironment
            NewEnvironment = !$environment.Exists
            AllowDestructive = $PowerPlatformAllowDestructive -eq $true
            WhatIfMode = $whatIf
        }
        try {
            $result = Assert-DataverseGroupTeam @splat
        }
        catch {
            # Report the changes that the function made before the error
            _writePowerPlatformObjectChanges -Changes $_.Exception.Data['PowerPlatformChanges'] -Subject $subject -List $PowerPlatformChanges
            throw
        }
        _writePowerPlatformObjectChanges -Changes $result.Changes -Subject $subject -Unchanged "The team '$($result.Name)' in the environment '$($environment.Domain)' matches the configuration" -List $PowerPlatformChanges
    }
}
