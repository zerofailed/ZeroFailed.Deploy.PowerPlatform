# <copyright file="solution.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/solution.properties.ps1

# Synopsis: Imports the solutions in 'ppSolutions' from the environment's configuration, in the order of the list, with the deployment's safeguards. It runs in the Deploy stage, after 'findSolutionsToImport' has found every zip file in the Init stage.
task importSolutions -If { !$SkipImportSolutions } -After DeployCore findSolutionsToImport,runSolutionImports

# Synopsis: Checks the 'ppSolutions' settings, and finds and checks the zip file of each solution. It runs in the Init stage, before 'connectAzure' signs in, so that a mistake stops the deployment before it changes anything.
# '-Before connectAzure' makes it run before the sign-in. '-After InitCore' makes it run when 'connectAzure' is skipped, because a skipped task skips its dependencies too.
# It depends on 'readConfiguration' directly, because 'initPowerPlatformSafety' reaches it only through 'validatePowerPlatformConfig', which 'SkipValidatePowerPlatformConfig' can skip.
# InvokeBuild checks a task's condition before it runs the task's dependencies, so the conditions can't read the configuration. This task reads it, and 'runSolutionImports' runs only when this task found solutions.
task findSolutionsToImport -If { !$SkipImportSolutions } -After InitCore -Before connectAzure readConfiguration,initPowerPlatformSafety,{

    $script:PowerPlatformSolutionImports = $null
    $solutions = $script:DeploymentConfig ? $script:DeploymentConfig.ppSolutions : $null
    if (!$solutions) {
        Write-Build White "The configuration has no 'ppSolutions', so there are no solutions to import"
        return
    }

    # Apply the defaults and normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $errors = [System.Collections.Generic.List[string]]::new()
    $solutions = _testConfigValue -Value $solutions -Schema (_getPowerPlatformConfigSchema).ppSolutions -Path 'ppSolutions' -Errors $errors
    if ($errors.Count -gt 0) {
        throw "The 'ppSolutions' settings have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    $timeout = 0
    if (![int]::TryParse("$PowerPlatformImportTimeoutMinutes".Trim(), [ref] $timeout) -or $timeout -lt 1 -or $timeout -gt 1440) {
        throw "'PowerPlatformImportTimeoutMinutes' is '$PowerPlatformImportTimeoutMinutes'. It must be a whole number of minutes, from 1 to 1440."
    }

    $artifactsPath = "$PowerPlatformSolutionArtifactsPath".Trim()
    if (![IO.Path]::IsPathRooted($artifactsPath)) {
        $artifactsPath = Join-Path ($here ? $here : (Get-Location).Path) $artifactsPath
    }

    $environmentUrl = _getPowerPlatformEnvironmentUrl -Environment $script:DeploymentConfig.ppEnvironment

    $imports = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($solution in @($solutions)) {
        if ($imports | Where-Object { $_.Name -eq $solution.name }) {
            throw "'ppSolutions' lists the solution '$($solution.name)' more than once."
        }
        $artifact = _readSolutionArtifact -ArtifactsPath $artifactsPath -Name $solution.name -PackageType $solution.packageType
        $artifact.Settings = $solution
        $imports.Add($artifact)
    }

    $script:PowerPlatformSolutionImports = @{
        EnvironmentUrl = $environmentUrl
        TimeoutMinutes = $timeout
        Imports = $imports.ToArray()
    }
    Write-Build Green "Found the zip files of $($imports.Count) solution(s) in '$artifactsPath'"
}

# Synopsis: Signs in, and imports the solutions that 'findSolutionsToImport' found, for 'importSolutions'. It doesn't run in a stage of its own.
# 'Import-DataverseSolution' reads the installed solution through the Web API, with the Azure sign-in, and imports it with 'pac'. In what-if mode, it doesn't run 'pac', but the task still signs 'pac' in, so that a what-if run checks the sign-in too.
task runSolutionImports -If { $script:PowerPlatformSolutionImports } connectAzure,connectPowerPlatform,{

    $environmentUrl = $script:PowerPlatformSolutionImports.EnvironmentUrl
    foreach ($import in $script:PowerPlatformSolutionImports.Imports) {
        $settings = $import.Settings
        # Unmanaged customisations take effect only when they're published. A managed solution's are published by the import.
        $publishChanges = $null -ne $settings.publishChanges ? $settings.publishChanges : ($import.PackageType -eq 'Unmanaged')

        if (!$PowerPlatformWhatIf) {
            Write-Build White "Importing the solution '$($import.UniqueName)' $($import.Version), $($import.PackageType.ToLowerInvariant()), into $environmentUrl"
        }
        $splat = @{
            Path = $import.Path
            EnvironmentUrl = $environmentUrl
            Upgrade = $settings.upgrade
            ForceOverwrite = $settings.forceOverwrite
            SkipLowerVersion = $settings.skipLowerVersion
            ActivatePlugins = $settings.activatePlugins
            PublishChanges = $publishChanges
            TimeoutMinutes = $script:PowerPlatformSolutionImports.TimeoutMinutes
            Environment = $script:DeploymentConfig.ppEnvironment
            AllowDestructive = $PowerPlatformAllowDestructive -eq $true
            WhatIfMode = $PowerPlatformWhatIf -eq $true
        }
        $change = Import-DataverseSolution @splat

        if (!$change) {
            Write-Build Green "Didn't import the solution '$($import.UniqueName)' $($import.Version), because the environment already has that version or a later one"
            continue
        }
        $PowerPlatformChanges.Add($change)
        switch ($change.Status) {
            'Changed' { Write-Build Green "Imported the solution '$($import.UniqueName)' $($import.Version)" }
            'WouldChange' { Write-Build Yellow "What-if: would import the solution '$($import.UniqueName)' $($import.Version), $($import.PackageType.ToLowerInvariant()), into $environmentUrl" }
            'WouldStop' { Write-Build Yellow "What-if: a real run would stop before it imports the solution '$($import.UniqueName)' $($import.Version)" }
        }
    }
}
