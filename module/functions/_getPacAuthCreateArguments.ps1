# <copyright file="_getPacAuthCreateArguments.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPacAuthCreateArguments {
    <#
    .SYNOPSIS
        Builds the arguments of 'pac auth create' for an auth mode.
    .DESCRIPTION
        Returns the arguments that create a named 'pac' authentication profile with the given auth mode. The mode must be one that '_resolvePowerPlatformAuthMode' returns, other than 'Existing', which creates no profile.

        - 'DeviceCode' adds '--deviceCode'. 'Interactive' adds no flag, so 'pac' opens a browser.
        - 'GitHubFederated' and 'AzureDevOpsFederated' add their flag, '--tenant' and '--applicationId'.
        - 'ManagedIdentity' adds '--managedIdentity', and '--applicationId' for a user-assigned identity. It doesn't add '--tenant', because the identity belongs to one tenant.

        The function adds '--applicationId' only for the modes that sign in as an application, because a person signs in with 'DeviceCode' and 'Interactive'.
    .PARAMETER AuthMode
        The auth mode.
    .PARAMETER ProfileName
        The name of the profile to create. At most 30 characters.
    .PARAMETER TenantId
        The ID of the Microsoft Entra tenant.
    .PARAMETER ClientId
        The application (client) ID of the service principal or managed identity.
    .EXAMPLE
        _getPacAuthCreateArguments -AuthMode GitHubFederated -ProfileName zf-deploy -TenantId $tenantId -ClientId $clientId

        Returns @('auth', 'create', '--name', 'zf-deploy', '--githubFederated', '--tenant', $tenantId, '--applicationId', $clientId).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('DeviceCode', 'Interactive', 'GitHubFederated', 'AzureDevOpsFederated', 'ManagedIdentity')]
        [string] $AuthMode,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $ProfileName,

        [Parameter()]
        [string] $TenantId,

        [Parameter()]
        [string] $ClientId
    )

    if (!$ProfileName.Trim() -or $ProfileName.Length -gt 30) {
        throw "The 'pac' profile name '$ProfileName' must have from 1 to 30 characters. Set 'PowerPlatformAuthProfileName'."
    }

    $modeFlags = @{
        DeviceCode = '--deviceCode'
        Interactive = $null
        GitHubFederated = '--githubFederated'
        AzureDevOpsFederated = '--azureDevOpsFederated'
        ManagedIdentity = '--managedIdentity'
    }

    $arguments = @('auth', 'create', '--name', $ProfileName)
    if ($modeFlags[$AuthMode]) { $arguments += $modeFlags[$AuthMode] }
    if ($TenantId -and $AuthMode -ne 'ManagedIdentity') { $arguments += '--tenant', $TenantId }
    if ($ClientId -and $AuthMode -notin 'DeviceCode', 'Interactive') { $arguments += '--applicationId', $ClientId }

    return $arguments
}
