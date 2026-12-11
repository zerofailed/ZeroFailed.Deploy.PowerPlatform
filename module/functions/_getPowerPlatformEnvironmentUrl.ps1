# <copyright file="_getPowerPlatformEnvironmentUrl.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformEnvironmentUrl {
    <#
    .SYNOPSIS
        Gets the URL of the Dataverse environment to deploy to.
    .DESCRIPTION
        Returns 'ppEnvironment.url' from the environment's configuration, without a '/' at the end. Throws when the configuration doesn't set it, or when it isn't the https URL of an environment.

        Later, the tasks that create and find environments will look the URL up from 'ppEnvironment.domain' when the configuration doesn't set it. Until then, the configuration must set it.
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
        throw "The deployment needs the URL of the Dataverse environment. Set 'ppEnvironment.url' in the environment's configuration, such as 'https://contoso-test.crm11.dynamics.com'."
    }

    # Check the URL again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $schema = (_getPowerPlatformConfigSchema).ppEnvironment.Properties.url
    if ($url -cnotmatch "^(?:$($schema.Pattern))$") {
        throw "'ppEnvironment.url' is '$url'. It must be $($schema.PatternDescription)."
    }

    return $url.TrimEnd('/')
}
