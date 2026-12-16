# <copyright file="data.properties.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

# Synopsis: The folder that 'exportDataverseData' writes each export to, in a subfolder '<domain>/<time>'. 'restoreDataverseData' writes its backup, and the export that it downloads, there too. A relative path is relative to the deployment script's folder. The exports hold the environment's data, so keep the folder out of source control. The default is '_data'.
$PowerPlatformDataPath = property ZF_DEPLOY_PP_DATA_PATH "_data"

# Synopsis: The folder of the export that 'restoreDataverseData' restores, such as one that 'exportDataverseData' wrote. Set this or 'PowerPlatformDataRestorePrefix'. A relative path is relative to the deployment script's folder. The default is empty.
$PowerPlatformDataRestorePath = property ZF_DEPLOY_PP_DATA_RESTORE_PATH ""

# Synopsis: The prefix in Azure Blob Storage of the export that 'restoreDataverseData' restores, such as 'contoso-prod/20261216T120000Z'. Set this or 'PowerPlatformDataRestorePath'. The default is empty.
$PowerPlatformDataRestorePrefix = property ZF_DEPLOY_PP_DATA_RESTORE_PREFIX ""

# Synopsis: The URL of the container that holds the export in 'PowerPlatformDataRestorePrefix', such as the container of another environment's exports. It applies only with 'PowerPlatformDataRestorePrefix'. The default is 'dataStorage.containerUrl' in the environment's configuration.
$PowerPlatformDataRestoreContainerUrl = property ZF_DEPLOY_PP_DATA_RESTORE_CONTAINER_URL ""
