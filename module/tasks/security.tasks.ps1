# <copyright file="security.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/security.properties.ps1

# Synopsis: Makes sure that the Entra ID security groups in 'entraGroups' exist. It runs in the Provision stage.
# InvokeBuild checks a task's condition before it runs the task's dependencies, so this condition can't read the configuration. 'runEnsureEntraSecurityGroups' runs only when 'checkPowerPlatformSecurity' found groups.
task ensureEntraSecurityGroups -If { !$SkipEnsureEntraSecurityGroups } -After ProvisionCore readConfiguration,checkPowerPlatformSecurity,runEnsureEntraSecurityGroups

# Synopsis: Checks the 'entraGroups', 'dataverseTeams', 'applicationUsers' and 'rolePrivileges' settings. It runs in the Init stage, before 'connectAzure' signs in, so that a mistake stops the deployment before it changes anything.
# '-Before connectAzure' makes it run before the sign-in. '-After InitCore' makes it run when 'connectAzure' is skipped, because a skipped task skips its dependencies too. The tasks in this file depend on it as well, for a run that skips the Init stage.
task checkPowerPlatformSecurity -If { !$SkipEnsureEntraSecurityGroups -or !$SkipEnsureDataverseTeams -or !$SkipEnsureApplicationUsers -or !$SkipEnsureRolePrivileges } -After InitCore -Before connectAzure readConfiguration,{

    $script:PowerPlatformSecuritySettings = $null
    $config = $script:DeploymentConfig ? $script:DeploymentConfig : @{}
    if (!$config.entraGroups -and !$config.dataverseTeams -and !$config.applicationUsers -and !$config.rolePrivileges) {
        return
    }

    # Apply the defaults and normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $schema = _getPowerPlatformConfigSchema
    $errors = [System.Collections.Generic.List[string]]::new()
    $settings = [ordered]@{}
    foreach ($name in 'entraGroups', 'dataverseTeams', 'applicationUsers', 'rolePrivileges') {
        # The function returns a list as one object, so assign it before making it an array
        $value = $config[$name] ? (_testConfigValue -Value $config[$name] -Schema $schema[$name] -Path $name -Errors $errors) : @()
        $settings[$name] = @($value)
    }

    # The Dataverse settings need the environment
    $needsEnvironment = @(
        @{ Name = 'dataverseTeams'; Skip = $SkipEnsureDataverseTeams; Things = 'teams' }
        @{ Name = 'applicationUsers'; Skip = $SkipEnsureApplicationUsers; Things = 'application users' }
        @{ Name = 'rolePrivileges'; Skip = $SkipEnsureRolePrivileges; Things = 'security roles' }
    )
    $environment = $config.ppEnvironment
    foreach ($setting in $needsEnvironment) {
        if (!$setting.Skip -and $settings[$setting.Name].Count -gt 0 -and (!$environment -or !"$($environment.domain)".Trim())) {
            $errors.Add("'$($setting.Name)' needs 'ppEnvironment.domain', to find the environment that the $($setting.Things) are in.")
        }
    }
    if ($errors.Count -gt 0) {
        throw "The security settings have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    $script:PowerPlatformSecuritySettings = @{
        Groups = $settings.entraGroups
        Teams = $settings.dataverseTeams
        ApplicationUsers = $settings.applicationUsers
        RolePrivileges = $settings.rolePrivileges
    }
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

# Synopsis: Makes sure that the Dataverse application users in 'applicationUsers' exist, are enabled, and have the security roles in the configuration. It runs in the Deploy stage, after 'importSolutions', because a user's roles may come from a solution.
task ensureApplicationUsers -If { !$SkipEnsureApplicationUsers } -After DeployCore readConfiguration,checkPowerPlatformSecurity,runEnsureApplicationUsers

# Synopsis: Signs in, and runs 'Assert-DataverseApplicationUser' for each user in 'applicationUsers', for 'ensureApplicationUsers'. It runs only when the configuration has application users.
# It depends on 'importSolutions', so that the solutions' roles exist before it gives them to the users.
task runEnsureApplicationUsers -If { $script:PowerPlatformSecuritySettings -and @($script:PowerPlatformSecuritySettings.ApplicationUsers).Count -gt 0 } initPowerPlatformSafety,connectAzure,ensurePowerPlatformEnvironment,resolvePowerPlatformEnvironment,importSolutions,{

    $environment = $script:PowerPlatformEnvironment
    foreach ($user in $script:PowerPlatformSecuritySettings.ApplicationUsers) {
        # The same name as the function's messages use
        $appId = "$($user.appId)".Trim()
        $label = "$($user.name)".Trim()
        $label = $label ? "$label ($appId)" : $appId
        $subject = "the application user '$label' in the environment '$($environment.Domain)'"

        $splat = @{
            EnvironmentUrl = $environment.Url
            ApplicationUser = $user
            Environment = $script:DeploymentConfig.ppEnvironment
            NewEnvironment = !$environment.Exists
            AllowDestructive = $PowerPlatformAllowDestructive -eq $true
            WhatIfMode = $PowerPlatformWhatIf -eq $true
        }
        try {
            $result = Assert-DataverseApplicationUser @splat
        }
        catch {
            # Report the changes that the function made before the error
            _writePowerPlatformObjectChanges -Changes $_.Exception.Data['PowerPlatformChanges'] -Subject $subject -List $PowerPlatformChanges
            throw
        }
        _writePowerPlatformObjectChanges -Changes $result.Changes -Subject $subject -Unchanged "The application user '$($result.Name)' in the environment '$($environment.Domain)' matches the configuration" -List $PowerPlatformChanges
    }
}

# Synopsis: Makes sure that the security roles in 'rolePrivileges' have the privileges in the configuration, at the depths in the configuration. It runs in the Deploy stage, after 'importSolutions', because a role or a privilege may come from a solution.
task ensureRolePrivileges -If { !$SkipEnsureRolePrivileges } -After DeployCore readConfiguration,checkPowerPlatformSecurity,runEnsureRolePrivileges

# Synopsis: Signs in, and runs 'Assert-DataverseRolePrivilege' for each role in 'rolePrivileges', for 'ensureRolePrivileges'. It runs only when the configuration has roles.
# It depends on 'importSolutions', so that the solutions' roles and tables exist before it changes the roles' privileges.
task runEnsureRolePrivileges -If { $script:PowerPlatformSecuritySettings -and @($script:PowerPlatformSecuritySettings.RolePrivileges).Count -gt 0 } initPowerPlatformSafety,connectAzure,ensurePowerPlatformEnvironment,resolvePowerPlatformEnvironment,importSolutions,{

    $environment = $script:PowerPlatformEnvironment
    foreach ($rolePrivilege in $script:PowerPlatformSecuritySettings.RolePrivileges) {
        $roleName = "$($rolePrivilege.role)".Trim()
        $subject = "the role '$roleName' in the environment '$($environment.Domain)'"

        $splat = @{
            EnvironmentUrl = $environment.Url
            RolePrivilege = $rolePrivilege
            Environment = $script:DeploymentConfig.ppEnvironment
            NewEnvironment = !$environment.Exists
            AllowDestructive = $PowerPlatformAllowDestructive -eq $true
            WhatIfMode = $PowerPlatformWhatIf -eq $true
        }
        try {
            $result = Assert-DataverseRolePrivilege @splat
        }
        catch {
            # Report the changes that the function made before the error
            _writePowerPlatformObjectChanges -Changes $_.Exception.Data['PowerPlatformChanges'] -Subject $subject -List $PowerPlatformChanges
            throw
        }
        _writePowerPlatformObjectChanges -Changes $result.Changes -Subject $subject -Unchanged "The privileges of the role '$roleName' in the environment '$($environment.Domain)' match the configuration" -List $PowerPlatformChanges
    }
}
