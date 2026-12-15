# <copyright file="billing.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/billing.properties.ps1

# Synopsis: Makes sure that the pay-as-you-go billing policy in 'ppBillingPolicy' exists and is enabled, and that the environment in 'ppEnvironment' is linked to it. It runs in the Provision stage.
# InvokeBuild checks a task's condition before it runs the task's dependencies, so this condition can't read the configuration. 'runEnsurePowerPlatformBillingPolicy' runs only when 'checkPowerPlatformBillingPolicy' found 'ppBillingPolicy'.
task ensurePowerPlatformBillingPolicy -If { !$SkipEnsurePowerPlatformBillingPolicy } -After ProvisionCore readConfiguration,checkPowerPlatformBillingPolicy,runEnsurePowerPlatformBillingPolicy

# Synopsis: Checks the 'ppBillingPolicy' settings. It runs in the Init stage, before 'connectAzure' signs in, so that a mistake stops the deployment before it changes anything.
# '-Before connectAzure' makes it run before the sign-in. '-After InitCore' makes it run when 'connectAzure' is skipped, because a skipped task skips its dependencies too. 'ensurePowerPlatformBillingPolicy' depends on it as well, for a run that skips the Init stage.
task checkPowerPlatformBillingPolicy -If { !$SkipEnsurePowerPlatformBillingPolicy } -After InitCore -Before connectAzure readConfiguration,{

    $script:PowerPlatformBillingPolicySettings = $null
    $policy = $script:DeploymentConfig ? $script:DeploymentConfig.ppBillingPolicy : $null
    if (!$policy) {
        return
    }

    # Apply the defaults and normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $schema = _getPowerPlatformConfigSchema
    $errors = [System.Collections.Generic.List[string]]::new()
    $policy = _testConfigValue -Value $policy -Schema $schema.ppBillingPolicy -Path 'ppBillingPolicy' -Errors $errors
    if (!$errors.Count -and !$policy.subscriptionId) {
        # The subscription that ZeroFailed.Deploy.Azure deploys to
        $policy.subscriptionId = _testConfigValue -Value $script:DeploymentConfig.azureSubscriptionId -Schema $schema.ppBillingPolicy.Properties.subscriptionId -Path 'azureSubscriptionId' -Errors $errors
        if (!$errors.Count -and !$policy.subscriptionId) {
            $errors.Add("'ppBillingPolicy.subscriptionId' is required, because the configuration has no 'azureSubscriptionId'.")
        }
    }

    $environment = $script:DeploymentConfig.ppEnvironment
    $type = $environment ? "$($environment.type)".Trim() : ''
    if (!$environment -or !"$($environment.domain)".Trim()) {
        $errors.Add("'ppBillingPolicy' needs 'ppEnvironment.domain', to find the environment to link to the policy.")
    }
    elseif ($type -and $type -notin 'Production', 'Sandbox') {
        $errors.Add("'ppBillingPolicy' can't be used with a '$type' environment. Only production and sandbox environments can use pay-as-you-go billing.")
    }
    if ($errors.Count -gt 0) {
        throw "The 'ppBillingPolicy' settings have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    $script:PowerPlatformBillingPolicySettings = $policy
}

# Synopsis: Signs in, and runs 'Assert-PowerPlatformBillingPolicy' and 'Assert-PowerPlatformBillingPolicyLink', for 'ensurePowerPlatformBillingPolicy'. It runs only when the configuration has 'ppBillingPolicy'.
# It depends on 'ensurePowerPlatformEnvironment', so that the environment exists before the task links it. When that task is skipped, 'resolvePowerPlatformEnvironment' looks the environment up.
task runEnsurePowerPlatformBillingPolicy -If { $script:PowerPlatformBillingPolicySettings } initPowerPlatformSafety,connectAzure,ensurePowerPlatformEnvironment,resolvePowerPlatformEnvironment,{

    $settings = $script:PowerPlatformBillingPolicySettings
    $safeguards = @{
        Environment = $script:DeploymentConfig.ppEnvironment
        AllowDestructive = $PowerPlatformAllowDestructive -eq $true
        WhatIfMode = $PowerPlatformWhatIf -eq $true
    }

    $environment = $script:PowerPlatformEnvironment
    if ($environment.Exists -and !$environment.Id) {
        # 'resolvePowerPlatformEnvironment' took the URL from the configuration, so it didn't read the environment's ID
        $found = _findPowerPlatformEnvironment -Domain $environment.Domain
        if (!$found -or !"$($found['id'])") {
            throw "There's no environment with the domain '$($environment.Domain)' that the deployment can see, so it can't link the environment to the billing policy '$($settings.name)'. Check that the deployment's identity can see the environment."
        }
        $environment.Id = $found['id']
    }

    $policy = Assert-PowerPlatformBillingPolicy -BillingPolicy $settings -EnvironmentId $environment.Id -Domain $environment.Domain @safeguards
    foreach ($change in $policy.Changes) {
        $PowerPlatformChanges.Add($change)
    }
    if (!$policy.Exists) {
        Write-Build Yellow "What-if: would create the billing policy '$($policy.Name)'"
    }
    elseif ($policy.Changes | Where-Object { $_.Action -eq 'Create' -and $_.Status -eq 'Changed' }) {
        Write-Build Green "Created the billing policy '$($policy.Name)'"
    }
    elseif ($policy.Changes | Where-Object Status -eq 'WouldStop') {
        # 'Assert-PowerPlatformBillingPolicy' has already warned about each difference
        Write-Build Yellow "What-if: a real run would stop at the billing policy '$($policy.Name)', because its settings differ from the configuration"
    }
    else {
        Write-Build Green "Found the billing policy '$($policy.Name)'"
    }
    foreach ($change in $policy.Changes | Where-Object Action -eq 'Update') {
        switch ($change.Status) {
            'Changed' { Write-Build Green "Updated the billing policy '$($policy.Name)': $($change.Description)" }
            'WouldChange' { Write-Build Yellow "What-if: would update the billing policy '$($policy.Name)': $($change.Description)" }
        }
    }

    $link = Assert-PowerPlatformBillingPolicyLink -BillingPolicyId $policy.Id -BillingPolicyName $policy.Name -EnvironmentId $environment.Id -Domain $environment.Domain @safeguards
    foreach ($change in $link.Changes) {
        $PowerPlatformChanges.Add($change)
        switch ($change.Status) {
            'Changed' { Write-Build Green "Linked the environment '$($environment.Domain)' to the billing policy '$($policy.Name)'" }
            'WouldChange' { Write-Build Yellow "What-if: would link the environment '$($environment.Domain)' to the billing policy '$($policy.Name)'" }
        }
    }
    if (!$link.Changes) {
        Write-Build Green "The environment '$($environment.Domain)' is linked to the billing policy '$($policy.Name)'"
    }
}
