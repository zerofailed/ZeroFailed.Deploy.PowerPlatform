# <copyright file="Assert-DataverseAuditSettings.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-DataverseAuditSettings {
    <#
    .SYNOPSIS
        Makes sure that a Dataverse environment's audit settings match the configuration.
    .DESCRIPTION
        The function compares these settings in 'ppEnvironment' with the environment's 'organization' record, through the Dataverse Web API:

        | Setting | Organization column |
        | ------- | ------------------- |
        | auditEnabled | isauditenabled |
        | auditRetentionDays | auditretentionperiodv2 (-1 keeps the logs forever) |
        | auditUserAccess | isuseraccessauditenabled |

        It compares only the settings that the configuration gives, and updates every one that differs in one request. A new retention period applies only to new audit logs. When the configuration turns user access logging on but doesn't set 'auditEnabled', auditing must already be on in the environment. Otherwise the function stops, because Dataverse logs user access only when auditing is on.

        In a production environment, a change that reduces auditing needs -AllowDestructive, because the environment then keeps less of its audit trail. These changes reduce auditing: turning auditing off, turning user access logging off, and a shorter retention period. In other environments, every change is an ordinary change. In what-if mode, the function doesn't change anything, and returns the changes that it would make.

        The function applies the settings even when 'adoptExisting' is true, because the configuration sets them on purpose.

        With -NewEnvironment, the deployment would create the environment in what-if mode. The function then reports each setting in the configuration as a change, without reading anything.

        Returns an object with one property, Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Web API. The identity needs the System Administrator or System Customizer role in the environment.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'. It can be empty with -NewEnvironment.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it.
    .PARAMETER NewEnvironment
        The deployment would create the environment, in what-if mode.
    .PARAMETER AllowDestructive
        Allow a change that reduces auditing in a production environment. Pass the value of 'PowerPlatformAllowDestructive'.
    .PARAMETER WhatIfMode
        Don't change the settings. Return the changes that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $result = Assert-DataverseAuditSettings -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Environment $DeploymentConfig.ppEnvironment
        $result.Changes
        ```

        Turns auditing on or off, and sets the retention period and user access logging, as the configuration says.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $NewEnvironment,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $settings = [ordered]@{
        auditEnabled = @{ Column = 'isauditenabled'; Name = 'auditing'; Value = $Environment.auditEnabled }
        auditRetentionDays = @{ Column = 'auditretentionperiodv2'; Name = 'audit retention'; Value = $Environment.auditRetentionDays }
        auditUserAccess = @{ Column = 'isuseraccessauditenabled'; Name = 'user access logging'; Value = $Environment.auditUserAccess }
    }
    $wanted = @($settings.Keys | Where-Object { $null -ne $settings[$_].Value })
    $changes = [System.Collections.Generic.List[object]]::new()
    if (!$wanted) {
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }

    $domain = "$($Environment.domain)".Trim()
    $domain = $domain ? $domain : "$EnvironmentUrl".Trim()
    $target = "audit settings of the environment '$domain'"
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }
    $describe = {
        param ($Name, $Value)
        if ($null -eq $Value -or "$Value" -eq '') { return 'not set' }
        if ($Name -eq 'auditRetentionDays') { return $Value -eq -1 ? 'forever' : "$Value days" }
        return $Value ? 'on' : 'off'
    }

    if ($NewEnvironment) {
        if (!$WhatIfMode) {
            throw "The environment '$domain' doesn't exist, so the deployment can't set its audit settings."
        }
        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "set the audit settings of the environment '$domain'" @modeSettings
        foreach ($key in $wanted) {
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "$($settings[$key].Name): $(& $describe $key $settings[$key].Value)" -Mode $mode))
        }
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }
    $EnvironmentUrl = "$EnvironmentUrl".Trim()
    if (!$EnvironmentUrl) {
        throw "The deployment needs the URL of the environment '$domain' to check its audit settings."
    }

    $columns = ($settings.Values | ForEach-Object { $_.Column }) -join ','
    $response = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "organizations?`$select=organizationid,$columns"
    $organization = $response -is [System.Collections.IDictionary] ? @($response['value'])[0] : $null
    if ($organization -isnot [System.Collections.IDictionary] -or !"$($organization['organizationid'])") {
        throw "The Dataverse Web API of $EnvironmentUrl returned no organization record, so the deployment can't check the environment's audit settings."
    }
    if ($Environment.auditUserAccess -eq $true -and $null -eq $Environment.auditEnabled -and $organization['isauditenabled'] -ne $true) {
        throw "'ppEnvironment.auditUserAccess' is true, but auditing is off in the environment '$domain', and Dataverse logs user access only when auditing is on. Set 'ppEnvironment.auditEnabled' to true."
    }

    $body = @{}
    $descriptions = [System.Collections.Generic.List[string]]::new()
    $reduces = $false
    foreach ($key in $wanted) {
        $setting = $settings[$key]
        $actual = $organization[$setting.Column]
        $expected = $setting.Value
        if ($key -eq 'auditRetentionDays') {
            if ($null -ne $actual -and [long] $actual -eq [long] $expected) { continue }
            # -1 keeps the logs forever, so it's the longest period
            $days = { param ($Value) $Value -eq -1 ? [long]::MaxValue : [long] $Value }
            if ($null -ne $actual -and (& $days $expected) -lt (& $days $actual)) { $reduces = $true }
        }
        else {
            if ($null -ne $actual -and [bool] $actual -eq [bool] $expected) { continue }
            if ($actual -eq $true -and !$expected) { $reduces = $true }
        }
        $body[$setting.Column] = $expected
        $descriptions.Add("$($setting.Name): $(& $describe $key $actual) to $(& $describe $key $expected)")
    }
    if ($body.Count -eq 0) {
        return [pscustomobject]@{ Changes = $changes.ToArray() }
    }

    # Reducing auditing in production loses the audit trail from then on
    $isProduction = (_getPowerPlatformEnvironmentSafety -Environment $Environment).IsProduction
    $kind = $reduces -and $isProduction ? 'Destructive' : 'Change'
    $operation = $kind -eq 'Destructive' ? "reduce the auditing of the production environment '$domain'" : "update the audit settings of the environment '$domain'"
    $mode = _resolvePowerPlatformChangeMode -Kind $kind -Operation $operation @modeSettings
    if ($mode -eq 'Apply') {
        Write-Verbose "Updating the audit settings of the environment '$domain': $($descriptions -join '; ')"
        # 'If-Match: *' makes the request update the record, and never create one
        $null = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method PATCH -Path "organizations($($organization['organizationid']))" -Body $body -Headers @{ 'If-Match' = '*' }
    }
    foreach ($description in $descriptions) {
        $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description $description -Mode $mode))
    }
    return [pscustomobject]@{ Changes = $changes.ToArray() }
}
