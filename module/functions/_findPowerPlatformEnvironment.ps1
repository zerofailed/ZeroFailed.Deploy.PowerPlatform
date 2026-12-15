# <copyright file="_findPowerPlatformEnvironment.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _findPowerPlatformEnvironment {
    <#
    .SYNOPSIS
        Finds the environment with a domain, through the Power Platform API.
    .DESCRIPTION
        The domain is the first part of the environment's Dataverse URL, such as 'contoso-test' in 'https://contoso-test.crm11.dynamics.com'. The function lists the environments, and returns the one with that domain name, as a dictionary with the API's properties, such as 'id', 'displayName', 'type', 'geo', 'url' and 'domainName'. It returns $null when there is none. It ignores case, and throws when it finds more than one. It compares the domains itself, rather than asking the API to filter the list.

        With -NumberedCopies, the function returns every environment whose domain is the given domain followed by a number, such as 'contoso-test1'. 'pac admin create' gives a new environment such a domain when another environment already uses the domain.

        The list holds only the environments that the signed-in identity can see. An environment that exists, but that the identity can't see, looks the same as one that doesn't exist.
    .PARAMETER Domain
        The environment's domain name.
    .PARAMETER NumberedCopies
        Return the environments whose domain is the given domain followed by a number, as a list.
    .EXAMPLE
        _findPowerPlatformEnvironment -Domain contoso-test

        Returns the environment 'contoso-test', or $null.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Domain,

        [Parameter()]
        [switch] $NumberedCopies
    )

    # The API returns the list as one array, so assign it before filtering it
    $list = _invokePowerPlatformApi -Method GET -Path 'environmentmanagement/environments' -All
    $environments = @($list | Where-Object { $_ -is [System.Collections.IDictionary] })
    if ($NumberedCopies) {
        $pattern = "^$([regex]::Escape($Domain))[0-9]+$"
        return , @($environments | Where-Object { "$($_['domainName'])" -match $pattern })
    }

    $found = @($environments | Where-Object { "$($_['domainName'])" -eq $Domain })
    if ($found.Count -gt 1) {
        throw "The Power Platform API lists $($found.Count) environments with the domain '$Domain': $(($found | ForEach-Object { "'$($_['id'])'" }) -join ', '). The deployment can't tell which one to use."
    }
    return $found ? $found[0] : $null
}
