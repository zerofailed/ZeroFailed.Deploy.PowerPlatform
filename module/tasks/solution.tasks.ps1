# <copyright file="solution.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/solution.properties.ps1

# Synopsis: Imports the solutions in 'ppSolutions' from the environment's configuration, in the order of the list, with the deployment's safeguards. It runs in the Deploy stage, after 'findSolutionsToImport' has found every zip file in the Init stage.
task importSolutions -If { !$SkipImportSolutions } -After DeployCore findSolutionsToImport,runSolutionImports

# Synopsis: Checks the 'ppSolutions' settings, finds and checks the zip file of each solution, and fills in each solution's deployment settings template with the environment's values. It runs in the Init stage, before 'connectAzure' signs in, so that a mistake stops the deployment before it changes anything.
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

    $root = $here ? $here : (Get-Location).Path
    $artifactsPath = "$PowerPlatformSolutionArtifactsPath".Trim()
    if (![IO.Path]::IsPathRooted($artifactsPath)) {
        $artifactsPath = Join-Path $root $artifactsPath
    }

    # Check 'ppEnvironment.url' now, if the configuration gives it, because 'validatePowerPlatformConfig' can be skipped. The environment might not exist until the Provision stage, so 'resolvePowerPlatformEnvironment' finds its URL later.
    $null = _getPowerPlatformEnvironmentUrl -Environment $script:DeploymentConfig.ppEnvironment
    # 'resolvePowerPlatformEnvironment' needs the domain, so check it now too
    if (!$script:DeploymentConfig.ppEnvironment -or !"$($script:DeploymentConfig.ppEnvironment.domain)".Trim()) {
        throw "The deployment needs 'ppEnvironment.domain' in the environment's configuration, to find the environment."
    }

    $imports = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($solution in @($solutions)) {
        if ($imports | Where-Object { $_.Name -eq $solution.name }) {
            throw "'ppSolutions' lists the solution '$($solution.name)' more than once."
        }
        $artifact = _readSolutionArtifact -ArtifactsPath $artifactsPath -Name $solution.name -PackageType $solution.packageType
        $artifact.Settings = $solution
        $imports.Add($artifact)
    }

    # Fill in each solution's deployment settings template with the environment's values, so that a mistake in them stops the deployment here
    $settingsFolder = "$PowerPlatformDeploymentSettingsPath".Trim()
    if ($settingsFolder -and ![IO.Path]::IsPathRooted($settingsFolder)) {
        $settingsFolder = Join-Path $root $settingsFolder
    }
    $settingsFile = $settingsFolder -and $EnvironmentName ? (Join-Path $settingsFolder "$EnvironmentName.json") : $null
    if ($settingsFile -and (Test-Path -LiteralPath $settingsFolder -PathType Container)) {
        # Environment names ignore case, but file names don't on Linux
        $found = @(Get-ChildItem -LiteralPath $settingsFolder -File | Where-Object Name -eq "$EnvironmentName.json")
        if ($found.Count -gt 1) {
            throw "The folder '$settingsFolder' has more than one deployment settings file for the environment '$EnvironmentName': $(($found.Name | Sort-Object) -join ', '). Keep one of them."
        }
        if ($found) { $settingsFile = $found[0].FullName }
    }
    $values = @{}
    if ($settingsFile -and (Test-Path -LiteralPath $settingsFile -PathType Leaf)) {
        $values = _readDeploymentSettingsValues -Path $settingsFile
        $unknown = @($values.Keys | Where-Object { $name = $_; !($imports | Where-Object { $_.Name -eq $name }) } | Sort-Object)
        if ($unknown) {
            throw "The deployment settings file '$settingsFile' has values for $($unknown | ForEach-Object { "'$_'" } | Join-String -Separator ', '), which 'ppSolutions' doesn't list."
        }
        $source = "in '$settingsFile'"
    }
    elseif ($settingsFile) {
        $source = "because there's no deployment settings file at '$settingsFile'"
    }
    else {
        $source = "because there's no deployment settings file: 'EnvironmentName' or 'PowerPlatformDeploymentSettingsPath' is empty"
    }

    $outputFolder = $null
    foreach ($import in $imports) {
        $solutionValues = $values[$import.Name]
        if (!$import.SettingsTemplatePath) {
            if ($solutionValues -and ($solutionValues.EnvironmentVariables.Count + $solutionValues.ConnectionReferences.Count) -gt 0) {
                throw "The deployment settings file '$settingsFile' has values for the solution '$($import.Name)', but the build didn't create a deployment settings template for it. The build creates one in its 'createDeploymentSettingsTemplate' task."
            }
            continue
        }

        if (!$outputFolder) {
            # Use the CI job's own temporary folder when there is one. The import runs in the Deploy stage, so remove the files when the run ends.
            $tempRoot = @($env:RUNNER_TEMP, $env:AGENT_TEMPDIRECTORY, [IO.Path]::GetTempPath()) | Where-Object { $_ } | Select-Object -First 1
            $outputFolder = Join-Path $tempRoot "zf-deploy-pp-settings-$([guid]::NewGuid().ToString('n'))"
            # Only the current user can read the values, on a shared agent too. The Windows temporary folder is already the user's own.
            $null = $IsWindows ? [IO.Directory]::CreateDirectory($outputFolder) : [IO.Directory]::CreateDirectory($outputFolder, [IO.UnixFileMode]'UserRead, UserWrite, UserExecute')
            Register-OnExitAction ({ Remove-Item -LiteralPath $outputFolder -Recurse -Force -ErrorAction Ignore }.GetNewClosure())
        }
        $mergeSettings = @{
            TemplatePath = $import.SettingsTemplatePath
            EnvironmentVariables = $solutionValues ? $solutionValues.EnvironmentVariables : @{}
            ConnectionReferences = $solutionValues ? $solutionValues.ConnectionReferences : @{}
            OutputPath = Join-Path $outputFolder "$($import.Name).json"
        }
        try {
            $merged = Merge-DeploymentSettings @mergeSettings
        }
        catch {
            # Describe a mistyped name as the settings file has it. Other errors come from the template, so report them as they are.
            if ($_.FullyQualifiedErrorId -notlike 'UnknownDeploymentSettingsName*') { throw }
            $section = $_.TargetObject.ParameterName -eq 'EnvironmentVariables' ? 'environmentVariables' : 'connectionReferences'
            $names = $_.TargetObject.Names | ForEach-Object { "'$($import.Name).$section.$_'" } | Join-String -Separator ', '
            throw "The deployment settings file '$settingsFile' has $names, which the solution's deployment settings template doesn't list. $($_.TargetObject.Known)"
        }
        $missing = @(
            if ($merged.MissingEnvironmentVariables) { "the environment variables $($merged.MissingEnvironmentVariables | ForEach-Object { "'$_'" } | Join-String -Separator ', ')" }
            if ($merged.MissingConnectionReferences) { "the connection references $($merged.MissingConnectionReferences | ForEach-Object { "'$_'" } | Join-String -Separator ', ')" }
        )
        if ($missing) {
            Write-Warning "The solution '$($import.Name)' has no values for $($missing -join ' and '), $source. The import leaves them as they are in the environment."
        }
        if (($merged.EnvironmentVariables.Count + $merged.ConnectionReferences.Count) -gt 0) {
            $import.SettingsFile = $merged.Path
            Write-Build White "Wrote the deployment settings of the solution '$($import.Name)', with $($merged.EnvironmentVariables.Count) environment variable(s) and $($merged.ConnectionReferences.Count) connection reference(s), to '$($merged.Path)'"
        }
        else {
            Remove-Item -LiteralPath $merged.Path -Force
        }
    }

    $script:PowerPlatformSolutionImports = @{
        TimeoutMinutes = $timeout
        SettingsFolder = $outputFolder
        Imports = $imports.ToArray()
    }
    Write-Build Green "Found the zip files of $($imports.Count) solution(s) in '$artifactsPath'"
}

# Synopsis: Signs in, and imports the solutions that 'findSolutionsToImport' found, for 'importSolutions'. It doesn't run in a stage of its own.
# 'Import-DataverseSolution' reads the installed solution through the Web API, with the Azure sign-in, and imports it with 'pac'. In what-if mode, it doesn't run 'pac', but the task still signs 'pac' in, so that a what-if run checks the sign-in too.
task runSolutionImports -If { $script:PowerPlatformSolutionImports } connectAzure,connectPowerPlatform,resolvePowerPlatformEnvironment,{

    $environment = $script:PowerPlatformEnvironment
    $environmentUrl = $environment.Url
    foreach ($import in $script:PowerPlatformSolutionImports.Imports) {
        # In what-if mode, 'ensurePowerPlatformEnvironment' doesn't create the environment, so there's nothing to read yet
        if (!$environment.Exists) {
            if (!$PowerPlatformWhatIf) {
                throw "The environment '$($environment.Domain)' doesn't exist, so the deployment can't import the solution '$($import.UniqueName)'."
            }
            # Apply the safeguards as 'Import-DataverseSolution' does, so that the what-if run shows an import that a real run would stop at
            $forceOverwrite = $import.Settings.forceOverwrite -eq $true
            $operation = "import the solution '$($import.UniqueName)' $($import.Version)$($forceOverwrite ? ' with force-overwrite' : '')"
            $mode = _resolvePowerPlatformChangeMode -Kind ($forceOverwrite ? 'Destructive' : 'Change') -Operation $operation -Environment $script:DeploymentConfig.ppEnvironment -AllowDestructive ($PowerPlatformAllowDestructive -eq $true) -WhatIfMode $true
            $change = _newPowerPlatformChange -Action ($forceOverwrite ? 'Overwrite' : 'Create') -Target "solution '$($import.UniqueName)'" -Description "version $($import.Version), $($import.PackageType.ToLowerInvariant()), into the new environment" -Mode $mode
            $PowerPlatformChanges.Add($change)
            if ($change.Status -eq 'WouldStop') {
                Write-Build Yellow "What-if: a real run would stop before it imports the solution '$($import.UniqueName)' $($import.Version)"
            }
            else {
                Write-Build Yellow "What-if: would import the solution '$($import.UniqueName)' $($import.Version), $($import.PackageType.ToLowerInvariant()), into the new environment '$($environment.Domain)'"
            }
            continue
        }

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
        if ($import.SettingsFile) {
            $splat.SettingsFile = $import.SettingsFile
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
