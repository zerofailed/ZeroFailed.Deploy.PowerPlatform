# <copyright file="Assert-PowerPlatformEnvironment.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-PowerPlatformEnvironment {
    <#
    .SYNOPSIS
        Makes sure that a Power Platform environment exists, with the type, region, language and currency in the configuration.
    .DESCRIPTION
        The function finds the environment by its domain, through the Power Platform API. The domain is the first part of the environment's Dataverse URL, such as 'contoso-test' in 'https://contoso-test.crm11.dynamics.com'.

        When there is no such environment, the function creates it with 'pac admin create', with a Dataverse database, and waits for it. It then waits for the Power Platform API to list the new environment, for up to 10 minutes, and checks that the environment has the type, region, language and currency in the configuration. The function never creates an environment when 'adoptExisting' is true. It throws instead, because an adopted environment must already exist. Nor does it create an environment when the configuration gives 'url', because the URL means that the environment already exists. The deployment's identity probably can't see it.

        If another environment already uses the domain, 'pac' adds a number to it, such as 'contoso-test1'. The function then can't find the new environment, so it throws, and names the environment that 'pac' created. Before it creates an environment, the function also looks for such a numbered copy with the configured display name and type, and throws if it finds one, so that a second run doesn't create another copy.

        When the environment exists, the function compares it with the configuration. It reads the type and region from the Power Platform API, and the language and currency from the environment's Dataverse Web API. It compares only the settings that the configuration gives.

        - A difference in the type, region, language or currency throws, with every difference listed, because the deployment can't change these. In what-if mode, the function writes a warning instead, and reports each difference as a change that a real run would stop at. When 'adoptExisting' is true, the function reports each difference as a change that it left as it is, and doesn't throw.
        - The region in the configuration matches when it's the environment's geography ('geo') or its Azure region ('azureRegion'), ignoring case.
        - A difference in the display name is reported as a change that the function left as it is, because the Power Platform API can't rename an environment.
        - 'url', when the configuration gives it, must be the environment's URL. A different URL always throws, because later tasks use the URL.

        The function follows the deployment's safeguards. In what-if mode it doesn't create the environment, and returns the change that it would make.

        Returns an object with these properties:

        - Id: the environment's ID, or $null when it doesn't exist yet in what-if mode.
        - Url: the environment's Dataverse URL, without a trailing '/', or $null when it doesn't exist yet.
        - DisplayName: the environment's display name.
        - Exists: $false only in what-if mode, when the function would create the environment.
        - Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the APIs, and the 'pac' sign-in from 'connectPowerPlatform', to create an environment.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it. It must have 'domain' and 'type'. It must also have 'displayName', 'region', 'language' and 'currency' when the function creates the environment.
    .PARAMETER TimeoutMinutes
        The longest time for 'pac admin create' to wait for a new environment, in minutes. The default is 60. After 'pac' finishes, the function waits up to 10 more minutes for the Power Platform API to list the environment, and up to 5 more minutes for its Dataverse Web API.
    .PARAMETER AllowDestructive
        Pass the value of 'PowerPlatformAllowDestructive', for the safeguards.
    .PARAMETER WhatIfMode
        Don't create the environment. Return the change that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $result = Assert-PowerPlatformEnvironment -Environment $DeploymentConfig.ppEnvironment
        $result.Url
        ```

        Creates the environment in the configuration if it doesn't exist, checks its settings, and returns its URL.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [ValidateRange(1, 1440)]
        [int] $TimeoutMinutes = 60,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $domain = "$($Environment.domain)".Trim()
    if (!$domain -or !$Environment.type) {
        throw "'ppEnvironment' must have 'domain' and 'type'."
    }
    $isAdopted = (_getPowerPlatformEnvironmentSafety -Environment $Environment).IsAdopted
    $target = "environment '$domain'"
    $changes = [System.Collections.Generic.List[object]]::new()
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }

    $found = _findPowerPlatformEnvironment -Domain $domain
    $created = $false
    if (!$found) {
        if ($isAdopted) {
            throw "'ppEnvironment.adoptExisting' is true, but there's no environment with the domain '$domain' that the deployment can see. Check 'ppEnvironment.domain', and that the deployment's identity can see the environment."
        }
        if ("$($Environment.url)".Trim()) {
            throw "'ppEnvironment.url' is '$("$($Environment.url)".Trim())', but there's no environment with the domain '$domain' that the deployment can see. Check that the deployment's identity can see the environment. To let the deployment create the environment, remove 'ppEnvironment.url'."
        }
        foreach ($name in 'displayName', 'region', 'language', 'currency') {
            if ($null -eq $Environment[$name] -or "$($Environment[$name])" -eq '') {
                throw "The deployment can't create the environment '$domain' without 'ppEnvironment.$name'."
            }
        }

        # 'pac admin create' adds a number to a domain that's in use. Look for such a copy from an earlier run, so that this run doesn't create another one.
        $findCopies = {
            $numbered = _findPowerPlatformEnvironment -Domain $domain -NumberedCopies
            $numbered | Where-Object { "$($_['displayName'])" -eq "$($Environment.displayName)" -and "$($_['type'])" -eq "$($Environment.type)" }
        }
        $describeCopies = { param ($Copies) ($Copies | ForEach-Object { "'$($_['domainName'])' (ID $($_['id']))" }) -join ', ' }
        $copies = @(& $findCopies)
        if ($copies) {
            throw "There's no environment with the domain '$domain', but there is an environment called '$($Environment.displayName)' with the domain $(& $describeCopies $copies). 'pac admin create' gives a new environment such a domain when another environment already uses the domain, so an earlier run probably created it. Delete it, or set 'ppEnvironment.domain' to its domain and 'ppEnvironment.adoptExisting' to true."
        }

        $description = "$($Environment.type), region '$($Environment.region)', language $($Environment.language), currency $($Environment.currency)"
        $mode = _resolvePowerPlatformChangeMode -Kind EnvironmentSetting -Operation "create the environment '$domain'" @modeSettings
        if ($mode -ne 'Apply') {
            $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description $description -Mode $mode))
            return [pscustomobject]@{ Id = $null; Url = $null; DisplayName = $Environment.displayName; Exists = $false; Changes = $changes.ToArray() }
        }

        Write-Verbose "Creating the environment '$domain'. This can take several minutes."
        _invokePac admin, create, --name, $Environment.displayName, --domain, $domain, --type, $Environment.type, --region, $Environment.region, --language, "$($Environment.language)", --currency, $Environment.currency, --max-async-wait-time, "$TimeoutMinutes"

        # The API can list a new environment, and its URL, a little after 'pac' finishes
        for ($attempt = 1; $attempt -le 20; $attempt++) {
            $found = _findPowerPlatformEnvironment -Domain $domain
            if ($found -and "$($found['url'])".Trim()) { break }
            $copies = @(& $findCopies)
            if ($copies) {
                throw "'pac admin create' created the environment '$($Environment.displayName)' with the domain $(& $describeCopies $copies), because another environment already uses the domain '$domain'. Delete the new environment, or set 'ppEnvironment.domain' to its domain and 'ppEnvironment.adoptExisting' to true."
            }
            if ($attempt -lt 20) { Start-Sleep -Seconds 30 }
        }
        if (!$found) {
            throw "'pac admin create' reported success, but after 10 minutes the Power Platform API doesn't list an environment with the domain '$domain'. Check the environments called '$($Environment.displayName)'."
        }
        if (!"$($found['url'])".Trim()) {
            throw "'pac admin create' created the environment '$domain', but after 10 minutes the Power Platform API doesn't give its Dataverse URL. Its state is '$($found['state'])'. Run the deployment again when the environment is ready."
        }
        $created = $true
        $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description $description -Mode Apply))
    }

    $url = "$($found['url'])".Trim().TrimEnd('/')
    if (!$url) {
        throw "The environment '$domain' has no Dataverse database, so the deployment can't use it."
    }
    if ($Environment.url -and $url -ne "$($Environment.url)".Trim().TrimEnd('/')) {
        throw "The environment '$domain' has the URL '$url', but 'ppEnvironment.url' is '$($Environment.url)'."
    }

    # Compare only the settings that the configuration gives. The API doesn't return the language or currency, so read them from Dataverse.
    $differences = [System.Collections.Generic.List[object]]::new()
    $compare = {
        param ([string] $Name, $Actual, $Expected)
        if ($null -ne $Expected -and "$Expected" -ne '' -and "$Actual" -ne "$Expected") {
            $differences.Add([pscustomobject]@{ Name = $Name; Actual = $Actual; Expected = $Expected })
        }
    }
    & $compare type $found['type'] $Environment.type
    if ($null -ne $Environment.region -and "$($Environment.region)" -notin "$($found['geo'])", "$($found['azureRegion'])") {
        & $compare region $found['geo'] $Environment.region
    }
    if ($null -ne $Environment.language -or $null -ne $Environment.currency) {
        # A new environment's Web API can take a few minutes to accept requests
        for ($attempt = 1; ; $attempt++) {
            try {
                $locale = _getDataverseEnvironmentLocale -EnvironmentUrl $url
                break
            }
            catch {
                # A 401 or 403 means that the identity has no access, which waiting doesn't fix
                if (!$created -or $attempt -ge 10 -or $_.Exception.Message -match 'returned 40[13] for') { throw }
                Write-Verbose "Couldn't read the language and currency of the new environment '$domain' yet: $($_.Exception.Message) Retrying in 30 seconds."
                Start-Sleep -Seconds 30
            }
        }
        & $compare language $locale.Language $Environment.language
        & $compare currency $locale.Currency $Environment.currency
    }

    if ($differences.Count -gt 0) {
        $list = ($differences | ForEach-Object { "- $($_.Name): the environment has '$($_.Actual)', and the configuration has '$($_.Expected)'" }) -join "`n"
        if ($created) {
            throw "'pac admin create' created the environment '$domain', but it doesn't have the settings in the configuration:`n$list"
        }
        if (!$isAdopted) {
            $message = "The environment '$domain' doesn't have the settings in the configuration, and the deployment can't change them:`n$list`nCorrect the configuration, or set 'ppEnvironment.adoptExisting' to true to use the environment as it is."
            if (!$WhatIfMode) { throw $message }
            Write-Warning "$message A real run would stop here."
        }
        foreach ($difference in $differences) {
            $mode = $isAdopted ? (_resolvePowerPlatformChangeMode -Kind EnvironmentSetting -Operation "change the $($difference.Name) of the environment '$domain'" @modeSettings) : 'Blocked'
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "$($difference.Name) '$($difference.Actual)' to '$($difference.Expected)'" -Mode $mode))
        }
    }

    if (!$created -and $Environment.displayName -and "$($found['displayName'])" -cne "$($Environment.displayName)") {
        $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "display name '$($found['displayName'])' to '$($Environment.displayName)', which the deployment can't change" -Mode Report))
    }

    return [pscustomobject]@{
        Id = $found['id']
        Url = $url
        DisplayName = $found['displayName']
        Exists = $true
        Changes = $changes.ToArray()
    }
}
