# <copyright file="config.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'validatePowerPlatformConfig' task doesn't check the Power Platform settings in the environment's configuration. The default is false.
$SkipValidatePowerPlatformConfig = _getBooleanProperty ZF_DEPLOY_PP_SKIP_VALIDATE_CONFIG $false
