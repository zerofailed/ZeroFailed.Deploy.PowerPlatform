# <copyright file="safety.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the deployment reports the changes that it would make to Power Platform, and makes none. Either the environment variable or a '-PowerPlatformWhatIf' switch on the deployment script turns it on. The default is false.
# InvokeBuild's 'property' looks for a variable named after the environment variable, so it would ignore a 'PowerPlatformWhatIf' parameter of the deployment script. Keep that value when it's true.
$PowerPlatformWhatIf = ($PowerPlatformWhatIf -eq $true) -or (_getBooleanProperty ZF_DEPLOY_PP_WHAT_IF $false)

# Synopsis: When true, the deployment can run operations that can't be undone, such as copying one environment over another. It never overwrites a production environment, whatever this property says. The default is false.
$PowerPlatformAllowDestructive = _getBooleanProperty ZF_DEPLOY_PP_ALLOW_DESTRUCTIVE $false

# The changes that the deployment made, would make, or left unchanged, as records from _newPowerPlatformChange. The tasks that change Power Platform add to it, and 'initPowerPlatformSafety' lists it at the end of the run. It isn't a setting.
$PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
