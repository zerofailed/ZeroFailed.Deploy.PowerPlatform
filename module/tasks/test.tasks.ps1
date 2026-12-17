# <copyright file="test.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/test.properties.ps1

# Synopsis: Checks that the tables and apps in 'smokeTests' exist in the environment, and that each table's records can be read. It runs in the Test stage, and fails the deployment when a check fails.
# InvokeBuild checks a task's condition before it runs the task's dependencies, so this condition can't read the configuration. 'runPowerPlatformSmokeTests' runs only when 'checkPowerPlatformSmokeTests' found checks to make.
task testPowerPlatformEnvironment -If { !$SkipPowerPlatformSmokeTests } -After TestCore readConfiguration,checkPowerPlatformSmokeTests,runPowerPlatformSmokeTests

# Synopsis: Checks the 'smokeTests' setting. It runs in the Init stage, before 'connectAzure' signs in, so that a mistake stops the deployment before it changes anything.
# '-Before connectAzure' makes it run before the sign-in. '-After InitCore' makes it run when 'connectAzure' is skipped, because a skipped task skips its dependencies too. 'testPowerPlatformEnvironment' depends on it as well, for a run of the Test stage on its own.
task checkPowerPlatformSmokeTests -If { !$SkipPowerPlatformSmokeTests } -After InitCore -Before connectAzure readConfiguration,{

    $script:PowerPlatformSmokeTestSettings = $null
    $config = $script:DeploymentConfig ? $script:DeploymentConfig : @{}
    if (!$config.smokeTests) {
        return
    }

    # Apply the defaults and normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $errors = [System.Collections.Generic.List[string]]::new()
    $settings = _testConfigValue -Value $config.smokeTests -Schema (_getPowerPlatformConfigSchema).smokeTests -Path 'smokeTests' -Errors $errors
    $tables = $settings ? @($settings.tables | Where-Object { $_ }) : @()
    $apps = $settings ? @($settings.apps | Where-Object { $_ }) : @()
    # Read the lists from the raw setting too, so that this problem is reported with any others in it
    $hasChecks = $tables.Count -gt 0 -or $apps.Count -gt 0 -or $config.smokeTests.tables -or $config.smokeTests.apps
    if ($hasChecks -and (!$config.ppEnvironment -or !"$($config.ppEnvironment.domain)".Trim())) {
        $errors.Add("'smokeTests' needs 'ppEnvironment.domain', to find the environment to test.")
    }
    if ($errors.Count -gt 0) {
        throw "The 'smokeTests' settings have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }
    if ($tables.Count -gt 0 -or $apps.Count -gt 0) {
        $script:PowerPlatformSmokeTestSettings = @{ Tables = $tables; Apps = $apps }
    }
}

# Synopsis: Signs in, and runs 'Invoke-DataverseSmokeTest', for 'testPowerPlatformEnvironment'. It runs only when 'smokeTests' lists tables or apps.
# It doesn't depend on 'importSolutions', so that the Test stage can run on its own against an environment that was deployed before. In what-if mode, a failed check is a warning, because the run didn't import the solutions.
task runPowerPlatformSmokeTests -If { $script:PowerPlatformSmokeTestSettings } connectAzure,resolvePowerPlatformEnvironment,{

    $environment = $script:PowerPlatformEnvironment
    $place = "the environment '$($environment.Domain)'"
    $whatIf = $PowerPlatformWhatIf -eq $true
    if (!$environment.Exists) {
        if (!$whatIf) {
            throw "The environment '$($environment.Domain)' doesn't exist, so the smoke tests can't run."
        }
        Write-Build Yellow "What-if: $place doesn't exist yet, so the smoke tests can't run"
        return
    }

    $settings = $script:PowerPlatformSmokeTestSettings
    # The function returns a list as one object, so assign it before making it an array
    $list = Invoke-DataverseSmokeTest -EnvironmentUrl $environment.Url -Tables $settings.Tables -Apps $settings.Apps
    $results = @($list)
    foreach ($result in $results) {
        Write-Build ($result.Passed ? 'Green' : 'Red') "$($result.Passed ? 'Passed' : 'Failed'): $($result.Message)"
    }

    $failed = @($results | Where-Object { !$_.Passed })
    if ($failed.Count -eq 0) {
        Write-Build Green "All $($results.Count) smoke tests passed in $place"
        return
    }
    $message = "$($failed.Count) of $($results.Count) smoke tests failed in ${place}:`n$(($failed | ForEach-Object { "- $($_.Message)" }) -join "`n")"
    if ($whatIf) {
        Write-Warning "$message`nIn what-if mode, the run didn't import the solutions, so a real run may pass."
        return
    }
    throw $message
}
