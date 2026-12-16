# <copyright file="_getDataverseExportFiles.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseExportFiles {
    <#
    .SYNOPSIS
        Checks the manifest of a data export, and returns the files that it lists.
    .DESCRIPTION
        Read-DataverseTableData, Copy-DataverseTableDataToBlob and Copy-DataverseTableDataFromBlob use this function, so that they agree on the format.

        The function checks that the manifest is a JSON object with format version 1, that it lists at least one table, and that it lists no table or relationship twice. Each name becomes part of a file's path, so it must be a plain name, which can't lead outside the export: a table's logical name, or a relationship's schema name.

        Returns a list of hashtables, the tables first, each with these keys:

        - Kind: 'table' or 'relationship'.
        - Name: the logical name or the schema name.
        - RelativePath: the file's path in the export, with '/', such as 'tables/zfs_product.json'.
        - CountName: 'records' or 'associations'.
        - Count: the count in the manifest.
    .PARAMETER Manifest
        The manifest, as _convertFromDataverseJson reads it.
    .PARAMETER Source
        The manifest's file or URL, as messages name it.
    .EXAMPLE
        _getDataverseExportFiles -Manifest $manifest -Source './backup/manifest.json'

        Returns the table and relationship files of the export.
    #>
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param (
        [Parameter()]
        [AllowNull()]
        [object] $Manifest,

        [Parameter(Mandatory)]
        [string] $Source
    )

    if ($Manifest -isnot [System.Collections.IDictionary]) {
        throw "The manifest '$Source' must hold a JSON object."
    }
    if ("$($Manifest['formatVersion'])" -ne '1') {
        throw "The manifest '$Source' has the format version '$($Manifest['formatVersion'])'. This version of the extension reads format version 1."
    }

    $parts = @(
        @{ Kind = 'table'; List = 'tables'; Folder = 'tables'; CountName = 'records'; Pattern = '^[a-z0-9_]+\z' }
        @{ Kind = 'relationship'; List = 'manyToMany'; Folder = 'manyToMany'; CountName = 'associations'; Pattern = '^[A-Za-z0-9_]+\z' }
    )
    $files = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($part in $parts) {
        # Names that differ only in case would name the same file on some file systems
        $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($entry in @($Manifest[$part.List] | Where-Object { $null -ne $_ })) {
            $name = $entry -is [System.Collections.IDictionary] ? "$($entry['name'])" : ''
            if ($name -cnotmatch $part.Pattern) {
                throw "The manifest '$Source' lists the $($part.Kind) '$name', which isn't a valid name."
            }
            if (!$seen.Add($name)) {
                throw "The manifest '$Source' lists the $($part.Kind) '$name' more than once."
            }
            $files.Add(@{ Kind = $part.Kind; Name = $name; RelativePath = "$($part.Folder)/$name.json"; CountName = $part.CountName; Count = $entry[$part.CountName] })
        }
        if ($part.Kind -eq 'table' -and $files.Count -eq 0) {
            throw "The manifest '$Source' lists no tables."
        }
    }
    , $files.ToArray()
}
