# <copyright file="_saveDataverseTableData.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _saveDataverseTableData {
    <#
    .SYNOPSIS
        Exports some Dataverse tables to a folder, and uploads the export to Azure Blob Storage when a location is given.
    .DESCRIPTION
        The 'exportDataverseData' task uses this function for its export, and 'restoreDataverseData' uses it for the backup that it takes before a restore. It runs Export-DataverseTableData, and then Copy-DataverseTableDataToBlob when Storage is given. It keeps the folder after the upload.

        Returns an object with these properties:

        - Path: the folder's full path.
        - Url: the URL of the export's prefix in Blob Storage, or $null when there was no upload.
        - Tables: the number of records of each table, by logical name.
        - ManyToMany: the number of associations of each relationship, by schema name.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER Tables
        The tables to export, as Export-DataverseTableData takes them.
    .PARAMETER Path
        The folder to write the export to. It must be empty or not exist.
    .PARAMETER Storage
        Where to upload the export: a hashtable with ContainerUrl and Prefix. When it's $null, the function doesn't upload the export.
    .EXAMPLE
        _saveDataverseTableData -EnvironmentUrl $url -Tables @('account') -Path ./_data/contoso-test/20261216T120000Z -Storage @{ ContainerUrl = 'https://contosodata.blob.core.windows.net/backups'; Prefix = 'contoso-test/20261216T120000Z' }

        Exports the accounts to the folder, and uploads the folder to the prefix.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [object[]] $Tables,

        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter()]
        [AllowNull()]
        [hashtable] $Storage
    )

    $export = Export-DataverseTableData -EnvironmentUrl $EnvironmentUrl -Tables $Tables -Path $Path
    $url = $null
    if ($Storage) {
        $upload = Copy-DataverseTableDataToBlob -Path $export.Path -ContainerUrl $Storage.ContainerUrl -Prefix $Storage.Prefix
        $url = $upload.Url
    }
    [pscustomobject]@{ Path = $export.Path; Url = $url; Tables = $export.Tables; ManyToMany = $export.ManyToMany }
}
