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
    # The function assigns the list before going through it, because it returns the list as one object
    $files = _getDataverseExportFiles -Manifest $manifest -Source $manifestPath

    $tables = [ordered]@{}
    $manyToMany = @{}
    foreach ($entry in $files) {
        $file = Join-Path $folder $entry.RelativePath
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "The export in '$folder' has no file for the $($entry.Kind) '$($entry.Name)'. It should be '$file'."
        }
        $items = & $readJson $file
        if ($items -isnot [array]) {
            throw "The file '$file' must hold a JSON array."
        }
        if ("$($items.Count)" -ne "$($entry.Count)") {
            throw "The file '$file' has $($items.Count) $($entry.CountName), but the manifest says $($entry.Count). The export may be incomplete."
        }
        if ($entry.Kind -eq 'table') {
            $tables[$entry.Name] = $items
        }
        else {
            $manyToMany[$entry.Name] = $items
        }
    }

    @{ Tables = $tables; ManyToMany = $manyToMany }
}
