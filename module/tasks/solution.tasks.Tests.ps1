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
    function Register-OnExitAction { param ([scriptblock] $Action) }

    # Make other functions available for mocking
    function Import-DataverseSolution { param ($Path, $EnvironmentUrl, [switch] $Upgrade, [switch] $ForceOverwrite, [switch] $SkipLowerVersion, [switch] $ActivatePlugins, [switch] $PublishChanges, $TimeoutMinutes, $Environment, [switch] $AllowDestructive, [switch] $WhatIfMode, $SettingsFile) }
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformEnvironmentUrl.ps1')
    . (Join-Path $PSScriptRoot '../functions/_newPowerPlatformChange.ps1')
    . (Join-Path $PSScriptRoot '../functions/_resolvePowerPlatformChangeMode.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformEnvironmentSafety.ps1')
    . (Join-Path $PSScriptRoot '../functions/_readSolutionArtifact.ps1')
    . (Join-Path $PSScriptRoot '../functions/_readSolutionZipManifest.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformConfigSchema.ps1')
    . (Join-Path $PSScriptRoot '../functions/_testConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_describeConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_isConfigNumber.ps1')
    . (Join-Path $PSScriptRoot '../functions/_readDeploymentSettingsValues.ps1')
    . (Join-Path $PSScriptRoot '../functions/Merge-DeploymentSettings.ps1')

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
        param ([string] $Name, [string[]] $PackageTypes = @('Managed'), [object] $Template)
        $folder = Join-Path $TestDrive "artifacts/$Name"
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        if ($null -ne $Template) {
            $Template | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $folder 'deploymentSettings.template.json')
        }
        @{
            schemaVersion = 1
            name = $Name
            uniqueName = "contoso_$($Name.ToLowerInvariant())"
            version = '1.2.0.0'
            packages = @($PackageTypes | ForEach-Object { @{ packageType = $_; path = "$($Name)_$_.zip" } })
            deploymentSettingsTemplate = $null -ne $Template ? 'deploymentSettings.template.json' : $null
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

    # A template like the one that 'pac solution create-settings' writes, with one environment variable and one connection reference
    function New-Template {
        @{
            EnvironmentVariables = @(@{ SchemaName = 'contoso_ApiUrl'; Value = '' })
            ConnectionReferences = @(@{ LogicalName = 'contoso_dataverse'; ConnectionId = ''; ConnectorId = '/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps' })
        }
    }

    function Set-SettingsFile {
        param ([string] $Content, [string] $Name = 'test')
        New-Item -ItemType Directory -Path (Join-Path $TestDrive 'settings') -Force | Out-Null
        Set-Content -Path (Join-Path $TestDrive "settings/$Name.json") -Value $Content
    }
}

Describe 'importSolutions' {

    BeforeEach {
        Remove-Item -Path (Join-Path $TestDrive 'artifacts'), (Join-Path $TestDrive 'settings') -Recurse -Force -ErrorAction Ignore
        $EnvironmentName = 'test'
        $PowerPlatformDeploymentSettingsPath = Join-Path $TestDrive 'settings'
        $SkipImportSolutions = $false
        $PowerPlatformSolutionArtifactsPath = Join-Path $TestDrive 'artifacts'
        $PowerPlatformImportTimeoutMinutes = 60
        $PowerPlatformAllowDestructive = $false
        $PowerPlatformWhatIf = $false
        $PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
        $script:PowerPlatformSolutionImports = $null
        # 'resolvePowerPlatformEnvironment' sets this before 'runSolutionImports' runs
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = 'env-1'; Url = 'https://contoso-test.crm11.dynamics.com'; Exists = $true }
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

        It 'should sign in to Azure and pac, and find the environment, only when there are solutions to import' {
            $runTask.After | Should -BeNullOrEmpty
            $runTask.Jobs.Count | Should -Be 4
            $runTask.Jobs[0..2] | Should -Be @('connectAzure', 'connectPowerPlatform', 'resolvePowerPlatformEnvironment')

            $script:PowerPlatformSolutionImports = $null
            [bool](& $runTask.If) | Should -BeFalse
            $script:PowerPlatformSolutionImports = @{ Imports = @() }
            [bool](& $runTask.If) | Should -BeTrue
        }

        It 'should read the properties from their environment variables, and default them' -ForEach @(
            @{ Variables = @{}; Skip = $false; Path = '_packages/powerplatform'; Timeout = 60; SettingsPath = 'deploymentSettings' }
            @{ Variables = @{ ZF_DEPLOY_PP_SKIP_IMPORT_SOLUTIONS = 'yes'; ZF_DEPLOY_PP_SOLUTION_ARTIFACTS_PATH = 'out'; ZF_DEPLOY_PP_IMPORT_TIMEOUT_MINUTES = '90'; ZF_DEPLOY_PP_DEPLOYMENT_SETTINGS_PATH = 'values' }; Skip = $true; Path = 'out'; Timeout = '90'; SettingsPath = 'values' }
        ) {
            $script:environmentVariables = $Variables
            try {
                Remove-Variable SkipImportSolutions, PowerPlatformSolutionArtifactsPath, PowerPlatformImportTimeoutMinutes, PowerPlatformDeploymentSettingsPath

                . (Join-Path $PSScriptRoot 'solution.properties.ps1')

                $SkipImportSolutions | Should -Be $Skip
                $PowerPlatformSolutionArtifactsPath | Should -Be $Path
                $PowerPlatformImportTimeoutMinutes | Should -Be $Timeout
                $PowerPlatformDeploymentSettingsPath | Should -Be $SettingsPath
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

        It 'should not need the environment URL, because the environment might not exist until the Provision stage' {
            $environment.Remove('url')

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports.Name | Should -Be 'Core'
        }

        It "should throw when the configuration has no environment domain, because <description>, so that 'resolvePowerPlatformEnvironment' can't fail after the Provision stage" -ForEach @(
            @{ Description = 'there is no ppEnvironment'; Domain = $null; NoEnvironment = $true }
            @{ Description = 'the domain is missing'; Domain = $null; NoEnvironment = $false }
            @{ Description = 'the domain is blank'; Domain = '  '; NoEnvironment = $false }
        ) {
            if ($noEnvironment) {
                $script:DeploymentConfig.Remove('ppEnvironment')
            }
            else {
                $environment.Remove('url')
                $environment.domain = $domain
            }

            { & $checkAction } | Should -Throw "The deployment needs 'ppEnvironment.domain' in the environment's configuration, to find the environment."
            $script:PowerPlatformSolutionImports | Should -BeNullOrEmpty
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

    Context 'Deployment settings' {
        BeforeEach {
            Remove-Item -Path (Join-Path $TestDrive 'artifacts') -Recurse -Force
            New-Artifact Core -Template (New-Template)
            Mock Write-Warning {}
            $script:exitActions = [System.Collections.Generic.List[scriptblock]]::new()
            Mock Register-OnExitAction { $script:exitActions.Add($Action) }
        }

        AfterEach {
            # Run the clean-up that the task registered, as the end of the run would
            $script:exitActions | ForEach-Object { & $_ }
        }

        It 'should not write deployment settings when the build made no template' {
            Remove-Item -Path (Join-Path $TestDrive 'artifacts') -Recurse -Force
            New-Artifact Core
            Set-SettingsFile '{ "Core": {} }'

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports[0].SettingsFile | Should -BeNullOrEmpty
            Should -Invoke Write-Warning -Times 0
        }

        It "should fill in the template with the environment's values" {
            Set-SettingsFile '{ "core": { "environmentVariables": { "CONTOSO_APIURL": "https://api.example.com" }, "connectionReferences": { "contoso_dataverse": "abc123" } } }'

            & $checkAction

            $settingsFile = $script:PowerPlatformSolutionImports.Imports[0].SettingsFile
            $settingsFile | Should -BeLike '*zf-deploy-pp-settings-*Core.json'
            $settings = Get-Content -Raw $settingsFile | ConvertFrom-Json
            $settings.EnvironmentVariables.SchemaName | Should -BeExactly 'contoso_ApiUrl'
            $settings.EnvironmentVariables.Value | Should -Be 'https://api.example.com'
            $settings.ConnectionReferences.ConnectionId | Should -Be 'abc123'
            Should -Invoke Write-Warning -Times 0
        }

        It 'should warn about the items without a value, and pass the ones with a value' {
            Set-SettingsFile '{ "Core": { "connectionReferences": { "contoso_dataverse": "abc123" } } }'

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports[0].SettingsFile | Should -Not -BeNullOrEmpty
            Should -Invoke Write-Warning -Times 1 -ParameterFilter {
                $Message -like "The solution 'Core' has no values for the environment variables 'contoso_ApiUrl', in '*test.json'. The import leaves them as they are in the environment."
            }
        }

        It 'should warn, and pass no settings, when <description>' -ForEach @(
            @{ Description = 'there is no file for the environment'; TargetName = 'test'; Expected = "*because there's no deployment settings file at '*test.json'.*" }
            @{ Description = 'there is no environment name'; TargetName = ''; Expected = "*because there's no deployment settings file: 'EnvironmentName' or 'PowerPlatformDeploymentSettingsPath' is empty.*" }
        ) {
            $EnvironmentName = $TargetName
            $script:warnings = [System.Collections.Generic.List[string]]::new()
            Mock Write-Warning { $script:warnings.Add($Message) }

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports[0].SettingsFile | Should -BeNullOrEmpty
            $script:warnings | Should -HaveCount 1
            $script:warnings[0] | Should -BeLike "The solution 'Core' has no values for the environment variables 'contoso_ApiUrl' and the connection references 'contoso_dataverse', $Expected"
        }

        It 'should remove the temporary folder when the run ends' {
            Set-SettingsFile '{ "Core": { "environmentVariables": { "contoso_ApiUrl": "https://api.example.com" } } }'

            & $checkAction

            $folder = Split-Path $script:PowerPlatformSolutionImports.Imports[0].SettingsFile -Parent
            $folder | Should -Be $script:PowerPlatformSolutionImports.SettingsFolder
            Test-Path $folder | Should -BeTrue
            $script:exitActions | Should -HaveCount 1
            & $script:exitActions[0]
            Test-Path $folder | Should -BeFalse
        }

        It 'should not keep a file for a solution without values' {
            & $checkAction

            $folder = $script:PowerPlatformSolutionImports.SettingsFolder
            $folder | Should -BeLike '*zf-deploy-pp-settings-*'
            Get-ChildItem -LiteralPath $folder | Should -BeNullOrEmpty
        }

        It 'should find the file for the environment in another case' {
            Set-SettingsFile '{ "Core": { "environmentVariables": { "contoso_ApiUrl": "https://api.example.com" } } }' -Name 'TEST'

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports[0].SettingsFile | Should -Not -BeNullOrEmpty
        }

        It 'should throw when there are files for the environment in two cases, even when one has the exact case' -Skip:$IsWindows -ForEach @(
            @{ Names = @('TEST', 'Test'); Expected = 'TEST.json, Test.json' }
            @{ Names = @('test', 'Test'); Expected = 'Test.json, test.json' }
        ) {
            $Names | ForEach-Object { Set-SettingsFile '{}' -Name $_ }

            { & $checkAction } | Should -Throw "The folder '*settings' has more than one deployment settings file for the environment 'test': $Expected. Keep one of them."
        }

        It 'should use the CI job temporary folder, readable only by the current user' {
            $runnerTemp = Join-Path $TestDrive 'runner-temp'
            New-Item -ItemType Directory -Path $runnerTemp | Out-Null
            $previous = $env:RUNNER_TEMP
            $env:RUNNER_TEMP = $runnerTemp
            try {
                & $checkAction
            }
            finally {
                $env:RUNNER_TEMP = $previous
            }

            $folder = $script:PowerPlatformSolutionImports.SettingsFolder
            $folder | Should -BeLike (Join-Path $runnerTemp 'zf-deploy-pp-settings-*')
            if (!$IsWindows) {
                (Get-Item $folder).UnixFileMode | Should -Be ([IO.UnixFileMode]'UserRead, UserWrite, UserExecute')
            }
        }

        It 'should name a mistyped connection reference as the file has it' {
            Set-SettingsFile '{ "Core": { "connectionReferences": { "contoso_typo": "abc", "contoso_other": "def" } } }'

            { & $checkAction } | Should -Throw "The deployment settings file '*test.json' has 'Core.connectionReferences.contoso_other', 'Core.connectionReferences.contoso_typo', which the solution's deployment settings template doesn't list. It lists: contoso_dataverse."
        }

        It 'should report a broken template as it is, even when the file has values for the solution' {
            Set-SettingsFile '{ "Core": {} }'
            Set-Content -Path (Join-Path $TestDrive 'artifacts/Core/deploymentSettings.template.json') -Value '{ nope'

            { & $checkAction } | Should -Throw "The deployment settings template '*' isn't valid JSON.*"
        }

        It 'should not warn when the template lists nothing' {
            Remove-Item -Path (Join-Path $TestDrive 'artifacts') -Recurse -Force
            New-Artifact Core -Template @{ EnvironmentVariables = @(); ConnectionReferences = @() }

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports[0].SettingsFile | Should -BeNullOrEmpty
            Should -Invoke Write-Warning -Times 0
        }

        It 'should find a relative settings folder in the deployment script folder' {
            $here = $TestDrive
            $PowerPlatformDeploymentSettingsPath = 'settings'
            Set-SettingsFile '{ "Core": { "environmentVariables": { "contoso_ApiUrl": "https://api.example.com" } } }'

            & $checkAction

            $script:PowerPlatformSolutionImports.Imports[0].SettingsFile | Should -Not -BeNullOrEmpty
        }

        It 'should throw when the file has values for a solution that ppSolutions does not list' {
            Set-SettingsFile '{ "Core": {}, "Other": {}, "Another": {} }'

            { & $checkAction } | Should -Throw "The deployment settings file '*test.json' has values for 'Another', 'Other', which 'ppSolutions' doesn't list."
            $script:PowerPlatformSolutionImports | Should -BeNullOrEmpty
        }

        It 'should throw when the file has values for a solution with no template' {
            Remove-Item -Path (Join-Path $TestDrive 'artifacts') -Recurse -Force
            New-Artifact Core
            Set-SettingsFile '{ "Core": { "environmentVariables": { "contoso_ApiUrl": "https://api.example.com" } } }'

            { & $checkAction } | Should -Throw "The deployment settings file '*test.json' has values for the solution 'Core', but the build didn't create a deployment settings template for it.*"
        }

        It 'should throw when the file names an item that the template does not list' {
            Set-SettingsFile '{ "Core": { "environmentVariables": { "contoso_Typo": "x" } } }'

            { & $checkAction } | Should -Throw "The deployment settings file '*test.json' has 'Core.environmentVariables.contoso_Typo', which the solution's deployment settings template doesn't list. It lists: contoso_ApiUrl."
            $script:PowerPlatformSolutionImports | Should -BeNullOrEmpty
        }

        It 'should throw when the file has problems' {
            Set-SettingsFile '{ "Core": { "environmentVariables": { "contoso_ApiUrl": 5 } } }'

            { & $checkAction } | Should -Throw "The deployment settings file '*test.json' has problems:*"
        }

        It 'should pass the settings file to the import' {
            Set-SettingsFile '{ "Core": { "environmentVariables": { "contoso_ApiUrl": "https://api.example.com" } } }'
            & $checkAction
            $settingsFile = $script:PowerPlatformSolutionImports.Imports[0].SettingsFile

            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 1 -ParameterFilter { $SettingsFile -eq $settingsFile }
        }
    }

    Context 'Importing' {
        BeforeEach {
            & $checkAction
        }

        It 'should record each import as a change it would make, without reading the environment, when the environment would be created in what-if mode' {
            New-Artifact Extra
            $script:DeploymentConfig.ppSolutions = @((New-Solution Core), (New-Solution Extra))
            & $checkAction
            $PowerPlatformWhatIf = $true
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }

            & $importAction

            Should -Invoke Import-DataverseSolution -Times 0
            $PowerPlatformChanges.Count | Should -Be 2
            $PowerPlatformChanges.Status | Should -Be @('WouldChange', 'WouldChange')
            $PowerPlatformChanges.Action | Should -Be @('Create', 'Create')
            $PowerPlatformChanges[0].Target | Should -Be "solution 'contoso_core'"
            $PowerPlatformChanges[0].Description | Should -Be 'version 1.2.0.0, managed, into the new environment'
        }

        It 'should record an import with force-overwrite as one that a real run would stop at, when the environment would be created in what-if mode' {
            $script:DeploymentConfig.ppSolutions = @(New-Solution Core @{ forceOverwrite = $true })
            & $checkAction
            $PowerPlatformWhatIf = $true
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }
            Mock Write-Warning {}
            Mock Write-Build {}

            & $importAction

            Should -Invoke Import-DataverseSolution -Times 0
            $PowerPlatformChanges.Count | Should -Be 1
            $PowerPlatformChanges[0].Action | Should -Be 'Overwrite'
            $PowerPlatformChanges[0].Status | Should -Be 'WouldStop'
            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*import the solution 'contoso_core' 1.2.0.0 with force-overwrite*" }
            Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: a real run would stop before it imports the solution 'contoso_core' 1.2.0.0" }
        }

        It 'should record an import with force-overwrite as one that a real run would make, when destructive changes are allowed' {
            $script:DeploymentConfig.ppSolutions = @(New-Solution Core @{ forceOverwrite = $true })
            & $checkAction
            $PowerPlatformWhatIf = $true
            $PowerPlatformAllowDestructive = $true
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }

            & $importAction

            $PowerPlatformChanges[0].Action | Should -Be 'Overwrite'
            $PowerPlatformChanges[0].Status | Should -Be 'WouldChange'
        }

        It 'should throw when the environment does not exist outside what-if mode' {
            $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Id = $null; Url = $null; Exists = $false }

            { & $importAction } | Should -Throw "The environment 'contoso-test' doesn't exist, so the deployment can't import the solution 'contoso_core'."
            Should -Invoke Import-DataverseSolution -Times 0
        }

        It 'should import each solution with its settings, and add the change to the list' {
            & $importAction

            Should -Invoke Import-DataverseSolution -Exactly -Times 1 -ParameterFilter {
                $Path -like '*Core_Managed.zip' -and
                $EnvironmentUrl -eq 'https://contoso-test.crm11.dynamics.com' -and
                $Upgrade -and !$ForceOverwrite -and $SkipLowerVersion -and $ActivatePlugins -and !$PublishChanges -and
                $TimeoutMinutes -eq 60 -and
                $Environment.domain -eq 'contoso-test' -and
                !$AllowDestructive -and !$WhatIfMode -and !$SettingsFile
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
