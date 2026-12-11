# <copyright file="solution.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'importSolutions' task doesn't import the solutions in 'ppSolutions'. The default is false.
$SkipImportSolutions = _getBooleanProperty ZF_DEPLOY_PP_SKIP_IMPORT_SOLUTIONS $false

# Synopsis: The folder with the solutions that ZeroFailed.Build.PowerPlatform packed, with a folder for each solution. A relative path is relative to the deployment script's folder. The default is '_packages/powerplatform'.
$PowerPlatformSolutionArtifactsPath = property ZF_DEPLOY_PP_SOLUTION_ARTIFACTS_PATH "_packages/powerplatform"

# Synopsis: The longest time to wait for each solution's import to finish, in minutes, from 1 to 1440. The default is 60.
$PowerPlatformImportTimeoutMinutes = property ZF_DEPLOY_PP_IMPORT_TIMEOUT_MINUTES 60

# Synopsis: The folder with the deployment settings files, one for each environment, called '<EnvironmentName>.json'. Each gives the values of the solutions' environment variables and connection references in that environment. A relative path is relative to the deployment script's folder. The default is 'deploymentSettings'.
$PowerPlatformDeploymentSettingsPath = property ZF_DEPLOY_PP_DEPLOYMENT_SETTINGS_PATH "deploymentSettings"
