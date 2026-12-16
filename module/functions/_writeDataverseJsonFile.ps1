# <copyright file="_writeDataverseJsonFile.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _writeDataverseJsonFile {
    <#
    .SYNOPSIS
        Writes a value to a JSON file of a data export, creating the file's folder.
    .DESCRIPTION
        The file is indented UTF-8 without a byte order mark, with LF line endings on every platform, so that exports kept in source control compare cleanly. An array stays an array, even with one item or none.
    .PARAMETER Path
        The file's path.
    .PARAMETER Value
        The value to write.
    .EXAMPLE
        _writeDataverseJsonFile -Path ./export/tables/zfs_product.json -Value $records

        Writes the records as a JSON array.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object] $Value
    )

    $folder = Split-Path -Parent $Path
    if ($folder -and !(Test-Path -LiteralPath $folder)) {
        $null = New-Item -ItemType Directory -Path $folder -Force
    }
    $json = ConvertTo-Json -InputObject $Value -Depth 10
    $json = $json.Replace("`r`n", "`n") + "`n"
    [System.IO.File]::WriteAllText($Path, $json, [System.Text.UTF8Encoding]::new($false))
}
