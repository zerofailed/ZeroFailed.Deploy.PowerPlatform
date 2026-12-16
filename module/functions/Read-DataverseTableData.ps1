# <copyright file="Read-DataverseTableData.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Read-DataverseTableData {
    <#
    .SYNOPSIS
        Reads the files of a data export from a folder, ready for Import-DataverseTableData.
    .DESCRIPTION
        The folder holds the files that Export-DataverseTableData writes: manifest.json, tables/<table>.json for each table, and manyToMany/<relationship>.json for each many-to-many relationship. The function reads the tables and relationships that the manifest lists.

        It reads the JSON without changing any value, so dates stay as text, and each record is a dictionary whose column names are case-sensitive.

        The function checks the files before the restore uses them. It throws an error when the manifest is missing, because the export didn't finish, or has a format version that the function doesn't know. It also throws when a file is missing, or has a different number of records or associations from the manifest.

        Returns a hashtable with these keys, which is the -Data of Import-DataverseTableData:

        - Tables: the records of each table, by logical name, in the order of the manifest.
        - ManyToMany: the associations of each many-to-many relationship, by schema name.
    .PARAMETER Path
        The folder of the export.
    .EXAMPLE
        ```powershell
        $data = Read-DataverseTableData -Path ./data/backup
        Import-DataverseTableData -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Data $data -Environment $DeploymentConfig.ppEnvironment -AllowDestructive
        ```

        Restores the export into the environment.
    .OUTPUTS
        System.Collections.Hashtable
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $Path
    )

    # Resolve the path as PowerShell does, so that '~' and drives such as 'TestDrive:' work
    $folder = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $manifestPath = Join-Path $folder 'manifest.json'
    if (!(Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        throw "The folder '$folder' has no manifest.json, so it doesn't hold a complete export."
    }
    $readJson = {
        param ($File)
        try {
            _convertFromDataverseJson ([System.IO.File]::ReadAllText($File))
        }
        catch {
            throw "The file '$File' isn't valid JSON. $($_.Exception.Message)"
        }
    }
    $manifest = & $readJson $manifestPath
    if ($manifest -isnot [System.Collections.IDictionary]) {
        throw "The manifest '$manifestPath' must hold a JSON object."
    }
    if ("$($manifest['formatVersion'])" -ne '1') {
        throw "The manifest '$manifestPath' has the format version '$($manifest['formatVersion'])'. This version of the extension reads format version 1."
    }

    # Each part names a file, so it must be a plain name, which can't lead outside the folder
    $readPart = {
        param ($Kind, $Entry, $CountName, $Pattern)
        $name = $Entry -is [System.Collections.IDictionary] ? "$($Entry['name'])" : ''
        if ($name -cnotmatch $Pattern) {
            throw "The manifest '$manifestPath' lists $Kind '$name', which isn't a valid name."
        }
        $file = Join-Path $folder ($Kind -eq 'the table' ? 'tables' : 'manyToMany') "$name.json"
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "The export in '$folder' has no file for $Kind '$name'. It should be '$file'."
        }
        $items = & $readJson $file
        if ($items -isnot [array]) {
            throw "The file '$file' must hold a JSON array."
        }
        if ("$($items.Count)" -ne "$($Entry[$CountName])") {
            throw "The file '$file' has $($items.Count) $CountName, but the manifest says $($Entry[$CountName]). The export may be incomplete."
        }
        @{ Name = $name; Items = $items }
    }

    $tables = [ordered]@{}
    foreach ($entry in @($manifest['tables'] | Where-Object { $null -ne $_ })) {
        $part = & $readPart 'the table' $entry 'records' '^[a-z0-9_]+\z'
        if ($tables.Contains($part.Name)) {
            throw "The manifest '$manifestPath' lists the table '$($part.Name)' more than once."
        }
        $tables[$part.Name] = $part.Items
    }
    if ($tables.Count -eq 0) {
        throw "The manifest '$manifestPath' lists no tables."
    }
    $manyToMany = @{}
    foreach ($entry in @($manifest['manyToMany'] | Where-Object { $null -ne $_ })) {
        $part = & $readPart 'the relationship' $entry 'associations' '^[A-Za-z0-9_]+\z'
        if ($manyToMany.ContainsKey($part.Name)) {
            throw "The manifest '$manifestPath' lists the relationship '$($part.Name)' more than once."
        }
        $manyToMany[$part.Name] = $part.Items
    }

    @{ Tables = $tables; ManyToMany = $manyToMany }
}
