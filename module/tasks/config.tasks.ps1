# <copyright file="config.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/config.properties.ps1

# Synopsis: Checks the Power Platform settings in the environment's configuration, and reports every problem in one error. It runs in the Init stage, straight after 'readConfiguration', and before 'connectAzure' signs in.
# '-Before connectAzure' makes it run before the sign-in. '-After InitCore' makes it run when 'connectAzure' is skipped, because a skipped task skips its dependencies too.
task validatePowerPlatformConfig -If { !$SkipValidatePowerPlatformConfig -and !$SkipReadConfiguration } -After InitCore -Before connectAzure readConfiguration,{
    $script:DeploymentConfig = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $script:DeploymentConfig -EnvironmentName $EnvironmentName
    Write-Build Green "Checked the Power Platform settings in the configuration$($EnvironmentName ? " for the environment '$EnvironmentName'" : ''), and found no problems"
}
