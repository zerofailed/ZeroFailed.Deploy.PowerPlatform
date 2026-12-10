# <copyright file="auth.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/auth.properties.ps1

# Synopsis: Signs 'pac' in to Microsoft Entra, with the mode in 'PowerPlatformAuthMode'. It doesn't run in a stage of its own. Tasks that need 'pac' list it as a dependency, so it runs only when one of them runs.
# It depends on 'readConfiguration', so that it can use 'azureTenantId' from the environment's configuration when 'PowerPlatformTenantId' is empty.
task connectPowerPlatform ensurePacCli,readConfiguration,{

    $tenantId = "$PowerPlatformTenantId".Trim()
    if (!$tenantId -and $script:DeploymentConfig) {
        $tenantId = "$($script:DeploymentConfig.azureTenantId)".Trim()
    }

    $clientId = "$PowerPlatformClientId".Trim()
    $profileName = "$PowerPlatformAuthProfileName".Trim()

    $mode = _resolvePowerPlatformAuthMode -AuthMode "$PowerPlatformAuthMode".Trim() -TenantId $tenantId -ClientId $clientId

    if ($mode -eq 'Existing') {
        # Count the profile rows, such as '[1]   *   UNIVERSAL ...', because 'pac' translates its other messages
        $profiles = @(_invokePac auth, list -PassThru) -match '^\s*\[\d+\]'
        if (!$profiles) {
            throw "'PowerPlatformAuthMode' is 'Existing', but 'pac' has no authentication profile. Sign in with 'pac auth create' before the deployment, or choose another mode."
        }
        Write-Build Green "Using the active 'pac' authentication profile, because 'PowerPlatformAuthMode' is 'Existing'"
    }
    else {
        # Check the settings before changing any profile. Then sign in afresh, so that the profile always has the configured tenant and identity.
        $arguments = _getPacAuthCreateArguments -AuthMode $mode -ProfileName $profileName -TenantId $tenantId -ClientId $clientId
        _removePacAuthProfile -Name $profileName
        _invokePac $arguments
        Write-Build Green "Signed 'pac' in with the auth mode '$mode', as the profile '$profileName'"
    }

    $script:PowerPlatformResolvedAuthMode = $mode
}
