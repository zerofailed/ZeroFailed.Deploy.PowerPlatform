# <copyright file="solution.tasks.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # Stand-in for the InvokeBuild 'task' command, which records each task's condition, jobs and position
    $script:tasks = @{}
    function Add-TestTask {
        param (
            [Parameter(Position = 0)] [string] $Name,
            [Parameter(Position = 1)] [object[]] $Jobs,
            [scriptblock] $If,
            [string[]] $After,
            [string[]] $Before
        )
        $script:tasks[$Name] = @{ If = $If; Jobs = $Jobs; After = $After; Before = $Before }
    }

    # Stand-in for the InvokeBuild 'property' command, which reads the values that a test puts in $script:environmentVariables
    $script:environmentVariables = @{}
    function Get-TestProperty {
        param ($Name, $Default)
        $script:environmentVariables.ContainsKey($Name) ? $script:environmentVariables[$Name] : $Default
    }

    # InvokeBuild defines 'task' and 'property' as aliases when these tests run as part of a build.
    # Aliases take precedence over functions, so use local aliases to replace them.
    Set-Alias -Name task -Value Add-TestTask -Scope Local
    Set-Alias -Name property -Value Get-TestProperty -Scope Local

    function Write-Build { param ($Color, $Text) }

    # Make other functions available for mocking
    function Import-DataverseSolution { param ($Path, $EnvironmentUrl, [switch] $Upgrade, [switch] $ForceOverwrite, [switch] $SkipLowerVersion, [switch] $ActivatePlugins, [switch] $PublishChanges, $TimeoutMinutes, $Environment, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformEnvironmentUrl.ps1')
    . (Join-Path $PSScriptRoot '../functions/_readSolutionArtifact.ps1')
    . (Join-Path $PSScriptRoot '../functions/_readSolutionZipManifest.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformConfigSchema.ps1')
    . (Join-Path $PSScriptRoot '../functions/_testConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_describeConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_isConfigNumber.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $task = $script:tasks['importSolutions']
    $findTask = $script:tasks['findSolutionsToImport']
    $runTask = $script:tasks['runSolutionImports']
    $checkAction = $findTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $importAction = $runTask.Jobs | Where-Object { $_ -is [scriptblock] }

    # Creates a solution zip file with a 'solution.xml' at its root
    function New-SolutionZip {
        param ([string] $Path, [string] $UniqueName, [string] $Version = '1.2.0.0', [bool] $Managed)
        $zip = [IO.Compression.ZipFile]::Open($Path, [IO.Compression.ZipArchiveMode]::Create)
        try {
            $writer = [IO.StreamWriter]::new($zip.CreateEntry('solution.xml').Open())
            $writer.Write("<ImportExportXml><SolutionManifest><UniqueName>$UniqueName</UniqueName><Version>$Version</Version><Managed>$($Managed ? 1 : 0)</Managed></SolutionManifest></ImportExportXml>")
            $writer.Dispose()
        }
        finally {
            $zip.Dispose()
        }
    }

    function New-Artifact {
        param ([string] $Name, [string[]] $PackageTypes = @('Managed'))
        $folder = Join-Path $TestDrive "artifacts/$Name"
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        @{
            schemaVersion = 1
            name = $Name
            uniqueName = "contoso_$($Name.ToLowerInvariant())"
            version = '1.2.0.0'
            packages = @($PackageTypes | ForEach-Object { @{ packageType = $_; path = "$($Name)_$_.zip" } })
        } | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $folder 'manifest.json')
        foreach ($packageType in $PackageTypes) {
            New-SolutionZip -Path (Join-Path $folder "$($Name)_$packageType.zip") -UniqueName "contoso_$($Name.ToLowerInvariant())" -Managed ($packageType -eq 'Managed')
        }
    }

    function New-Solution {
        param ([string] $Name, [hashtable] $Settings = @{})
        $solution = @{ name = $Name; packageType = $null; upgrade = $true; skipLowerVersion = $true; activatePlugins = $true; publishChanges = $null; forceOverwrite = $false }
        foreach ($key in $Settings.Keys) { $solution[$key] = $Settings[$key] }
        $solution
    }

    function New-Change {
        param ([string] $Status)
        [pscustomobject]@{ Action = 'Create'; Target = 'solution'; Description = 'version 1.2.0.0, managed'; Status = $Status }
    }
}

Describe 'importSolutions' {

    BeforeEach {
        Remove-Item -Path (Join-Path $TestDrive 'artifacts') -Recurse -Force -ErrorAction Ignore
        $SkipImportSolutions = $false
        $PowerPlatformSolutionArtifactsPath = Join-Path $TestDrive 'artifacts'
        $PowerPlatformImportTimeoutMinutes = 60
        $PowerPlatformAllowDestructive = $false
        $PowerPlatformWhatIf = $false
        $PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
        $script:PowerPlatformSolutionImports = $null
        $environment = @{ domain = 'contoso-test'; url = 'https://contoso-test.crm11.dynamics.com/' }
        $script:DeploymentConfig = @{
            ppEnvironment = $environment
            ppSolutions = @(New-Solution Core)
        }
        New-Artifact Core
        Mock Import-DataverseSolution { New-Change Changed }
    }

    Context 'Task definition' {
        It 'should run in the Deploy stage, unless it is skipped, and find the solutions before it imports them' {
            $task.After | Should -Be 'DeployCore'
            $task.Jobs | Should -Be @('findSolutionsToImport', 'runSolutionImports')

            $SkipImportSolutions = $false
            & $task.If | Should -BeTrue
            $SkipImportSolutions = $true
            & $task.If | Should -BeFalse
        }

        It 'should look for solutions in the Init stage, before the Azure sign-in, unless it is skipped' {
            $findTask.After | Should -Be 'InitCore'
            $findTask.Before | Should -Be 'connectAzure'

            $SkipImportSolutions = $false
            & $findTask.If | Should -BeTrue
            $SkipImportSolutions = $true
            & $findTask.If | Should -BeFalse
        }

        It 'should read the configuration itself, because the configuration check can be skipped' {
            $findTask.Jobs.Count | Should -Be 3
            $findTask.Jobs[0..1] | Should -Be @('readConfiguration', 'initPowerPlatformSafety')
        }

        It 'should sign in to Azure and pac only when there are solutions to import' {
            $runTask.After | Should -BeNullOrEmpty
            $runTask.Jobs.Count | Should -Be 3
            $runTask.Jobs[0..1] | Should -Be @('connectAzure', 'connectPowerPlatform')

            $script:PowerPlatformSolutionImports = $null
            [bool](& $runTask.If) | Should -BeFalse
            $script:PowerPlatformSolutionImports = @{ Imports = @() }
            [bool](& $runTask.If) | Should -BeTrue
        }

        It 'should read the properties from their environment variables, and default them' -ForEach @(
            @{ Variables = @{}; Skip = $false; Path = '_packages/powerplatform'; Timeout = 60 }
            @{ Variables = @{ ZF_DEPLOY_PP_SKIP_IMPORT_SOLUTIONS = 'yes'; ZF_DEPLOY_PP_SOLUTION_ARTIFACTS_PATH = 'out'; ZF_DEPLOY_PP_IMPORT_TIMEOUT_MINUTES = '90' }; Skip = $true; Path = 'out'; Timeout = '90' }
        ) {
            $script:environmentVariables = $Variables
            try {
                Remove-Variable SkipImportSolutions, PowerPlatformSolutionArtifactsPath, PowerPlatformImportTimeoutMinutes

                . (Join-Path $PSScriptRoot 'solution.properties.ps1')

                $SkipImportSolutions | Should -Be $Skip
                $PowerPlatformSolutionArtifactsPath | Should -Be $Path
                $PowerPlatformImportTimeoutMinutes | Should -Be $Timeout
            }
            finally {
                $script:environmentVariables = @{}
            }
        }
    }

    Context 'Checking before the sign-in' {
        It 'should find no solutions when <description>' -ForEach @(
            @{ Description = 'the configuration has none'; Config = @{ ppSolutions = @() } }
            @{ Description = 'the configuration was not read'; Config = $null }
        ) {
            $script:PowerPlatformSolutionImports = @{ Imports = @() }
            $script:DeploymentConfig = $Config

            & $checkAction

            $script:PowerPlatformSolutionImports | Should -BeNullOrEmpty
        }

        It 'should apply the defaults when the configuration was not checked' {
            $script:DeploymentConfig.ppSolutions = @(@{ name = ' Core '; publishChanges = 'yes' })

            & $checkAction

            $settings = $script:PowerPlatformSolutionImports.Imports[0].Settings
            $settings.name | Should -Be 'Core'
            $settings.upgrade | Should -BeTrue
            $settings.skipLowerVersion | Should -BeTrue
            $settings.activatePlugins | Should -BeTrue
            $settings.forceOverwrite | Should -BeFalse
            $settings.publishChanges | Should -BeTrue
        }

        It "should throw when the environment URL isn't valid, even when the configuration was not checked" {
            $environment.url = 'contoso-test.crm11.dynamics.com'

            { & $checkAction } | Should -Throw "'ppEnvironment.url' is 'contoso-test.crm11.dynamics.com'. It must be the https URL*"
        }

        It 'should report an empty item in the list' {
            $script:DeploymentConfig.ppSolutions = @((New-Solution Core), $null)

            { & $checkAction } | Should -Throw "*'ppSolutions?1?' is required.*"
        }

        It 'should report every problem in the settings' {
            $script:DeploymentConfig.ppSolutions = @(@{ packageType = 'Both' })

            { & $checkAction } | Should -Throw "The 'ppSolutions' settings have problems:*'ppSolutions?0?.name' is required.*'ppSolutions?0?.packageType' is 'Both'*"
        }

        It 'should find the zip file of each solution, in the order of the list' {
            New-Artifact Extra -PackageTypes Managed, Unmanaged
            $script:DeploymentConfig.ppSolutions = @((New-Solution Core), (New-Solution Extra @{ packageType = 'Unmanaged' }))

            & $checkAction

            $imports = $script:PowerPlatformSolutionImports
            $imports.EnvironmentUrl | Should -Be 'https://contoso-test.crm11.dynamics.com'
            $imports.TimeoutMinutes | Should -Be 60
            $imports.Imports.Name | Should -Be @('Core', 'Extra')
            $imports.Imports[1].PackageType | Should -Be 'Unmanaged'
            $imports.Imports[1].Path | Should -BeLike '*Extra_Unmanaged.zip'
        }

        It 'should find a relative artefacts folder in the deployment script folder' {
            $here = $TestDrive
            $PowerPlatformSolutionArtifactsPath = 'artifacts'

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports[0].Path | Should -Be (Join-Path $TestDrive 'artifacts/Core/Core_Managed.zip')
        }

        It 'should find a relative artefacts folder in the current folder when there is no deployment script folder' {
            $here = $null
            $PowerPlatformSolutionArtifactsPath = 'artifacts'

            Push-Location $TestDrive
            try { & $checkAction }
            finally { Pop-Location }

            $script:PowerPlatformSolutionImports.Imports[0].Path | Should -Be (Join-Path $TestDrive 'artifacts/Core/Core_Managed.zip')
        }

        It "should throw when the timeout is '<value>'" -ForEach @(
            @{ Value = '0' }
            @{ Value = '1441' }
            @{ Value = 'an hour' }
            @{ Value = '1.5' }
        ) {
            $PowerPlatformImportTimeoutMinutes = $Value

            { & $checkAction } | Should -Throw "'PowerPlatformImportTimeoutMinutes' is '$Value'. It must be a whole number of minutes, from 1 to 1440."
        }

        It 'should accept a timeout of <value>' -ForEach @(
            @{ Value = ' 1 ' }
            @{ Value = 1440 }
        ) {
            $PowerPlatformImportTimeoutMinutes = $Value

            & $checkAction

            $script:PowerPlatformSolutionImports.TimeoutMinutes | Should -Be ([int]"$Value".Trim())
        }

        It 'should throw when the configuration has no environment URL' {
            $environment.Remove('url')

            { & $checkAction } | Should -Throw "The deployment needs the URL of the Dataverse environment.*"
        }

        It 'should throw when the list has a solution twice' {
            $script:DeploymentConfig.ppSolutions = @((New-Solution Core), (New-Solution core))

            { & $checkAction } | Should -Throw "'ppSolutions' lists the solution 'core' more than once."
        }

        It "should throw when a solution's zip file is missing" {
            $script:DeploymentConfig.ppSolutions = @((New-Solution Core), (New-Solution Missing))

            { & $checkAction } | Should -Throw "The solution 'Missing' has no manifest*"
            $script:PowerPlatformSolutionImports | Should -BeNullOrEmpty
        }
    }

    Context 'Importing' {
        BeforeEach {
            & $checkAction
        }

        It 'should import each solution with its settings, and add the change to the list' {
            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 1 -ParameterFilter {
                $Path -like '*Core_Managed.zip' -and
                $EnvironmentUrl -eq 'https://contoso-test.crm11.dynamics.com' -and
                $Upgrade -and !$ForceOverwrite -and $SkipLowerVersion -and $ActivatePlugins -and !$PublishChanges -and
                $TimeoutMinutes -eq 60 -and
                $Environment.domain -eq 'contoso-test' -and
                !$AllowDestructive -and !$WhatIfMode
            }
            $PowerPlatformChanges.Count | Should -Be 1
            $PowerPlatformChanges[0].Status | Should -Be 'Changed'
        }

        It 'should pass the settings that turn the defaults off or on' {
            $script:PowerPlatformSolutionImports.Imports[0].Settings = New-Solution Core @{ upgrade = $false; skipLowerVersion = $false; activatePlugins = $false; forceOverwrite = $true; publishChanges = $true }

            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 1 -ParameterFilter {
                !$Upgrade -and $ForceOverwrite -and !$SkipLowerVersion -and !$ActivatePlugins -and $PublishChanges
            }
        }

        It 'should publish the customisations of a <packageType> solution: <expected>, when publishChanges is not set' -ForEach @(
            @{ PackageType = 'Managed'; Expected = $false }
            @{ PackageType = 'Unmanaged'; Expected = $true }
        ) {
            $script:PowerPlatformSolutionImports.Imports[0].PackageType = $PackageType

            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 1 -ParameterFilter { $PublishChanges.IsPresent -eq $Expected }
        }

        It 'should not publish an unmanaged solution when publishChanges is false' {
            $script:PowerPlatformSolutionImports.Imports[0].PackageType = 'Unmanaged'
            $script:PowerPlatformSolutionImports.Imports[0].Settings.publishChanges = $false

            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 1 -ParameterFilter { !$PublishChanges }
        }

        It 'should pass the safeguards' {
            $PowerPlatformAllowDestructive = $true
            $PowerPlatformWhatIf = $true
            Mock Import-DataverseSolution { New-Change WouldChange }

            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 1 -ParameterFilter { $AllowDestructive -and $WhatIfMode }
            $PowerPlatformChanges[0].Status | Should -Be 'WouldChange'
        }

        It 'should record a change that a real run would stop at, and go on to the next solution' {
            New-Artifact Extra
            $script:DeploymentConfig.ppSolutions = @((New-Solution Core), (New-Solution Extra))
            & $checkAction
            Mock Import-DataverseSolution { New-Change WouldStop } -ParameterFilter { $Path -like '*Core_*' }

            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 2
            $PowerPlatformChanges.Status | Should -Be @('WouldStop', 'Changed')
        }

        It 'should add no change when the environment already has the version' {
            Mock Import-DataverseSolution {}

            & $importAction

            $PowerPlatformChanges.Count | Should -Be 0
        }

        It 'should stop at the first import that fails' {
            New-Artifact Extra
            $script:DeploymentConfig.ppSolutions = @((New-Solution Core), (New-Solution Extra))
            & $checkAction
            Mock Import-DataverseSolution { throw 'The import failed' } -ParameterFilter { $Path -like '*Core_*' }

            { & $importAction } | Should -Throw 'The import failed'

            Should -Invoke Import-DataverseSolution -Exactly -Times 1
        }
    }
}
