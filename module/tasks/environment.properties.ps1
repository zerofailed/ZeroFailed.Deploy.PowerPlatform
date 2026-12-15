# <copyright file="environment.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'ensurePowerPlatformEnvironment' task doesn't check or create the environment in 'ppEnvironment'. Later tasks then look the environment up. The default is false.
$SkipEnsurePowerPlatformEnvironment = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_ENVIRONMENT $false

# Synopsis: The longest time for 'pac admin create' to wait for a new environment, in minutes, from 1 to 1440. The default is 60.
$PowerPlatformEnvironmentTimeoutMinutes = property ZF_DEPLOY_PP_ENVIRONMENT_TIMEOUT_MINUTES 60
