# <copyright file="_resolvePowerPlatformChangeMode.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _resolvePowerPlatformChangeMode {
    <#
    .SYNOPSIS
        Decides whether the deployment makes a change, only reports it, or must stop.
    .DESCRIPTION
        Every task that changes Power Platform asks this function first. It applies the what-if mode and the production guards in one place, and returns one of these:

        - 'Apply': make the change.
        - 'WhatIf': don't make the change, and report it as a change that the deployment would make.
        - 'Report': don't make the change, and report it as a difference that the deployment leaves as it is.
        - 'Blocked': only in what-if mode. Don't make the change, and report that a real run would stop at it.

        Make the change only when the function returns 'Apply'.

        The function applies these rules, in this order:

        1. A change to the environment itself (Kind 'EnvironmentSetting'), such as creating it or changing its type, region or language, gives 'Report' when 'ppEnvironment.adoptExisting' is true. The deployment never creates or reconfigures an environment that it adopted.
        2. An operation that replaces a whole environment (Kind 'OverwriteEnvironment'), such as copying another environment over it, throws when 'ppEnvironment.isProduction' is true, even in what-if mode. The deployment never overwrites a production environment.
        3. An operation that can't be undone (Kind 'Destructive' or 'OverwriteEnvironment') needs -AllowDestructive. Without it, the function throws. In what-if mode, it writes a warning instead and gives 'Blocked', so that a what-if run lists the changes after it too.
        4. Otherwise, the function gives 'WhatIf' in what-if mode, and 'Apply' when it isn't.

        _getPowerPlatformEnvironmentSafety reads 'isProduction' and 'adoptExisting'. It throws when they aren't $true or $false, and counts an environment whose 'type' is 'Production' as production.
    .PARAMETER Kind
        The kind of operation: 'Change', 'EnvironmentSetting', 'Destructive' or 'OverwriteEnvironment'.
    .PARAMETER Operation
        What the operation does, for the messages, such as "copy 'contoso-prod' over 'contoso-test'". It follows 'to' in the messages, so start it with a verb.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration. When it's $null, the environment counts as neither production nor adopted.
    .PARAMETER AllowDestructive
        Whether 'PowerPlatformAllowDestructive' is true.
    .PARAMETER WhatIfMode
        Whether 'PowerPlatformWhatIf' is true.
    .EXAMPLE
        $mode = _resolvePowerPlatformChangeMode -Kind EnvironmentSetting -Operation "create the environment 'contoso-test'" -Environment $DeploymentConfig.ppEnvironment -AllowDestructive $PowerPlatformAllowDestructive -WhatIfMode $PowerPlatformWhatIf

        Returns 'Report' when the environment is adopted, 'WhatIf' in what-if mode, and 'Apply' otherwise.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('Change', 'EnvironmentSetting', 'Destructive', 'OverwriteEnvironment')]
        [string] $Kind,

        [Parameter(Mandatory)]
        [string] $Operation,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter(Mandatory)]
        [bool] $AllowDestructive,

        [Parameter(Mandatory)]
        [bool] $WhatIfMode
    )

    $safety = _getPowerPlatformEnvironmentSafety -Environment $Environment
    $isProduction = $safety.IsProduction
    $isAdopted = $safety.IsAdopted

    if ($Kind -eq 'EnvironmentSetting' -and $isAdopted) {
        return 'Report'
    }

    if ($Kind -eq 'OverwriteEnvironment' -and $isProduction) {
        throw "The deployment can't $Operation, because it never overwrites a production environment ('ppEnvironment.isProduction' is true, or 'ppEnvironment.type' is 'Production')."
    }

    if ($Kind -in 'Destructive', 'OverwriteEnvironment' -and !$AllowDestructive) {
        $message = "The deployment can't $Operation unless 'PowerPlatformAllowDestructive' is true, because the change can't be undone."
        if ($WhatIfMode) {
            Write-Warning "$message A real run would stop here."
            return 'Blocked'
        }
        throw $message
    }

    return $WhatIfMode ? 'WhatIf' : 'Apply'
}
