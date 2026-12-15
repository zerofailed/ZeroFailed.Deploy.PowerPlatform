# <copyright file="_getPowerPlatformEnvironmentUrl.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformEnvironmentUrl {
    <#
    .SYNOPSIS
        Gets the URL of the Dataverse environment from the configuration, if it gives one.
    .DESCRIPTION
        Returns 'ppEnvironment.url' from the environment's configuration, without a '/' at the end, or $null when the configuration doesn't set it. Throws when it isn't the https URL of an environment, or when it doesn't start with 'https://<domain>.' for the configured 'ppEnvironment.domain'.

        When the configuration doesn't set the URL, the 'resolvePowerPlatformEnvironment' task looks it up from 'ppEnvironment.domain'.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration.
    .EXAMPLE
        _getPowerPlatformEnvironmentUrl -Environment $DeploymentConfig.ppEnvironment

        Returns 'https://contoso-test.crm11.dynamics.com'.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment
    )

    $url = $null -ne $Environment ? "$($Environment['url'])".Trim() : ''
    if (!$url) {
        return $null
    }

    # Check the URL again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $schema = (_getPowerPlatformConfigSchema).ppEnvironment.Properties.url
    if ($url -cnotmatch "^(?:$($schema.Pattern))$") {
        throw "'ppEnvironment.url' is '$url'. It must be $($schema.PatternDescription)."
    }
    # The tasks find and name the environment by its domain, so a URL of another environment would send changes to the wrong one
    $domain = "$($Environment['domain'])".Trim()
    if ($domain -and $url -notlike "https://$([WildcardPattern]::Escape($domain)).*") {
        throw "'ppEnvironment.url' must start with 'https://$domain.', because 'ppEnvironment.domain' is '$domain'."
    }

    return $url.TrimEnd('/')
}
