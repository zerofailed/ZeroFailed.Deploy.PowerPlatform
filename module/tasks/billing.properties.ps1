# <copyright file="billing.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'ensurePowerPlatformBillingPolicy' task doesn't check or create the billing policy in 'ppBillingPolicy', or link the environment to it. The default is false.
$SkipEnsurePowerPlatformBillingPolicy = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_BILLING_POLICY $false
