# <copyright file="security.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/properties.helpers.ps1

# Synopsis: When true, the 'ensureEntraSecurityGroups' task doesn't check or create the security groups in 'entraGroups'. The default is false.
$SkipEnsureEntraSecurityGroups = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_ENTRA_GROUPS $false

# Synopsis: When true, the deployment only finds the security groups in 'entraGroups', and never creates or changes them, so its identity only needs permission to read groups. A missing group stops the run. The default is false.
$EntraGroupsLookupOnly = _getBooleanProperty ZF_DEPLOY_PP_ENTRA_GROUPS_LOOKUP_ONLY $false

# Synopsis: When true, the 'ensureDataverseTeams' task doesn't check or create the group teams in 'dataverseTeams'. The default is false.
$SkipEnsureDataverseTeams = _getBooleanProperty ZF_DEPLOY_PP_SKIP_ENSURE_TEAMS $false
