# <copyright file="_assertEmptyExportFolder.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _assertEmptyExportFolder {
    <#
    .SYNOPSIS
        Throws an error when a folder for a data export already holds files, so that an export never mixes with other files.
    .DESCRIPTION
        A folder that doesn't exist, or is empty, is fine. A file at the path, or a folder with anything in it, throws an error. An error from listing the folder, such as access denied, isn't hidden.
    .PARAMETER Folder
        The folder's full path.
    .PARAMETER Action
        What the caller does, in the message, such as 'Export' or 'Download'.
    .EXAMPLE
        _assertEmptyExportFolder -Folder '/data/backup' -Action Export

        Throws an error if '/data/backup' holds files.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string] $Folder,

        [Parameter(Mandatory)]
        [string] $Action
    )

    $isFile = Test-Path -LiteralPath $Folder -PathType Leaf
    if ($isFile -or ((Test-Path -LiteralPath $Folder -PathType Container) -and @(Get-ChildItem -LiteralPath $Folder -Force -ErrorAction Stop).Count -gt 0)) {
        throw "The folder '$Folder' isn't empty. $Action into a new folder, so that the export doesn't mix with other files."
    }
}
