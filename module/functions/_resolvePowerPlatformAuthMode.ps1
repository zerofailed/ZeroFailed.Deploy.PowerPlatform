# <copyright file="_resolvePowerPlatformAuthMode.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _resolvePowerPlatformAuthMode {
    <#
    .SYNOPSIS
        Chooses how to sign 'pac' in, and checks that the mode has the settings it needs.
    .DESCRIPTION
        Returns the auth mode to use. A mode other than 'Auto' is returned as it is, after the function checks its settings. For 'Auto', the function chooses a mode from where the deployment runs:

        - In GitHub Actions ('GITHUB_ACTIONS' is 'true'): 'GitHubFederated'.
        - In Azure Pipelines ('TF_BUILD' is 'True'): 'AzureDevOpsFederated'.
        - In another CI system: the function throws, because a sign-in that needs a person can't work there. The function recognises 'CI' set to 'true' or '1', and the variables that Jenkins, TeamCity, Buildkite and AWS CodeBuild set.
        - On a local computer: 'DeviceCode', which works in a dev container without a browser.

        The federated modes need a tenant ID, a client ID and a way to request an OIDC token, however they're chosen. In GitHub Actions, the job needs the permission 'id-token: write', which sets 'ACTIONS_ID_TOKEN_REQUEST_URL' and 'ACTIONS_ID_TOKEN_REQUEST_TOKEN'. In Azure Pipelines, the job must set 'PAC_ADO_ID_TOKEN_REQUEST_URL' and 'PAC_ADO_ID_TOKEN_REQUEST_TOKEN' for 'pac'.
    .PARAMETER AuthMode
        The configured auth mode.
    .PARAMETER TenantId
        The ID of the Microsoft Entra tenant.
    .PARAMETER ClientId
        The application (client) ID of the service principal or managed identity.
    .PARAMETER Environment
        The environment variables to read. Defaults to those of the current process.
    .EXAMPLE
        _resolvePowerPlatformAuthMode -AuthMode Auto -TenantId $tenantId -ClientId $clientId

        Returns 'GitHubFederated' in a GitHub Actions job that can request an OIDC token, and 'DeviceCode' on a local computer.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateSet('Auto', 'DeviceCode', 'Interactive', 'GitHubFederated', 'AzureDevOpsFederated', 'ManagedIdentity', 'Existing')]
        [string] $AuthMode,

        [Parameter()]
        [string] $TenantId,

        [Parameter()]
        [string] $ClientId,

        [Parameter()]
        [System.Collections.IDictionary] $Environment = ([Environment]::GetEnvironmentVariables())
    )

    # Use the standard spelling of the mode
    $AuthMode = @('Auto', 'DeviceCode', 'Interactive', 'GitHubFederated', 'AzureDevOpsFederated', 'ManagedIdentity', 'Existing') | Where-Object { $_ -eq $AuthMode }

    $mode = $AuthMode
    if ($AuthMode -eq 'Auto') {
        if ($Environment['GITHUB_ACTIONS'] -eq 'true') {
            $mode = 'GitHubFederated'
        }
        elseif ($Environment['TF_BUILD'] -eq 'True') {
            $mode = 'AzureDevOpsFederated'
        }
        elseif ("$($Environment['CI'])".Trim() -in 'true', '1' -or ('JENKINS_URL', 'TEAMCITY_VERSION', 'BUILDKITE', 'CODEBUILD_BUILD_ID' | Where-Object { $Environment[$_] })) {
            throw "The deployment runs in a CI system that 'Auto' doesn't recognise, where a sign-in that needs a person can't work. Set 'PowerPlatformAuthMode' to 'GitHubFederated', 'AzureDevOpsFederated', 'ManagedIdentity' or 'Existing'."
        }
        else {
            $mode = 'DeviceCode'
        }
    }

    if ($mode -in 'GitHubFederated', 'AzureDevOpsFederated') {
        $missing = @(
            if (!$TenantId) { "'PowerPlatformTenantId' (or 'azureTenantId' in the environment's configuration)" }
            if (!$ClientId) { "'PowerPlatformClientId'" }
        )
        if ($missing) {
            throw "The auth mode '$mode' needs a tenant ID and a client ID. Set $($missing -join ' and ')."
        }
    }

    # Check that the job can request an OIDC token before 'pac' tries to, because its own error is harder to act on
    $tokenVariables = @{
        GitHubFederated = @{ Names = 'ACTIONS_ID_TOKEN_REQUEST_URL', 'ACTIONS_ID_TOKEN_REQUEST_TOKEN'; Help = "Run the deployment in GitHub Actions, and give the job the permission 'id-token: write'." }
        AzureDevOpsFederated = @{ Names = 'PAC_ADO_ID_TOKEN_REQUEST_URL', 'PAC_ADO_ID_TOKEN_REQUEST_TOKEN'; Help = 'Set them in the pipeline step, from a service connection that uses workload identity federation.' }
    }
    if ($tokenVariables.ContainsKey($mode)) {
        $missing = @($tokenVariables[$mode].Names | Where-Object { !$Environment[$_] })
        if ($missing) {
            $names = ($missing | ForEach-Object { "'$_'" }) -join ' and '
            throw "The auth mode '$mode' needs an OIDC token, but $names $($missing.Count -gt 1 ? "aren't" : "isn't") set. $($tokenVariables[$mode].Help)"
        }
    }

    return $mode
}
