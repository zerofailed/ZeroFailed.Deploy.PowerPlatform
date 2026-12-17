# <copyright file="test.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'testPowerPlatformEnvironment' task doesn't run the smoke tests in 'smokeTests'. The default is false.
$SkipPowerPlatformSmokeTests = _getBooleanProperty ZF_DEPLOY_PP_SKIP_SMOKE_TESTS $false
