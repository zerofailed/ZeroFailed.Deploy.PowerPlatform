# <copyright file="Import-DataverseSolution.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Import-DataverseSolution {
    <#
    .SYNOPSIS
        Imports a solution zip file into a Dataverse environment, and reports the components that failed when the import fails.
    .DESCRIPTION
        The function reads the solution's unique name and version from the zip file, and the installed version from the environment, through the Dataverse Web API. Then it decides what to do:

        - With -SkipLowerVersion, when the environment already has the same version or a later one, it doesn't import, and returns nothing.
        - It applies the deployment's safeguards. An import with -ForceOverwrite can't be undone, so it needs -AllowDestructive. This applies to a first install too, because the solution's components can include ones that already have unmanaged customisations, such as a form of a standard table. With -WhatIfMode, the function doesn't import.

        The function compares versions with four parts, so 1.2.0 and 1.2.0.0 are the same version.

        It imports with 'pac solution import --async', which waits for the import to finish, for at most -TimeoutMinutes. 'pac' must be signed in, which the 'connectPowerPlatform' task does.

        When the import fails, the function reads the import job with Get-DataverseImportJobReport, and throws one error with the message from 'pac', the progress of the import, and the components that failed. It notes the latest import job of the solution before the import, so that it doesn't report an earlier import as this one. If it can't read the import jobs before the import, it writes a warning and imports anyway. If the import job can't be read, the error says so, and still has the message from 'pac'. After a time-out, Dataverse might still finish the import, and the error says that too. When the import job finished with no failed components, the error says that 'pac' failed after the import, such as when it published the customisations.

        The function returns a change record, with the properties Action, Target, Description and Status, for the list of changes at the end of the deployment. The action is 'Create' when the environment doesn't have the solution, 'Update' when it does, and 'Overwrite' with -ForceOverwrite. The status is 'Changed' when the function imported the solution, 'WouldChange' when it would import it in a real run, and 'WouldStop' when a real run would refuse the import.
    .PARAMETER Path
        The path of the solution zip file.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment, such as 'https://contoso-test.crm.dynamics.com'.
    .PARAMETER SettingsFile
        The path of a deployment settings file, with the values of the solution's connection references and environment variables.
    .PARAMETER Upgrade
        Upgrade a managed solution in one step ('--stage-and-upgrade'). Dataverse deletes the components that the new version no longer has, with their data. The function adds the flag only when the zip and the installed solution are both managed, and the installed version is earlier, because otherwise there is nothing to upgrade.
    .PARAMETER ForceOverwrite
        Overwrite unmanaged customisations ('--force-overwrite'). This can't be undone, so it needs -AllowDestructive.
    .PARAMETER SkipLowerVersion
        Don't import when the environment already has the same version of the solution, or a later one.
    .PARAMETER ActivatePlugins
        Activate the plug-ins and workflows in the solution ('--activate-plugins').
    .PARAMETER PublishChanges
        Publish the customisations after the import ('--publish-changes').
    .PARAMETER TimeoutMinutes
        The longest time to wait for the import to finish, in minutes. The default is 60.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration, for the safeguards.
    .PARAMETER AllowDestructive
        Allow an import that can't be undone, with -ForceOverwrite. Pass the value of 'PowerPlatformAllowDestructive'.
    .PARAMETER WhatIfMode
        Don't import. Return the change that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        Import-DataverseSolution -Path ./Contoso_1.2.0.0_Managed.zip -EnvironmentUrl 'https://contoso-test.crm.dynamics.com' -Upgrade -SettingsFile ./test.settings.json
        ```

        Upgrades the managed solution 'Contoso' to version 1.2.0.0, with the connection references and environment variables in the settings file.
    .EXAMPLE
        ```powershell
        Import-DataverseSolution -Path ./Contoso_1.2.0.0_Managed.zip -EnvironmentUrl $url -SkipLowerVersion -WhatIfMode
        ```

        Returns a change with the status 'WouldChange' when the environment has an earlier version, and nothing when it has 1.2.0.0 or later.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter()]
        [string] $SettingsFile,

        [Parameter()]
        [switch] $Upgrade,

        [Parameter()]
        [switch] $ForceOverwrite,

        [Parameter()]
        [switch] $SkipLowerVersion,

        [Parameter()]
        [switch] $ActivatePlugins,

        [Parameter()]
        [switch] $PublishChanges,

        [Parameter()]
        [ValidateRange(1, 1440)]
        [int] $TimeoutMinutes = 60,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $environmentRoot = _getDataverseEnvironmentRoot -EnvironmentUrl $EnvironmentUrl
    $solution = _readSolutionZipManifest -Path $Path
    if ($SettingsFile -and !(Test-Path -LiteralPath $SettingsFile -PathType Leaf)) {
        throw "The deployment settings file '$SettingsFile' doesn't exist."
    }

    $packageType = $solution.Managed ? 'managed' : 'unmanaged'
    $installed = _getDataverseSolution -EnvironmentUrl $environmentRoot -UniqueName $solution.UniqueName

    # Compare versions with four parts each, because .NET counts 1.2.0 as earlier than 1.2.0.0
    $toFourParts = { param ([version] $Version) [version]::new($Version.Major, $Version.Minor, [math]::Max($Version.Build, 0), [math]::Max($Version.Revision, 0)) }
    $isLater = $installed -and (& $toFourParts $installed.Version) -ge (& $toFourParts $solution.Version)
    if ($SkipLowerVersion -and $isLater) {
        Write-Verbose "Not importing the solution '$($solution.UniqueName)' $($solution.Version), because $environmentRoot has version $($installed.Version)."
        return
    }

    $isUpgrade = $Upgrade -and $solution.Managed -and $installed -and $installed.Managed -and !$isLater
    $action = $ForceOverwrite ? 'Overwrite' : ($installed ? 'Update' : 'Create')
    $description = ($installed ? "version $($installed.Version) to $($solution.Version)" : "version $($solution.Version)") + ", $packageType" + ($isUpgrade ? ", upgrade, which deletes the components that $($solution.Version) doesn't have" : '')
    $operation = "import the solution '$($solution.UniqueName)' $($solution.Version)$($ForceOverwrite ? ' with force-overwrite' : '')"
    $mode = _resolvePowerPlatformChangeMode -Kind ($ForceOverwrite ? 'Destructive' : 'Change') -Operation $operation -Environment $Environment -AllowDestructive $AllowDestructive.IsPresent -WhatIfMode $WhatIfMode.IsPresent
    $change = { _newPowerPlatformChange -Action $action -Target "solution '$($solution.UniqueName)'" -Description $description -Mode $mode }
    if ($mode -ne 'Apply') {
        return & $change
    }

    $arguments = @(
        'solution', 'import'
        '--environment', $environmentRoot
        '--path', (Convert-Path -LiteralPath $Path)
        '--async', '--max-async-wait-time', $TimeoutMinutes
        if ($SettingsFile) { '--settings-file', (Convert-Path -LiteralPath $SettingsFile) }
        if ($isUpgrade) { '--stage-and-upgrade' }
        if ($ForceOverwrite) { '--force-overwrite' }
        if ($SkipLowerVersion) { '--skip-lower-version' }
        if ($ActivatePlugins) { '--activate-plugins' }
        if ($PublishChanges) { '--publish-changes' }
    )

    # Note the latest import job, so that a failure is never reported with an earlier import's job.
    # Also allow for a difference between this computer's clock and Dataverse's when finding the job.
    # A failure to read it mustn't stop the import, because the import doesn't need it.
    try {
        $previousJobId = _getLatestImportJobId -EnvironmentUrl $environmentRoot -SolutionName $solution.UniqueName
    }
    catch {
        $previousJobId = $null
        Write-Warning "Couldn't read the import jobs of the solution '$($solution.UniqueName)' before the import, so if the import fails, its error might describe an earlier import. $($_.Exception.Message)"
    }
    $startedAfter = [datetime]::UtcNow.AddMinutes(-5)
    try {
        _invokePac $arguments
    }
    catch {
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("The import of the solution '$($solution.UniqueName)' $($solution.Version) into $environmentRoot failed. $($_.Exception.Message)")
        try {
            $report = Get-DataverseImportJobReport -EnvironmentUrl $environmentRoot -SolutionName $solution.UniqueName -Since $startedAfter
            if ($report -and $previousJobId -and "$($report.ImportJobId)" -eq $previousJobId) {
                $report = $null
            }
            $failures = @($report.Problems | Where-Object Result -eq 'failure')
            if (!$report) {
                $lines.Add("Dataverse has no import job for this import, so the import probably didn't start.")
            }
            elseif ($report.CompletedOn -and $report.Progress -ge 100 -and !$failures) {
                $lines.Add("The import job $($report.ImportJobId) finished with no failed components, so 'pac' failed after the import, such as when it published the customisations.")
            }
            else {
                $state = $report.CompletedOn ? "stopped at $($report.Progress)%" : "is still running, at $($report.Progress)%. Dataverse might still finish it"
                $lines.Add("The import job $($report.ImportJobId) $state.")
                if ($failures) {
                    $lines.Add('These components failed:')
                    foreach ($failure in $failures) {
                        $code = $failure.ErrorCode ? " ($($failure.ErrorCode))" : ''
                        $lines.Add("  - $($failure.Component) '$($failure.Name)': $($failure.ErrorText)$code")
                    }
                }
            }
        }
        catch {
            $lines.Add("The import job couldn't be read, so the error has no details of the components. $($_.Exception.Message)")
        }
        throw ($lines -join [Environment]::NewLine)
    }

    return & $change
}
