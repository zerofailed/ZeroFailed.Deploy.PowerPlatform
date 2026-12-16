---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/16/2026
PlatyPS schema version: 2024-05-01
title: Copy-DataverseTableDataToBlob
---

# Copy-DataverseTableDataToBlob

## SYNOPSIS

Uploads a data export from a folder to Azure Blob Storage.

## SYNTAX

### __AllParameterSets

```
Copy-DataverseTableDataToBlob [-Path] <string> [-ContainerUrl] <string> [-Prefix] <string>
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The folder holds an export from Export-DataverseTableData.
The function uploads its files to blobs under a prefix in a container, with the same paths as in the folder, such as '<prefix>/tables/zfs_product.json'.
Copy-DataverseTableDataFromBlob downloads them again.

The function signs in to Blob Storage with the Azure sign-in from 'connectAzure', and doesn't use account keys or SAS tokens.
The deployment's identity needs the role 'Storage Blob Data Contributor' on the storage account or the container.
The function uses the Blob Storage REST API, which also works on accounts with a hierarchical namespace (ADLS Gen2).

The function checks the folder's manifest and files before it uploads anything.
It also checks that the prefix has no blobs, and that no parent of the prefix has a manifest, so that an export never mixes with other blobs.
It uploads the manifest last, so a prefix without a manifest holds an upload that didn't finish.

Returns an object with these properties:

- Url: the URL of the export, the container's URL and the prefix.
- Files: the number of files that the function uploaded.

## EXAMPLES

### EXAMPLE 1

```powershell
Export-DataverseTableData -EnvironmentUrl 'https://contoso-prod.crm11.dynamics.com' -Tables 'zfs_product' -Path ./backup
Copy-DataverseTableDataToBlob -Path ./backup -ContainerUrl 'https://contosodata.blob.core.windows.net/backups' -Prefix 'contoso-prod/2026-12-16T120000Z'
```

Exports the products, and uploads the export to the container.

## PARAMETERS

### -ContainerUrl

The container's URL, such as 'https://contosodata.blob.core.windows.net/backups'.

```yaml
Type: System.String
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

### -Prefix

The prefix of the export's blobs, such as 'contoso-prod/2026-12-16T120000Z'.
It must have no blobs.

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

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

### System.Management.Automation.PSObject

An object with the URL of the export and the number of files that the function uploaded.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
