# <copyright file="_getPowerPlatformAccessToken.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformAccessToken {
    <#
    .SYNOPSIS
        Gets an access token for a Power Platform resource, such as a Dataverse environment, from the Azure sign-in.
    .DESCRIPTION
        Uses Get-AzAccessToken, so it needs an Azure sign-in, which the 'connectAzure' task makes. No other module is needed.

        The function keeps each token in memory until 5 minutes before it expires, so that each request doesn't ask Azure for a new one. It keeps a separate token for each Azure account and tenant, so that a new sign-in never reuses a token for the previous identity. It never writes a token to the log.
    .PARAMETER ResourceUrl
        The resource to get a token for. For a Dataverse environment, it's the environment URL, such as 'https://contoso-dev.crm.dynamics.com'. Case and a trailing '/' don't matter.
    .EXAMPLE
        $token = _getPowerPlatformAccessToken -ResourceUrl 'https://contoso-dev.crm.dynamics.com'

        Returns a token for the Web API of that environment.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [string] $ResourceUrl
    )

    $resource = $ResourceUrl.Trim().TrimEnd('/').ToLowerInvariant()
    $signInError = "Couldn't get an access token for '$resource'. The deployment gets tokens from the Azure sign-in, which the 'connectAzure' task makes. Error:"
    try {
        $context = Get-AzContext -ErrorAction SilentlyContinue
    }
    catch {
        # For example, Az.Accounts isn't installed
        throw "$signInError $($_.Exception.Message)"
    }
    $key = "$($context.Account.Id)|$($context.Tenant.Id)|$resource"
    if ($null -eq $script:PowerPlatformAccessTokens) {
        $script:PowerPlatformAccessTokens = @{}
    }

    $cached = $script:PowerPlatformAccessTokens[$key]
    if ($cached -and $cached.ExpiresOn -gt [DateTimeOffset]::UtcNow.AddMinutes(5)) {
        return $cached.Token
    }

    try {
        $accessToken = Get-AzAccessToken -ResourceUrl $resource -AsSecureString -ErrorAction Stop -WarningAction SilentlyContinue
    }
    catch {
        throw "$signInError $($_.Exception.Message)"
    }

    $token = [System.Net.NetworkCredential]::new('', $accessToken.Token).Password
    $script:PowerPlatformAccessTokens[$key] = @{ Token = $token; ExpiresOn = [DateTimeOffset] $accessToken.ExpiresOn }
    $token
}
