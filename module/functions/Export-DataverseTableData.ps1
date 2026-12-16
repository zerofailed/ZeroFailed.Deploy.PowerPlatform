# <copyright file="Export-DataverseTableData.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Export-DataverseTableData {
    <#
    .SYNOPSIS
        Exports the records of some Dataverse tables, and the many-to-many relationships between them, to JSON files in a folder.
    .DESCRIPTION
        The export keeps each record's ID, and the ID and table of each lookup, so that Import-DataverseTableData can restore the records as they were. Read the files back with Read-DataverseTableData.

        For each table, the function reads every column of every record, or of the records that the table's filter selects, through the Dataverse Web API. It sorts the records by ID, so that two exports of the same data give the same files. Each record is as the Web API returns it. Each lookup has the annotation 'Microsoft.Dynamics.CRM.lookuplogicalname', which names the table that the lookup refers to.

        The function also exports each many-to-many relationship between two of the tables, from the relationship's intersect table. It keeps only the associations between records that it exported.

        The function writes these files:

        - tables/<table>.json: the records of each table, as a JSON array.
        - manyToMany/<relationship>.json: the associations of each many-to-many relationship, each with the IDs of its two records.
        - manifest.json: the format version, the time of the export, and the tables and relationships with their filters and counts.

        The manifest doesn't record the environment, because an export can end up in source control, such as seed data. The function writes the manifest last, so a folder without one holds an export that didn't finish. The folder must be empty or not exist, so that an export never mixes with other files.

        The function doesn't copy file and image columns, as the restore doesn't. Their values aren't in the records that the Web API returns.

        Returns an object with these properties:

        - Path: the folder's full path.
        - Tables: the number of records of each table, by logical name.
        - ManyToMany: the number of associations of each relationship, by schema name.

        The function needs the Azure sign-in from 'connectAzure', for the Web API.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-dev.crm11.dynamics.com'.
    .PARAMETER Tables
        The tables to export. Each item is a table's logical name, or a hashtable with 'name' and an optional 'filter', an OData filter that selects the records to export, such as "statecode eq 0".
    .PARAMETER Path
        The folder to write the files to. It must be empty or not exist.
    .EXAMPLE
        ```powershell
        $tables = @(
            'zfs_product'
            @{ name = 'zfs_category'; filter = 'statecode eq 0' }
        )
        Export-DataverseTableData -EnvironmentUrl 'https://contoso-dev.crm11.dynamics.com' -Tables $tables -Path ./data/backup
        ```

        Exports every product, the active categories, and the associations between them.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Tables,

        [Parameter(Mandatory)]
        [string] $Path
    )

    # Check the tables before reading anything
    $filters = [ordered]@{}
    foreach ($item in $Tables) {
        if ($item -is [System.Collections.IDictionary]) {
            $unknown = @($item.Keys | Where-Object { $_ -notin 'name', 'filter' })
            if ($unknown.Count -gt 0) {
                throw "A table to export has the setting '$($unknown[0])'. Each table can only have 'name' and 'filter'."
            }
            $name = "$($item['name'])".Trim().ToLowerInvariant()
            $filter = "$($item['filter'])".Trim()
        }
        else {
            $name = "$item".Trim().ToLowerInvariant()
            $filter = ''
        }
        if ($name -cnotmatch '^[a-z0-9_]+\z') {
            throw "'$name' isn't the logical name of a table. A logical name has only lowercase letters, digits and underscores."
        }
        if ($filters.Contains($name)) {
            throw "The table '$name' is in the list to export more than once."
        }
        $filters[$name] = $filter
    }
    if ($filters.Count -eq 0) {
        throw 'There are no tables to export.'
    }

    # Resolve the path as PowerShell does, so that '~' and drives such as 'TestDrive:' work
    $folder = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $isFile = Test-Path -LiteralPath $folder -PathType Leaf
    if ($isFile -or ((Test-Path -LiteralPath $folder -PathType Container) -and @(Get-ChildItem -LiteralPath $folder -Force -ErrorAction Stop).Count -gt 0)) {
        throw "The folder '$folder' isn't empty. Export into a new folder, so that the export doesn't mix with other files."
    }

    $plan = Get-DataverseTableLoadOrder -EnvironmentUrl $EnvironmentUrl -Tables @($filters.Keys)
    $headers = @{ Prefer = 'odata.include-annotations="Microsoft.Dynamics.CRM.lookuplogicalname",odata.maxpagesize=5000' }

    # Read everything before writing, so that a failure leaves no files
    $records = [ordered]@{}
    $ids = @{}
    foreach ($tableName in $filters.Keys) {
        $table = $plan.Tables[$tableName]
        $query = "$($table.EntitySetName)?`$orderby=$($table.PrimaryIdAttribute)"
        if ($filters[$tableName]) {
            $query = "$query&`$filter=$([uri]::EscapeDataString($filters[$tableName]))"
        }
        $ids[$tableName] = [System.Collections.Generic.HashSet[string]]::new()
        # The function returns its list as one object, so assign it before going through it
        $found = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path $query -Headers $headers -All
        $records[$tableName] = @(
            foreach ($record in $found) {
                if ($record -isnot [System.Collections.IDictionary]) {
                    continue
                }
                # The ETag changes with every update, so it would make each export differ
                $null = $record.Remove('@odata.etag')
                $null = $ids[$tableName].Add("$($record[$table.PrimaryIdAttribute])".ToLowerInvariant())
                $record
            }
        )
    }

    $associations = [ordered]@{}
    if (@($plan.ManyToMany).Count -gt 0) {
        $entitySets = _getDataverseEntitySets -EnvironmentUrl $EnvironmentUrl
        foreach ($relationship in @($plan.ManyToMany | Sort-Object { $_.SchemaName })) {
            $set = $entitySets[$relationship.IntersectEntity]
            if (!$set) {
                throw "The environment has no entity set for the intersect table '$($relationship.IntersectEntity)' of the relationship '$($relationship.SchemaName)', so the function can't read its associations."
            }
            $attribute1 = $relationship.Entity1Attribute
            $attribute2 = $relationship.Entity2Attribute
            $query = "$($set.EntitySetName)?`$select=$attribute1,$attribute2&`$orderby=$attribute1,$attribute2"
            $rows = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path $query -Headers @{ Prefer = 'odata.maxpagesize=5000' } -All
            $associations[$relationship.SchemaName] = @(
                foreach ($row in $rows) {
                    if ($row -isnot [System.Collections.IDictionary]) {
                        continue
                    }
                    $id1 = "$($row[$attribute1])".ToLowerInvariant()
                    $id2 = "$($row[$attribute2])".ToLowerInvariant()
                    # Keep only the associations between exported records, which the restore can rebuild
                    if ($ids[$relationship.Entity1].Contains($id1) -and $ids[$relationship.Entity2].Contains($id2)) {
                        [ordered]@{ $attribute1 = $id1; $attribute2 = $id2 }
                    }
                }
            )
        }
    }

    $manifest = [ordered]@{
        formatVersion = 1
        exportedOn = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [cultureinfo]::InvariantCulture)
        tables = @($filters.Keys | ForEach-Object { [ordered]@{ name = $_; filter = $filters[$_] ? $filters[$_] : $null; records = $records[$_].Count } })
        manyToMany = @($associations.Keys | ForEach-Object { [ordered]@{ name = $_; associations = $associations[$_].Count } })
    }

    foreach ($tableName in $records.Keys) {
        _writeDataverseJsonFile -Path (Join-Path $folder 'tables' "$tableName.json") -Value $records[$tableName]
    }
    foreach ($schemaName in $associations.Keys) {
        _writeDataverseJsonFile -Path (Join-Path $folder 'manyToMany' "$schemaName.json") -Value $associations[$schemaName]
    }
    _writeDataverseJsonFile -Path (Join-Path $folder 'manifest.json') -Value $manifest

    $tableCounts = [ordered]@{}
    foreach ($tableName in $records.Keys) {
        $tableCounts[$tableName] = $records[$tableName].Count
    }
    $associationCounts = [ordered]@{}
    foreach ($schemaName in $associations.Keys) {
        $associationCounts[$schemaName] = $associations[$schemaName].Count
    }
    [pscustomobject]@{ Path = $folder; Tables = $tableCounts; ManyToMany = $associationCounts }
}
