# <copyright file="environment.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/environment.properties.ps1

# Synopsis: Makes sure that the environment in 'ppEnvironment' exists, with the settings in the configuration, and creates it if it doesn't. It runs in the Provision stage.
# InvokeBuild checks a task's condition before it runs the task's dependencies, so this condition can't read the configuration. 'runEnsurePowerPlatformEnvironment' checks it, after 'readConfiguration' has run.
task ensurePowerPlatformEnvironment -If { !$SkipEnsurePowerPlatformEnvironment } -After ProvisionCore readConfiguration,checkEnsurePowerPlatformEnvironment,runEnsurePowerPlatformEnvironment

# Synopsis: Checks the 'ppEnvironment' settings and the properties of 'ensurePowerPlatformEnvironment'. It runs in the Init stage, before 'connectAzure' signs in, so that a mistake stops the deployment before it changes anything.
# '-Before connectAzure' makes it run before the sign-in. '-After InitCore' makes it run when 'connectAzure' is skipped, because a skipped task skips its dependencies too. 'ensurePowerPlatformEnvironment' depends on it as well, for a run that skips the Init stage.
# 'runEnsurePowerPlatformEnvironment' runs only when this task found 'ppEnvironment'.
task checkEnsurePowerPlatformEnvironment -If { !$SkipEnsurePowerPlatformEnvironment } -After InitCore -Before connectAzure readConfiguration,{

    $script:PowerPlatformEnvironmentSettings = $null
    $environment = $script:DeploymentConfig ? $script:DeploymentConfig.ppEnvironment : $null
    if (!$environment) {
        return
    }

    # Apply the defaults and normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $errors = [System.Collections.Generic.List[string]]::new()
    $environment = _testConfigValue -Value $environment -Schema (_getPowerPlatformConfigSchema).ppEnvironment -Path 'ppEnvironment' -Errors $errors
    if ($errors.Count -gt 0) {
        throw "The 'ppEnvironment' settings have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    $timeout = 0
    if (![int]::TryParse("$PowerPlatformEnvironmentTimeoutMinutes".Trim(), [ref] $timeout) -or $timeout -lt 1 -or $timeout -gt 1440) {
        throw "'PowerPlatformEnvironmentTimeoutMinutes' is '$PowerPlatformEnvironmentTimeoutMinutes'. It must be a whole number of minutes, from 1 to 1440."
    }
    $script:PowerPlatformEnvironmentSettings = @{ Environment = $environment; TimeoutMinutes = $timeout }
}

# Synopsis: Signs in, and runs 'Assert-PowerPlatformEnvironment', for 'ensurePowerPlatformEnvironment'. It runs only when 'checkEnsurePowerPlatformEnvironment' found 'ppEnvironment', so that it doesn't sign in when the extension isn't configured.
# It signs 'pac' in, because 'Assert-PowerPlatformEnvironment' creates an environment with 'pac admin create'.
task runEnsurePowerPlatformEnvironment -If { $script:PowerPlatformEnvironmentSettings } initPowerPlatformSafety,connectAzure,connectPowerPlatform,{

    $environment = $script:PowerPlatformEnvironmentSettings.Environment
    $domain = $environment.domain
    $result = Assert-PowerPlatformEnvironment -Environment $environment -TimeoutMinutes $script:PowerPlatformEnvironmentSettings.TimeoutMinutes -AllowDestructive:($PowerPlatformAllowDestructive -eq $true) -WhatIfMode:($PowerPlatformWhatIf -eq $true)
    foreach ($change in $result.Changes) {
        $PowerPlatformChanges.Add($change)
    }

    $script:PowerPlatformEnvironment = @{
        Domain = $domain
        Id = $result.Id
        Url = $result.Url
        Exists = $result.Exists
    }
    if (!$result.Exists) {
        Write-Build Yellow "What-if: would create the environment '$domain'"
    }
    elseif ($result.Changes | Where-Object Status -eq 'Changed') {
        Write-Build Green "Created the environment '$domain', at $($result.Url)"
    }
    else {
        Write-Build Green "Found the environment '$domain', at $($result.Url)"
    }
    # 'Assert-PowerPlatformEnvironment' has already warned about the differences that would stop a real run
    foreach ($change in $result.Changes | Where-Object Status -eq 'NotChanged') {
        Write-Build Yellow "Left the environment '$domain' unchanged: would $($change.Action.ToLowerInvariant()) its $($change.Description)"
    }
}

# Synopsis: Finds the URL of the environment in 'ppEnvironment', for the tasks that work in the environment. It doesn't run in a stage of its own.
# When 'ensurePowerPlatformEnvironment' has run, it uses that task's result. Otherwise it uses 'ppEnvironment.url', or looks the environment up from 'ppEnvironment.domain'.
task resolvePowerPlatformEnvironment readConfiguration,connectAzure,{

    if ($script:PowerPlatformEnvironment) {
        return
    }

    $environment = $script:DeploymentConfig ? $script:DeploymentConfig.ppEnvironment : $null
    if (!$environment -or !"$($environment.domain)".Trim()) {
        throw "The deployment needs 'ppEnvironment.domain' in the environment's configuration, to find the environment."
    }
    $domain = "$($environment.domain)".Trim()

    $url = _getPowerPlatformEnvironmentUrl -Environment $environment
    $id = $null
    if (!$url) {
        $found = _findPowerPlatformEnvironment -Domain $domain
        if (!$found) {
            throw "There's no environment with the domain '$domain' that the deployment can see. The 'ensurePowerPlatformEnvironment' task creates it, in the Provision stage."
        }
        $url = "$($found['url'])".Trim().TrimEnd('/')
        if (!$url) {
            throw "The environment '$domain' has no Dataverse database, so the deployment can't use it."
        }
        $id = $found['id']
    }

    $script:PowerPlatformEnvironment = @{ Domain = $domain; Id = $id; Url = $url; Exists = $true }
    Write-Build White "Using the environment '$domain', at $url"
}
