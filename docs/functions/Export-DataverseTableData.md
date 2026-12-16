---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/16/2026
PlatyPS schema version: 2024-05-01
title: Export-DataverseTableData
---

# Export-DataverseTableData

## SYNOPSIS

Exports the records of some Dataverse tables, and the many-to-many relationships between them, to JSON files in a folder.

## SYNTAX

### __AllParameterSets

```
Export-DataverseTableData [-EnvironmentUrl] <string> [-Tables] <Object[]> [-Path] <string>
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The export keeps each record's ID, and the ID and table of each lookup, so that Import-DataverseTableData can restore the records as they were.
Read the files back with Read-DataverseTableData.

For each table, the function reads every column of every record, or of the records that the table's filter selects, through the Dataverse Web API.
It sorts the records by ID, so that two exports of the same data give the same files.
Each record is as the Web API returns it.
Each lookup has the annotation 'Microsoft.Dynamics.CRM.lookuplogicalname', which names the table that the lookup refers to.

The function also exports each many-to-many relationship between two of the tables, from the relationship's intersect table.
It keeps only the associations between records that it exported.

The function writes these files:

- tables/<table>.json: the records of each table, as a JSON array.
- manyToMany/<relationship>.json: the associations of each many-to-many relationship, each with the IDs of its two records.
- manifest.json: the format version, the time of the export, and the tables and relationships with their filters and counts.

The manifest doesn't record the environment, because an export can end up in source control, such as seed data.
The function writes the manifest last, so a folder without one holds an export that didn't finish.
The folder must be empty or not exist, so that an export never mixes with other files.

The function doesn't copy file and image columns, as the restore doesn't.
Their values aren't in the records that the Web API returns.

Returns an object with these properties:

- Path: the folder's full path.
- Tables: the number of records of each table, by logical name.
- ManyToMany: the number of associations of each relationship, by schema name.

The function needs the Azure sign-in from 'connectAzure', for the Web API.

## EXAMPLES

### EXAMPLE 1

```powershell
$tables = @(
    'zfs_product'
    @{ name = 'zfs_category'; filter = 'statecode eq 0' }
)
Export-DataverseTableData -EnvironmentUrl 'https://contoso-dev.crm11.dynamics.com' -Tables $tables -Path ./data/backup
```

Exports every product, the active categories, and the associations between them.

## PARAMETERS

### -EnvironmentUrl

The environment's Dataverse URL, such as 'https://contoso-dev.crm11.dynamics.com'.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 0
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Path

The folder to write the files to.
It must be empty or not exist.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 2
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Tables

The tables to export.
Each item is a table's logical name, or a hashtable with 'name' and an optional 'filter', an OData filter that selects the records to export, such as "statecode eq 0".

```yaml
Type: System.Object[]
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 1
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

### System.Management.Automation.PSObject

An object with the folder, and the number of records of each table and associations of each relationship.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
