# <copyright file="safety.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/safety.properties.ps1

# Synopsis: Says which safeguards apply to this run, and lists the Power Platform changes at the end of the run, even when it fails. It runs in the Init stage, after 'validatePowerPlatformConfig'. Tasks that change Power Platform also list it as a dependency, so that it runs when they run on their own.
task initPowerPlatformSafety -After InitCore validatePowerPlatformConfig,{

    $safety = _getPowerPlatformEnvironmentSafety -Environment ($script:DeploymentConfig ? $script:DeploymentConfig.ppEnvironment : $null)
    if ($PowerPlatformWhatIf) {
        Write-Build Yellow "What-if mode: the deployment reports the changes that it would make to Power Platform, and makes none."
    }
    if ($safety.IsProduction) {
        Write-Build Yellow "This is a production environment. The deployment never overwrites it."
    }
    if ($safety.IsAdopted) {
        Write-Build Yellow "The environment is adopted. The deployment never creates it or changes its type, region or language, and reports any differences from the configuration."
    }
    if ($PowerPlatformAllowDestructive) {
        Write-Warning "'PowerPlatformAllowDestructive' is true, so the deployment can run operations that can't be undone."
    }

    # InvokeBuild runs the exit actions in the deployment script's scope, so the action can read the list
    Register-OnExitAction {
        _getPowerPlatformChangeSummary -Changes $PowerPlatformChanges.ToArray() | ForEach-Object { Write-Build White $_ }
    }
}
