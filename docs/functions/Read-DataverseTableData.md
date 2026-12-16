---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/16/2026
PlatyPS schema version: 2024-05-01
title: Read-DataverseTableData
---

# Read-DataverseTableData

## SYNOPSIS

Reads the files of a data export from a folder, ready for Import-DataverseTableData.

## SYNTAX

### __AllParameterSets

```
Read-DataverseTableData [-Path] <string> [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The folder holds the files that Export-DataverseTableData writes: manifest.json, tables/<table>.json for each table, and manyToMany/<relationship>.json for each many-to-many relationship.
The function reads the tables and relationships that the manifest lists.

It reads the JSON without changing any value, so dates stay as text, and each record is a dictionary whose column names are case-sensitive.

The function checks the files before the restore uses them.
It throws an error when the manifest is missing, because the export didn't finish, or has a format version that the function doesn't know.
It also throws when a file is missing, or has a different number of records or associations from the manifest.

Returns a hashtable with these keys, which is the -Data of Import-DataverseTableData:

- Tables: the records of each table, by logical name, in the order of the manifest.
- ManyToMany: the associations of each many-to-many relationship, by schema name.

## EXAMPLES

### EXAMPLE 1

```powershell
$data = Read-DataverseTableData -Path ./data/backup
Import-DataverseTableData -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Data $data -Environment $DeploymentConfig.ppEnvironment -AllowDestructive
```

Restores the export into the environment.

## PARAMETERS

### -Path

The folder of the export.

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

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

### System.Collections.Hashtable

A hashtable with the records of each table and the associations of each many-to-many relationship.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
