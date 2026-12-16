# <copyright file="data.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/data.properties.ps1

# Synopsis: Exports the records of the tables in 'dataTables' from the environment to a folder in 'PowerPlatformDataPath', and uploads the export to Azure Blob Storage when the configuration has 'dataStorage'. It doesn't run in a stage, so run it on its own, such as with './deploy.ps1 -Tasks exportDataverseData'.
# It changes nothing in Power Platform, so it exports in what-if mode too, but doesn't upload. It checks the whole configuration first, as the Init stage does, because it runs on its own.
task exportDataverseData readConfiguration,validatePowerPlatformConfig,checkDataverseDataExport,connectAzure,resolvePowerPlatformEnvironment,{

    $settings = $script:DataverseDataExportSettings
    $environment = $script:PowerPlatformEnvironment
    # Don't copy the environment's data to another place in what-if mode
    $whatIf = $PowerPlatformWhatIf -eq $true
    $result = _saveDataverseTableData -EnvironmentUrl $environment.Url -Tables $settings.Tables -Path $settings.Path -Storage ($whatIf ? $null : $settings.Storage)

    $records = ($result.Tables.Values | Measure-Object -Sum).Sum
    Write-Build Green "Exported $records records of $($result.Tables.Count) tables from the environment '$($environment.Domain)' to '$($result.Path)'"
    if ($whatIf -and $settings.Storage) {
        Write-Build Yellow "What-if: would upload the export to '$($settings.Storage.ContainerUrl)/$($settings.Storage.Prefix)'"
    }
    if ($result.Url) {
        Write-Build Green "Uploaded the export to '$($result.Url)'. To restore it, set 'PowerPlatformDataRestorePrefix' to '$($settings.Storage.Prefix)'."
    }
}

# Synopsis: Checks the settings of 'exportDataverseData' before 'connectAzure' signs in, and works out where the export goes.
task checkDataverseDataExport readConfiguration,{

    $config = $script:DeploymentConfig ? $script:DeploymentConfig : @{}
    $schema = _getPowerPlatformConfigSchema
    $errors = [System.Collections.Generic.List[string]]::new()
    # Apply the normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $tables = $config.dataTables ? (_testConfigValue -Value $config.dataTables -Schema $schema.dataTables -Path 'dataTables' -Errors $errors) : @()
    $storage = $config.dataStorage ? (_testConfigValue -Value $config.dataStorage -Schema $schema.dataStorage -Path 'dataStorage' -Errors $errors) : $null
    $environment = $config.ppEnvironment ? (_testConfigValue -Value $config.ppEnvironment -Schema $schema.ppEnvironment -Path 'ppEnvironment' -Errors $errors) : $null
    if (!$config.ppEnvironment) {
        $errors.Add("The export needs 'ppEnvironment.domain', to find the environment.")
    }
    if ($errors.Count -eq 0 -and @($tables).Count -eq 0) {
        $errors.Add("'dataTables' lists no tables, so there's nothing to export.")
    }
    if ($errors.Count -gt 0) {
        throw "The settings of the data export have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    $domain = $environment.domain
    $time = [datetime]::UtcNow.ToString("yyyyMMdd'T'HHmmss'Z'", [cultureinfo]::InvariantCulture)
    $script:DataverseDataExportSettings = @{
        Tables = @($tables)
        Path = Join-Path (_resolveDataverseDataPath -Path $PowerPlatformDataPath -Property 'PowerPlatformDataPath' -Root $here) $domain $time
        Storage = _getDataverseDataStorage -Storage $storage -Domain $domain -Name $time
    }
}

# Synopsis: Restores an export into the environment, from the folder in 'PowerPlatformDataRestorePath' or the prefix in 'PowerPlatformDataRestorePrefix'. It backs up the same tables from the environment first. The restore overwrites records, so it needs 'PowerPlatformAllowDestructive'. It doesn't run in a stage, so run it on its own, such as with './deploy.ps1 -Tasks restoreDataverseData'.
task restoreDataverseData readConfiguration,validatePowerPlatformConfig,checkDataverseDataRestore,initPowerPlatformSafety,connectAzure,resolvePowerPlatformEnvironment,{

    $settings = $script:DataverseDataRestoreSettings
    $environment = $script:PowerPlatformEnvironment
    $place = "the environment '$($environment.Domain)'"
    $whatIf = $PowerPlatformWhatIf -eq $true

    $source = $settings.SourcePath
    if ($settings.SourceStorage) {
        $download = Copy-DataverseTableDataFromBlob -ContainerUrl $settings.SourceStorage.ContainerUrl -Prefix $settings.SourceStorage.Prefix -Path $settings.DownloadPath
        $source = $download.Path
        Write-Build White "Downloaded the export at '$($settings.SourceStorage.ContainerUrl)/$($settings.SourceStorage.Prefix)' to '$source'"
    }
    $data = Read-DataverseTableData -Path $source

    # Find the owners before the backup, so that a mistake in the settings stops the restore before it does anything
    $restore = $settings.Restore
    $defaultOwnerId = $null
    if ($restore.defaultOwner) {
        $defaultOwnerId = _findDataverseOwnerId -EnvironmentUrl $environment.Url -User $restore.defaultOwner -Setting 'dataRestore.defaultOwner' -Place $place
    }
    $ownerMap = @{}
    foreach ($key in @($restore.ownerMap.Keys | Sort-Object)) {
        $owner = $restore.ownerMap[$key]
        $find = @{ EnvironmentUrl = $environment.Url; Setting = "dataRestore.ownerMap['$key']"; Place = $place }
        $ownerMap[$key] = $owner.team ? (_findDataverseOwnerId @find -Team $owner.team) : (_findDataverseOwnerId @find -User $owner.user)
    }

    # Back up every record of each table, because the restore can overwrite any record with the same ID as a record in the data
    $tables = @($data.Tables.Keys | Sort-Object)
    if ($whatIf) {
        Write-Build Yellow "What-if: would back up the tables $($tables -join ', ') from $place before the restore"
    }
    else {
        $backup = _saveDataverseTableData -EnvironmentUrl $environment.Url -Tables $tables -Path $settings.BackupPath -Storage $settings.BackupStorage
        Write-Build Green "Backed up the tables $($tables -join ', ') from $place to '$($backup.Path)'$($backup.Url ? " and '$($backup.Url)'" : '')"
    }

    $splat = @{
        EnvironmentUrl = $environment.Url
        Data = $data
        OwnerMap = $ownerMap
        DefaultOwnerId = $defaultOwnerId
        Environment = $settings.Environment
        RunCustomLogic = $restore.runCustomLogic -eq $true
        AllowDestructive = $PowerPlatformAllowDestructive -eq $true
        WhatIfMode = $whatIf
    }
    try {
        $result = Import-DataverseTableData @splat
    }
    catch {
        # Report the changes that the restore made before the error
        foreach ($change in @($_.Exception.Data['PowerPlatformChanges'])) {
            if ($change) { $PowerPlatformChanges.Add($change) }
        }
        throw
    }
    foreach ($change in @($result.Changes)) {
        $PowerPlatformChanges.Add($change)
    }
    if (!$whatIf) {
        Write-Build Green "Restored the tables $(@($result.Order) -join ', ') into $place"
    }
}

# Synopsis: Checks the settings of 'restoreDataverseData' before 'connectAzure' signs in, and works out where the export comes from and where the backup goes.
task checkDataverseDataRestore readConfiguration,{

    $config = $script:DeploymentConfig ? $script:DeploymentConfig : @{}
    $schema = _getPowerPlatformConfigSchema
    $errors = [System.Collections.Generic.List[string]]::new()
    # Apply the defaults and normal forms again, because 'validatePowerPlatformConfig' doesn't run when 'SkipValidatePowerPlatformConfig' is true
    $restore = _testConfigValue -Value ($config.dataRestore ? $config.dataRestore : @{}) -Schema $schema.dataRestore -Path 'dataRestore' -Errors $errors
    $errorCount = $errors.Count
    $storage = $config.dataStorage ? (_testConfigValue -Value $config.dataStorage -Schema $schema.dataStorage -Path 'dataStorage' -Errors $errors) : $null
    $storageValid = $errors.Count -eq $errorCount
    # The safeguards need 'isProduction' and 'adoptExisting' as $true or $false
    $environment = $config.ppEnvironment ? (_testConfigValue -Value $config.ppEnvironment -Schema $schema.ppEnvironment -Path 'ppEnvironment' -Errors $errors) : $null
    if (!$config.ppEnvironment) {
        $errors.Add("The restore needs 'ppEnvironment.domain', to find the environment.")
    }

    $path = "$PowerPlatformDataRestorePath".Trim()
    $prefix = "$PowerPlatformDataRestorePrefix".Trim()
    $sourcePath = $null
    $sourceStorage = $null
    if (!$path -and !$prefix) {
        $errors.Add("The restore needs the export to restore: set 'PowerPlatformDataRestorePath' to its folder, or 'PowerPlatformDataRestorePrefix' to its prefix in Azure Blob Storage.")
    }
    elseif ($path -and $prefix) {
        $errors.Add("'PowerPlatformDataRestorePath' and 'PowerPlatformDataRestorePrefix' are both set. Set only one of them, to say which export to restore.")
    }
    elseif ($path) {
        if ("$PowerPlatformDataRestoreContainerUrl".Trim()) {
            $errors.Add("'PowerPlatformDataRestoreContainerUrl' is set, but it applies only to 'PowerPlatformDataRestorePrefix', and the restore uses the folder in 'PowerPlatformDataRestorePath'. Clear one of them.")
        }
        $sourcePath = _resolveDataverseDataPath -Path $path -Property 'PowerPlatformDataRestorePath' -Root $here
        if (!(Test-Path -LiteralPath (Join-Path $sourcePath 'manifest.json') -PathType Leaf)) {
            $errors.Add("'PowerPlatformDataRestorePath' is '$path', but the folder '$sourcePath' has no manifest.json, so it doesn't hold a complete export.")
        }
    }
    else {
        $containerUrl = "$PowerPlatformDataRestoreContainerUrl".Trim()
        if (!$containerUrl -and $storage -and $storageValid) {
            $containerUrl = $storage.containerUrl
        }
        if (!$containerUrl) {
            # When 'dataStorage' isn't valid, its own error says what's wrong
            if ($storageValid) {
                $errors.Add("'PowerPlatformDataRestorePrefix' needs a container: set 'PowerPlatformDataRestoreContainerUrl', or 'dataStorage.containerUrl' in the environment's configuration.")
            }
        }
        else {
            try {
                $location = _resolveAzureBlobLocation -ContainerUrl $containerUrl -Prefix $prefix
                $sourceStorage = @{ ContainerUrl = $location.ContainerUrl; Prefix = $location.Prefix }
            }
            catch {
                $errors.Add($_.Exception.Message)
            }
        }
    }
    if ($errors.Count -gt 0) {
        throw "The settings of the data restore have problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }

    # Stop before the download and the backup, rather than at the restore. In what-if mode, 'Import-DataverseTableData' reports that a real run would stop.
    $domain = $environment.domain
    if ($PowerPlatformWhatIf -ne $true) {
        $null = _resolvePowerPlatformChangeMode -Kind Destructive -Operation "restore table data into the environment '$domain' over the records that have the same IDs" -Environment $environment -AllowDestructive ($PowerPlatformAllowDestructive -eq $true) -WhatIfMode $false
    }

    $time = [datetime]::UtcNow.ToString("yyyyMMdd'T'HHmmss'Z'", [cultureinfo]::InvariantCulture)
    $folder = Join-Path (_resolveDataverseDataPath -Path $PowerPlatformDataPath -Property 'PowerPlatformDataPath' -Root $here) $domain
    $script:DataverseDataRestoreSettings = @{
        Environment = $environment
        Restore = $restore
        SourcePath = $sourcePath
        SourceStorage = $sourceStorage
        DownloadPath = Join-Path $folder "$time-download"
        BackupPath = Join-Path $folder "$time-before-restore"
        BackupStorage = _getDataverseDataStorage -Storage $storage -Domain $domain -Name "$time-before-restore"
    }
}
