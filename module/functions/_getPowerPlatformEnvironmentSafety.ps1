# <copyright file="_getPowerPlatformEnvironmentSafety.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformEnvironmentSafety {
    <#
    .SYNOPSIS
        Reads whether the environment is production, and whether it's adopted, from its configuration.
    .DESCRIPTION
        Returns a hashtable with two keys, IsProduction and IsAdopted, for the safeguards to use.

        The environment is production when 'isProduction' is $true, and also when 'type' is 'Production', so that a configuration that missed the check of 'validatePowerPlatformConfig' is still protected. The function finds the names in any case, and ignores spaces around the type. It's adopted when 'adoptExisting' is $true.

        Confirm-PowerPlatformDeploymentConfig turns both settings into $true or $false. When it hasn't run, a setting can still be text, such as 'yes'. The function throws for any value other than $true, $false or $null, rather than guess, because a wrong guess could remove a safeguard.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration. When it's $null, the environment is neither production nor adopted.
    .EXAMPLE
        $safety = _getPowerPlatformEnvironmentSafety -Environment $DeploymentConfig.ppEnvironment

        Returns @{ IsProduction = $true; IsAdopted = $false } for a production environment that the deployment created.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment
    )

    $flags = @{ IsProduction = 'isProduction'; IsAdopted = 'adoptExisting' }
    $result = @{ IsProduction = $false; IsAdopted = $false }
    if ($null -eq $Environment) {
        return $result
    }

    # Look the names up in any case, because a dictionary from 'ConvertFrom-Json -AsHashtable' is case-sensitive
    $read = { param ($name) $Environment.Keys | Where-Object { $_ -eq $name } | Select-Object -First 1 | ForEach-Object { $Environment[$_] } }

    foreach ($key in $flags.Keys) {
        $value = & $read $flags[$key]
        if ($null -ne $value -and $value -isnot [bool]) {
            throw "'ppEnvironment.$($flags[$key])' is '$value', but the deployment's safeguards need `$true or `$false. Let the 'validatePowerPlatformConfig' task check the configuration, or set the value to `$true or `$false."
        }
        $result[$key] = $value -eq $true
    }
    if ("$(& $read 'type')".Trim() -eq 'Production') {
        $result.IsProduction = $true
    }

    return $result
}
