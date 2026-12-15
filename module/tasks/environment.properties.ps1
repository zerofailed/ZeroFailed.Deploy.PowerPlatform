# <copyright file="environment.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'ensurePowerPlatformEnvironment' task doesn't check or create the environment in 'ppEnvironment'. Later tasks then look the environment up. The default is false.
$SkipEnsurePowerPlatformEnvironment = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_ENVIRONMENT $false

# Synopsis: The longest time for 'pac admin create' to wait for a new environment, in minutes, from 1 to 1440. The default is 60.
$PowerPlatformEnvironmentTimeoutMinutes = property ZF_DEPLOY_PP_ENVIRONMENT_TIMEOUT_MINUTES 60

# Synopsis: When true, the 'ensurePowerPlatformManagedEnvironment' task doesn't turn Managed Environments on or off. The default is false.
$SkipEnsurePowerPlatformManagedEnvironment = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_MANAGED_ENVIRONMENT $false

# Synopsis: When true, the 'ensureDataverseAuditSettings' task doesn't change the environment's audit settings. The default is false.
$SkipEnsureDataverseAuditSettings = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_AUDIT_SETTINGS $false
