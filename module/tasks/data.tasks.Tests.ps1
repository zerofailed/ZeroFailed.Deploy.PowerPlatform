# <copyright file="data.tasks.Tests.ps1" company="Endjin Limited">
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
    function Copy-DataverseTableDataFromBlob { param ($ContainerUrl, $Prefix, $Path) }
    function Read-DataverseTableData { param ($Path) }
    function Import-DataverseTableData { param ($EnvironmentUrl, $Data, $OwnerMap, $DefaultOwnerId, $Environment, [switch] $RunCustomLogic, [switch] $AllowDestructive, [switch] $WhatIfMode) }
    function _saveDataverseTableData { param ($EnvironmentUrl, $Tables, $Path, $Storage) }
    function _findDataverseOwnerId { param ($EnvironmentUrl, $User, $Team, $Setting, $Place) }
    function _resolvePowerPlatformChangeMode { param ($Kind, $Operation, $Environment, $AllowDestructive, $WhatIfMode) }
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformConfigSchema.ps1')
    . (Join-Path $PSScriptRoot '../functions/_testConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_describeConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_isConfigNumber.ps1')
    . (Join-Path $PSScriptRoot '../functions/_resolveAzureBlobLocation.ps1')
    . (Join-Path $PSScriptRoot '../functions/_resolveDataverseDataPath.ps1')
    . (Join-Path $PSScriptRoot '../functions/_getDataverseDataStorage.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $exportTask = $script:tasks['exportDataverseData']
    $restoreTask = $script:tasks['restoreDataverseData']
    $checkExportAction = $script:tasks['checkDataverseDataExport'].Jobs | Where-Object { $_ -is [scriptblock] }
    $checkRestoreAction = $script:tasks['checkDataverseDataRestore'].Jobs | Where-Object { $_ -is [scriptblock] }
    $exportAction = $exportTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $restoreAction = $restoreTask.Jobs | Where-Object { $_ -is [scriptblock] }

    $container = 'https://contosodata.blob.core.windows.net/backups'
    $environmentUrl = 'https://contoso-test.crm11.dynamics.com'
    $time = '[0-9]{8}T[0-9]{6}Z'

    function Set-DataProperties {
        param ([string] $RestorePath = '', [string] $RestorePrefix = '', [string] $RestoreContainerUrl = '')
        # Loading the tasks file set the properties in the scope of BeforeAll, so set them in the test's own scope, which comes first
        Set-Variable -Scope 1 -Name PowerPlatformDataPath -Value '_data'
        Set-Variable -Scope 1 -Name PowerPlatformDataRestorePath -Value $RestorePath
        Set-Variable -Scope 1 -Name PowerPlatformDataRestorePrefix -Value $RestorePrefix
        Set-Variable -Scope 1 -Name PowerPlatformDataRestoreContainerUrl -Value $RestoreContainerUrl
    }
}

Describe 'Data properties' {

    BeforeEach {
        $script:environmentVariables = @{}
    }

    It 'should keep exports in _data, and restore nothing, by default' {
        . (Join-Path $PSScriptRoot 'data.properties.ps1')

        $PowerPlatformDataPath | Should -Be '_data'
        $PowerPlatformDataRestorePath | Should -BeNullOrEmpty
        $PowerPlatformDataRestorePrefix | Should -BeNullOrEmpty
        $PowerPlatformDataRestoreContainerUrl | Should -BeNullOrEmpty
    }

    It 'should read the properties from their environment variables' {
        $script:environmentVariables = @{
            ZF_DEPLOY_PP_DATA_PATH = '/exports'
            ZF_DEPLOY_PP_DATA_RESTORE_PATH = 'data/seed'
            ZF_DEPLOY_PP_DATA_RESTORE_PREFIX = 'contoso-prod/20261216T120000Z'
            ZF_DEPLOY_PP_DATA_RESTORE_CONTAINER_URL = $container
        }

        . (Join-Path $PSScriptRoot 'data.properties.ps1')

        $PowerPlatformDataPath | Should -Be '/exports'
        $PowerPlatformDataRestorePath | Should -Be 'data/seed'
        $PowerPlatformDataRestorePrefix | Should -Be 'contoso-prod/20261216T120000Z'
        $PowerPlatformDataRestoreContainerUrl | Should -Be $container
    }
}

Describe 'The data tasks' {

    It 'should run only when asked, and check the settings before the sign-in' {
        $exportTask.After | Should -BeNullOrEmpty
        $exportTask.Before | Should -BeNullOrEmpty
        $restoreTask.After | Should -BeNullOrEmpty
        $restoreTask.Before | Should -BeNullOrEmpty
        @($exportTask.Jobs | Where-Object { $_ -is [string] }) | Should -Be @('readConfiguration', 'validatePowerPlatformConfig', 'checkDataverseDataExport', 'connectAzure', 'resolvePowerPlatformEnvironment')
        @($restoreTask.Jobs | Where-Object { $_ -is [string] }) | Should -Be @('readConfiguration', 'validatePowerPlatformConfig', 'checkDataverseDataRestore', 'initPowerPlatformSafety', 'connectAzure', 'resolvePowerPlatformEnvironment')
    }
}

Describe 'checkDataverseDataExport' {

    BeforeEach {
        $script:here = Join-Path $TestDrive 'repo'
        Set-DataProperties
        $script:DataverseDataExportSettings = $null
        $script:DeploymentConfig = @{
            ppEnvironment = @{ domain = 'contoso-test'; type = 'Sandbox'; adoptExisting = $true }
            dataTables = @('account', @{ name = 'contoso_product'; filter = 'statecode eq 0' })
        }
    }

    It 'should export the tables to a folder named after the time, with no upload' {
        & $checkExportAction

        $settings = $script:DataverseDataExportSettings
        $settings.Tables | Should -HaveCount 2
        $settings.Tables[0].name | Should -Be 'account'
        $settings.Tables[1].filter | Should -Be 'statecode eq 0'
        $settings.Path | Should -Match "^$([regex]::Escape((Join-Path $here '_data' 'contoso-test')))[\\/]$time\z"
        $settings.Storage | Should -BeNullOrEmpty
    }

    It "should upload to a prefix named after the domain and the time" {
        $script:DeploymentConfig.dataStorage = @{ containerUrl = $container }

        & $checkExportAction

        $storage = $script:DataverseDataExportSettings.Storage
        $storage.ContainerUrl | Should -Be $container
        $storage.Prefix | Should -Match "^contoso-test/$time\z"
        $script:DataverseDataExportSettings.Path | Should -Match "$($storage.Prefix.Split('/')[1])\z"
    }

    It 'should report every problem in one error' {
        $script:DeploymentConfig = @{ dataTables = @('Account'); dataStorage = @{ containerUrl = 'http://x' } }

        { & $checkExportAction } | Should -Throw "The settings of the data export have problems:*'dataTables``[0``].name' is 'Account'*'dataStorage': The container URL 'http://x' isn't valid*The export needs 'ppEnvironment.domain', to find the environment."
    }

    It 'should throw when there are no tables to export' {
        $script:DeploymentConfig.Remove('dataTables')

        { & $checkExportAction } | Should -Throw "The settings of the data export have problems:`n- 'dataTables' lists no tables, so there's nothing to export."
    }
}

Describe 'exportDataverseData' {

    BeforeEach {
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Url = $environmentUrl }
        $script:DataverseDataExportSettings = @{ Tables = @('account'); Path = '/data/contoso-test/1'; Storage = @{ ContainerUrl = $container; Prefix = 'contoso-test/1' } }
        Mock _saveDataverseTableData { [pscustomobject]@{ Path = $Path; Url = "$container/contoso-test/1"; Tables = @{ account = 2 }; ManyToMany = @{} } }
        Mock Write-Build {}
        $script:PowerPlatformWhatIf = $false
    }

    It 'should export the tables, upload them, and say how to restore them' {
        & $exportAction

        Should -Invoke _saveDataverseTableData -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $environmentUrl -and @($Tables) -join ',' -eq 'account' -and $Path -eq '/data/contoso-test/1' -and $Storage.Prefix -eq 'contoso-test/1'
        }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Exported 2 records of 1 tables from the environment 'contoso-test' to '/data/contoso-test/1'" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Uploaded the export to '$container/contoso-test/1'. To restore it, set 'PowerPlatformDataRestorePrefix' to 'contoso-test/1'." }
    }

    It 'should export the tables but not upload them in what-if mode' {
        $script:PowerPlatformWhatIf = $true
        Mock _saveDataverseTableData { [pscustomobject]@{ Path = $Path; Url = $null; Tables = @{ account = 2 }; ManyToMany = @{} } }

        & $exportAction

        Should -Invoke _saveDataverseTableData -Times 1 -ParameterFilter { $null -eq $Storage }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: would upload the export to '$container/contoso-test/1'" }
        Should -Invoke Write-Build -Times 0 -ParameterFilter { $Text -like 'Uploaded*' }
    }
}

Describe 'checkDataverseDataRestore' {

    BeforeEach {
        $script:here = Join-Path $TestDrive 'repo'
        $seed = Join-Path $here 'data' 'seed'
        $null = New-Item -ItemType Directory -Path $seed -Force
        Set-Content -Path (Join-Path $seed 'manifest.json') -Value '{}'
        Set-DataProperties -RestorePath 'data/seed'
        $script:PowerPlatformWhatIf = $false
        $script:PowerPlatformAllowDestructive = $true
        $script:DataverseDataRestoreSettings = $null
        $script:DeploymentConfig = @{ ppEnvironment = @{ domain = 'contoso-test'; type = 'Sandbox'; adoptExisting = $true } }
        Mock _resolvePowerPlatformChangeMode { 'Apply' }
    }

    It 'should restore from a folder, and back up to a folder named after the time, with no upload' {
        & $checkRestoreAction

        $settings = $script:DataverseDataRestoreSettings
        $settings.SourcePath | Should -Be $seed
        $settings.SourceStorage | Should -BeNullOrEmpty
        $settings.BackupPath | Should -Match "^$([regex]::Escape((Join-Path $here '_data' 'contoso-test')))[\\/]$time-before-restore\z"
        $settings.DownloadPath | Should -Match "[\\/]$time-download\z"
        $settings.BackupStorage | Should -BeNullOrEmpty
        $settings.Restore.runCustomLogic | Should -BeFalse
        $settings.Restore.defaultOwner | Should -BeNullOrEmpty
        $settings.Environment.domain | Should -Be 'contoso-test'
    }

    It 'should give the safeguards the environment in its normal form, when the configuration check is skipped' {
        $script:DeploymentConfig.ppEnvironment = @{ domain = ' contoso-test '; type = 'sandbox'; isProduction = 'yes'; adoptExisting = 'yes' }

        & $checkRestoreAction

        Should -Invoke _resolvePowerPlatformChangeMode -Times 1 -ParameterFilter { $Environment.isProduction -is [bool] -and $Environment.isProduction -and $Operation -like "*'contoso-test'*" }
        $script:DataverseDataRestoreSettings.Environment.isProduction | Should -BeTrue
    }

    It 'should report a missing domain once' {
        $script:DeploymentConfig.ppEnvironment = @{ type = 'Sandbox'; adoptExisting = $true }

        { & $checkRestoreAction } | Should -Throw "The settings of the data restore have problems:`n- 'ppEnvironment.domain' is required."
    }

    It 'should check that a real run allows destructive operations, before the sign-in' {
        & $checkRestoreAction

        Should -Invoke _resolvePowerPlatformChangeMode -Times 1 -ParameterFilter {
            $Kind -eq 'Destructive' -and $Operation -eq "restore table data into the environment 'contoso-test' over the records that have the same IDs" -and
            $Environment.domain -eq 'contoso-test' -and $AllowDestructive -eq $true -and $WhatIfMode -eq $false
        }
    }

    It 'should stop when the safeguards refuse the restore' {
        Mock _resolvePowerPlatformChangeMode { throw 'Not allowed.' }

        { & $checkRestoreAction } | Should -Throw 'Not allowed.'
        $script:DataverseDataRestoreSettings | Should -BeNullOrEmpty
    }

    It 'should leave the safeguards to the restore in what-if mode' {
        $script:PowerPlatformWhatIf = $true

        & $checkRestoreAction

        Should -Invoke _resolvePowerPlatformChangeMode -Times 0
        $script:DataverseDataRestoreSettings | Should -Not -BeNullOrEmpty
    }

    It 'should restore from a prefix in the container of <Source>, and back up to the environment container' -ForEach @(
        @{ Source = 'dataStorage'; Property = ''; Expected = 'https://contosodata.blob.core.windows.net/backups' }
        @{ Source = 'the property'; Property = 'https://contosoprod.blob.core.windows.net/exports/'; Expected = 'https://contosoprod.blob.core.windows.net/exports' }
    ) {
        Set-DataProperties -RestorePrefix '/contoso-prod/20261216T120000Z/' -RestoreContainerUrl $Property
        $script:DeploymentConfig.dataStorage = @{ containerUrl = $container; prefix = 'backups' }

        & $checkRestoreAction

        $settings = $script:DataverseDataRestoreSettings
        $settings.SourcePath | Should -BeNullOrEmpty
        $settings.SourceStorage.ContainerUrl | Should -Be $Expected
        $settings.SourceStorage.Prefix | Should -Be 'contoso-prod/20261216T120000Z'
        $settings.BackupStorage.ContainerUrl | Should -Be $container
        $settings.BackupStorage.Prefix | Should -Match "^backups/$time-before-restore\z"
    }

    It 'should throw when <Case>' -ForEach @(
        @{ Case = 'no export is given'; Path = ''; Prefix = ''; Expected = "*- The restore needs the export to restore: set 'PowerPlatformDataRestorePath' to its folder, or 'PowerPlatformDataRestorePrefix' to its prefix in Azure Blob Storage." }
        @{ Case = 'both are given'; Path = 'data/seed'; Prefix = 'p'; Expected = "*- 'PowerPlatformDataRestorePath' and 'PowerPlatformDataRestorePrefix' are both set. Set only one of them, to say which export to restore." }
        @{ Case = 'a container is given for a folder'; Path = 'data/seed'; Prefix = ''; RestoreContainer = 'https://contosodata.blob.core.windows.net/backups'; Expected = "*- 'PowerPlatformDataRestoreContainerUrl' is set, but it applies only to 'PowerPlatformDataRestorePrefix', and the restore uses the folder in 'PowerPlatformDataRestorePath'. Clear one of them." }
        @{ Case = 'the folder has no manifest'; Path = 'data'; Prefix = ''; Expected = "*- 'PowerPlatformDataRestorePath' is 'data', but the folder '*data' has no manifest.json, so it doesn't hold a complete export." }
        @{ Case = 'a prefix has no container'; Path = ''; Prefix = 'p'; Expected = "*- 'PowerPlatformDataRestorePrefix' needs a container: set 'PowerPlatformDataRestoreContainerUrl', or 'dataStorage.containerUrl' in the environment's configuration." }
        @{ Case = 'the prefix is not valid'; Path = ''; Prefix = 'p.'; RestoreContainer = 'https://contosodata.blob.core.windows.net/backups'; Expected = "*- The prefix 'p.' isn't valid.*" }
    ) {
        Set-DataProperties -RestorePath $Path -RestorePrefix $Prefix -RestoreContainerUrl "$RestoreContainer"

        { & $checkRestoreAction } | Should -Throw "The settings of the data restore have problems:`n$Expected"
        Should -Invoke _resolvePowerPlatformChangeMode -Times 0
    }

    It 'should report a container URL in dataStorage that is not valid once, for a restore from a prefix' {
        Set-DataProperties -RestorePrefix 'contoso-prod/1'
        $script:DeploymentConfig.dataStorage = @{ containerUrl = "$container`?sig=x" }

        { & $checkRestoreAction } | Should -Throw "The settings of the data restore have problems:`n- 'dataStorage': The container URL '$container`?sig=x' isn't valid.*"
        try { & $checkRestoreAction } catch { @($_.Exception.Message -split "`n" | Where-Object { $_ -like '- *' }) | Should -HaveCount 1 }
    }

    It 'should report the problems in the settings and the missing domain together' {
        $script:DeploymentConfig = @{ dataRestore = @{ defaultOwner = 'Restore User' } }

        { & $checkRestoreAction } | Should -Throw "The settings of the data restore have problems:*'dataRestore.defaultOwner' is 'Restore User'*The restore needs 'ppEnvironment.domain', to find the environment."
    }
}

Describe 'restoreDataverseData' {

    BeforeEach {
        $script:PowerPlatformWhatIf = $false
        $script:PowerPlatformAllowDestructive = $true
        $script:PowerPlatformChanges = [System.Collections.Generic.List[object]]::new()
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Url = $environmentUrl }
        $script:DeploymentConfig = @{ ppEnvironment = @{ domain = 'contoso-test'; type = 'Sandbox'; isProduction = 'no'; adoptExisting = $true } }
        $script:DataverseDataRestoreSettings = @{
            Environment = @{ domain = 'contoso-test'; isProduction = $false }
            Restore = @{
                defaultOwner = 'restore@contoso.com'
                ownerMap = @{
                    'aaaaaaaa-0000-0000-0000-000000000001' = @{ user = '11111111-1111-1111-1111-111111111111'; team = $null }
                    'aaaaaaaa-0000-0000-0000-000000000002' = @{ user = $null; team = 'Contoso makers' }
                }
                runCustomLogic = $true
            }
            SourcePath = '/repo/data/seed'
            SourceStorage = $null
            DownloadPath = '/repo/_data/contoso-test/1-download'
            BackupPath = '/repo/_data/contoso-test/1-before-restore'
            BackupStorage = @{ ContainerUrl = $container; Prefix = 'contoso-test/1-before-restore' }
        }
        $script:data = @{ Tables = [ordered]@{ zfs_product = @(); account = @() }; ManyToMany = @{} }
        Mock Read-DataverseTableData { $script:data }
        Mock Copy-DataverseTableDataFromBlob { [pscustomobject]@{ Path = $Path; Files = 3 } }
        Mock _findDataverseOwnerId { $Team ? 'team-id' : ($User -like '*@*' ? 'default-id' : 'mapped-id') }
        Mock _saveDataverseTableData { [pscustomobject]@{ Path = $Path; Url = "$container/$($Storage.Prefix)"; Tables = @{}; ManyToMany = @{} } }
        Mock Import-DataverseTableData { [pscustomobject]@{ Order = @('account', 'zfs_product'); Changes = @([pscustomobject]@{ Action = 'Update' }) } }
        Mock Write-Build {}
    }

    It 'should read the folder, find the owners, back up the tables, and then restore them' {
        & $restoreAction

        Should -Invoke Copy-DataverseTableDataFromBlob -Times 0
        Should -Invoke Read-DataverseTableData -Times 1 -ParameterFilter { $Path -eq '/repo/data/seed' }
        Should -Invoke _findDataverseOwnerId -Times 1 -ParameterFilter { $EnvironmentUrl -eq $environmentUrl -and $User -eq 'restore@contoso.com' -and $Setting -eq 'dataRestore.defaultOwner' -and $Place -eq "the environment 'contoso-test'" }
        Should -Invoke _findDataverseOwnerId -Times 1 -ParameterFilter { $User -eq '11111111-1111-1111-1111-111111111111' -and !$Team -and $Setting -eq "dataRestore.ownerMap['aaaaaaaa-0000-0000-0000-000000000001']" }
        Should -Invoke _findDataverseOwnerId -Times 1 -ParameterFilter { $Team -eq 'Contoso makers' -and !$User -and $Setting -eq "dataRestore.ownerMap['aaaaaaaa-0000-0000-0000-000000000002']" }
        Should -Invoke _saveDataverseTableData -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $environmentUrl -and (@($Tables) -join ',') -eq 'account,zfs_product' -and $Path -eq '/repo/_data/contoso-test/1-before-restore' -and $Storage.Prefix -eq 'contoso-test/1-before-restore'
        }
        Should -Invoke Import-DataverseTableData -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $environmentUrl -and $Data -eq $script:data -and $DefaultOwnerId -eq 'default-id' -and $OwnerMap['aaaaaaaa-0000-0000-0000-000000000001'] -eq 'mapped-id' -and $OwnerMap['aaaaaaaa-0000-0000-0000-000000000002'] -eq 'team-id' -and
            $Environment.isProduction -eq $false -and $Environment.isProduction -is [bool] -and $RunCustomLogic -and $AllowDestructive -and !$WhatIfMode
        }
        $PowerPlatformChanges | Should -HaveCount 1
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Backed up the tables account, zfs_product from the environment 'contoso-test' to '/repo/_data/contoso-test/1-before-restore' and '$container/contoso-test/1-before-restore'" }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "Restored the tables account, zfs_product into the environment 'contoso-test'" }
    }

    It 'should download an export from Blob Storage, and restore the download' {
        $script:DataverseDataRestoreSettings.SourcePath = $null
        $script:DataverseDataRestoreSettings.SourceStorage = @{ ContainerUrl = $container; Prefix = 'contoso-prod/1' }

        & $restoreAction

        Should -Invoke Copy-DataverseTableDataFromBlob -Times 1 -ParameterFilter { $ContainerUrl -eq $container -and $Prefix -eq 'contoso-prod/1' -and $Path -eq '/repo/_data/contoso-test/1-download' }
        Should -Invoke Read-DataverseTableData -Times 1 -ParameterFilter { $Path -eq '/repo/_data/contoso-test/1-download' }
    }

    It 'should pass no owners when the settings have none' {
        $script:DataverseDataRestoreSettings.Restore = @{ defaultOwner = $null; ownerMap = $null; runCustomLogic = $false }

        & $restoreAction

        Should -Invoke _findDataverseOwnerId -Times 0
        Should -Invoke Import-DataverseTableData -Times 1 -ParameterFilter { !$DefaultOwnerId -and $OwnerMap.Count -eq 0 -and !$RunCustomLogic }
    }

    It 'should not back up in what-if mode, and restore in what-if mode' {
        $script:PowerPlatformWhatIf = $true

        & $restoreAction

        Should -Invoke _saveDataverseTableData -Times 0
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: would back up the tables account, zfs_product from the environment 'contoso-test' before the restore" }
        Should -Invoke Import-DataverseTableData -Times 1 -ParameterFilter { $WhatIfMode }
        Should -Invoke Write-Build -Times 0 -ParameterFilter { $Text -like 'Restored*' }
    }

    It 'should stop before the backup when an owner is not found' {
        Mock _findDataverseOwnerId { throw 'No such user.' }

        { & $restoreAction } | Should -Throw 'No such user.'
        Should -Invoke _saveDataverseTableData -Times 0
        Should -Invoke Import-DataverseTableData -Times 0
    }

    It 'should stop before the restore when the backup fails' {
        Mock _saveDataverseTableData { throw 'The backup failed.' }

        { & $restoreAction } | Should -Throw 'The backup failed.'
        Should -Invoke Import-DataverseTableData -Times 0
    }

    It 'should report the changes that the restore made before an error' {
        Mock Import-DataverseTableData {
            $exception = [System.Exception]::new('The restore failed.')
            $exception.Data['PowerPlatformChanges'] = @([pscustomobject]@{ Action = 'Create' }, [pscustomobject]@{ Action = 'Update' })
            throw $exception
        }

        { & $restoreAction } | Should -Throw 'The restore failed.'
        $PowerPlatformChanges | Should -HaveCount 2
    }
}
