# <copyright file="pac.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'ensurePacCli' task doesn't check for, or install, the Power Platform CLI ('pac').
$SkipEnsurePacCli = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_PAC_CLI $false

# Synopsis: The oldest version of the Power Platform CLI that the deployment accepts. The deployment fails if the installed version is older.
$PacCliMinimumVersion = property ZF_DEPLOY_PP_PAC_CLI_MINIMUM_VERSION "2.16.1"

# Synopsis: The version of the Power Platform CLI to install when it isn't already installed. When empty, the latest version is installed.
$PacCliVersion = property ZF_DEPLOY_PP_PAC_CLI_VERSION ""
