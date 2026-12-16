# <copyright file="_getDataverseDataStorage.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseDataStorage {
    <#
    .SYNOPSIS
        Works out where in Azure Blob Storage a data task uploads an export, from the 'dataStorage' setting.
    .DESCRIPTION
        Each export goes to its own prefix: the setting's prefix, or the environment's domain when the setting has none, followed by the export's name, such as the time of the export.

        Returns a hashtable with ContainerUrl and Prefix, or $null when there's no 'dataStorage' setting. The function throws an error when the URL or the prefix isn't valid.
    .PARAMETER Storage
        The 'dataStorage' setting, in its normal form, or $null.
    .PARAMETER Domain
        The environment's domain, such as 'contoso-test'.
    .PARAMETER Name
        The export's name, such as '20261216T120000Z'.
    .EXAMPLE
        _getDataverseDataStorage -Storage @{ containerUrl = 'https://contosodata.blob.core.windows.net/backups'; prefix = $null } -Domain 'contoso-test' -Name '20261216T120000Z'

        Returns @{ ContainerUrl = 'https://contosodata.blob.core.windows.net/backups'; Prefix = 'contoso-test/20261216T120000Z' }.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Storage,

        [Parameter(Mandatory)]
        [string] $Domain,

        [Parameter(Mandatory)]
        [string] $Name
    )

    if (!$Storage) {
        return $null
    }
    $start = "$($Storage.prefix)".Trim().Trim('/')
    $location = _resolveAzureBlobLocation -ContainerUrl "$($Storage.containerUrl)" -Prefix "$($start ? $start : $Domain)/$Name"
    @{ ContainerUrl = $location.ContainerUrl; Prefix = $location.Prefix }
}
