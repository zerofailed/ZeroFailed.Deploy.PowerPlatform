# <copyright file="_getDataverseEnvironmentLocale.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseEnvironmentLocale {
    <#
    .SYNOPSIS
        Reads the base language and currency of a Dataverse environment.
    .DESCRIPTION
        The Power Platform API doesn't return an environment's language or currency, so the function reads them from the environment's 'organization' record, through the Dataverse Web API. Returns a hashtable with:

        - Language: the base language code (LCID), such as 1033.
        - Currency: the ISO code of the base currency, such as 'USD'.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment.
    .EXAMPLE
        _getDataverseEnvironmentLocale -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com'

        Returns @{ Language = 2057; Currency = 'GBP' }, for example.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl
    )

    $organizations = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "organizations?`$select=languagecode&`$expand=basecurrencyid(`$select=isocurrencycode)"
    $organization = $organizations -is [System.Collections.IDictionary] ? @($organizations['value'])[0] : $null
    if ($organization -isnot [System.Collections.IDictionary]) {
        throw "The Dataverse Web API of $EnvironmentUrl returned no organization record, so the deployment can't check the environment's language and currency."
    }
    $currency = $organization['basecurrencyid']
    return @{
        Language = $organization['languagecode']
        Currency = $currency -is [System.Collections.IDictionary] ? $currency['isocurrencycode'] : $null
    }
}
