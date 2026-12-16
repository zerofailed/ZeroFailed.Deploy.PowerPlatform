# <copyright file="Confirm-PowerPlatformDeploymentConfig.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Confirm-PowerPlatformDeploymentConfig {
    <#
    .SYNOPSIS
        Checks the Power Platform settings in an environment's deployment configuration, and returns the configuration with those settings in their normal form.
    .DESCRIPTION
        Checks each top-level setting that the schema covers, such as 'ppEnvironment', and reports the problems in one error. Checks that compare settings run once each setting has a valid value, so fixing one value can reveal another problem. The function doesn't check the other top-level settings, such as 'azureTenantId', because other extensions own them.

        A setting that the schema doesn't know inside a Power Platform setting is an error, because it's probably a typing mistake. For example, 'ppEnvironment.isProdution' would otherwise leave 'isProduction' false without notice. For the same reason, a top-level name that isn't in the schema is an error when it starts with 'pp', 'entraGroup', 'dataverseTeam', 'applicationUser' or 'rolePrivilege', such as 'ppEnviroment', or when it differs from a setting's name only by an 's' at the end, such as 'dataTable'.

        The function returns a copy of the configuration. In the copy, each Power Platform setting is in its normal form:

        - Spaces and line breaks at either end of text are removed.
        - Text such as 'true' or '0' from an environment variable becomes $true or $false.
        - Digits as text become a whole number.
        - Settings that the configuration leaves out have their default value, or $null.
        - Names have the spelling from the schema, whatever their case in the configuration.

        Later tasks can then rely on the types of the settings.
    .PARAMETER DeploymentConfig
        The environment's deployment configuration, as the 'readConfiguration' task returns it in $DeploymentConfig.
    .PARAMETER EnvironmentName
        The name of the environment, for the error message.
    .PARAMETER Schema
        The schema to check against. The default is the schema of this extension's settings, which is the right one outside tests.
    .EXAMPLE
        ```powershell
        $config = @{
            ppEnvironment = @{
                domain = 'contoso-test'
                type = 'Sandbox'
                adoptExisting = 'true'
            }
        }
        $result = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -EnvironmentName test
        $result.ppEnvironment.adoptExisting
        ```

        Returns $true, because the function converts the text 'true' to a Boolean.
    .EXAMPLE
        ```powershell
        $config = @{ ppEnvironment = @{ domain = 'contoso'; type = 'Production' } }
        Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -EnvironmentName prod
        ```

        Throws one error that lists five problems: 'isProduction' isn't true for a production environment, and the four settings that the deployment needs to create the environment are missing.
    .OUTPUTS
        System.Collections.Hashtable
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [hashtable] $DeploymentConfig,

        [Parameter()]
        [string] $EnvironmentName,

        [Parameter()]
        [hashtable] $Schema = (_getPowerPlatformConfigSchema)
    )

    $errors = [System.Collections.Generic.List[string]]::new()
    $result = @{}
    foreach ($key in $DeploymentConfig.Keys) {
        $result[$key] = $DeploymentConfig[$key]
    }

    foreach ($name in @($Schema.Keys | Sort-Object)) {
        $key = @($DeploymentConfig.Keys) | Where-Object { $_ -eq $name } | Select-Object -First 1
        $value = $null -ne $key ? $DeploymentConfig[$key] : $null
        if ($null -ne $key) { $result.Remove($key) }
        $result[$name] = _testConfigValue -Value $value -Schema $Schema[$name] -Path $name -Errors $errors
    }

    # Most of the extension's settings start with 'pp', 'entraGroup', 'dataverseTeam', 'applicationUser' or 'rolePrivilege', so a name that does but isn't in the schema is probably a typing mistake. Other extensions may read other names that start with 'entra', 'dataverse' or 'data', such as 'dataStorageAccountName', so for the other settings only a missing or extra 's' counts.
    $knownNames = @($Schema.Keys | Sort-Object)
    $prefixes = @('pp', 'entraGroup', 'dataverseTeam', 'applicationUser', 'rolePrivilege')
    foreach ($key in @($DeploymentConfig.Keys | Sort-Object)) {
        if ($knownNames -contains $key) {
            continue
        }
        $nearName = $knownNames -contains "${key}s" -or ($key -like '*s' -and $knownNames -contains $key.Substring(0, $key.Length - 1))
        if ($nearName -or ($prefixes | Where-Object { $key -like "$_*" })) {
            $errors.Add("'$key' isn't a known Power Platform setting. The known settings are: $($knownNames -join ', ').")
        }
    }

    if ($errors.Count -gt 0) {
        $environment = $EnvironmentName ? "the environment '$EnvironmentName'" : 'the environment'
        $problems = $errors.Count -eq 1 ? 'a problem' : "$($errors.Count) problems"
        throw "The deployment configuration for $environment has ${problems}:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    $result
}
