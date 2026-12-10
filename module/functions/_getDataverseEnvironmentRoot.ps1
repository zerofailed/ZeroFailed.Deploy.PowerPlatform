# <copyright file="_getDataverseEnvironmentRoot.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseEnvironmentRoot {
    <#
    .SYNOPSIS
        Checks the URL of a Dataverse environment, and returns its scheme and host.
    .DESCRIPTION
        Throws when the URL isn't an absolute https URL, or when it has a user name or password in it. Returns only the scheme, the host and any port, so that a path in the URL can't change where requests go. The Web API functions use the result as the root of each request URL, and as the resource for the access token.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment, such as 'https://contoso-dev.crm.dynamics.com'.
    .EXAMPLE
        _getDataverseEnvironmentRoot -EnvironmentUrl 'https://contoso-dev.crm.dynamics.com/main.aspx'

        Returns 'https://contoso-dev.crm.dynamics.com'.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl
    )

    $environment = $null
    if (![uri]::TryCreate($EnvironmentUrl.Trim(), [UriKind]::Absolute, [ref] $environment) -or $environment.Scheme -ne 'https') {
        throw "The environment URL '$EnvironmentUrl' isn't an absolute https URL, such as 'https://contoso-dev.crm.dynamics.com'."
    }
    if ($environment.UserInfo) {
        # Don't repeat the URL, which has a password in it
        throw "The environment URL has a user name or password in it. Give only the address, such as 'https://contoso-dev.crm.dynamics.com'."
    }
    $environment.GetLeftPart([UriPartial]::Authority)
}
