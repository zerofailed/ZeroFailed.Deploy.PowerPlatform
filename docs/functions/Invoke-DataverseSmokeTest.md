---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/17/2026
PlatyPS schema version: 2024-05-01
title: Invoke-DataverseSmokeTest
---

# Invoke-DataverseSmokeTest

## SYNOPSIS

Checks that the tables and apps of a deployment exist in a Dataverse environment, and that each table's records can be read.

## SYNTAX

### __AllParameterSets

```
Invoke-DataverseSmokeTest [-EnvironmentUrl] <string> [[-Tables] <Object[]>] [[-Apps] <string[]>]
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

A smoke test is a quick check, after a deployment, that the environment works at all.
The function makes these checks through the Dataverse Web API, and only reads:

- Each table exists, and the function can read up to 5 of its records.
A table can set a minimum number of records, and then the function reads up to that many, and fails the check when there are fewer.
A table with no records passes when it has no minimum.
- Each app exists: a model-driven app, or else a canvas app, with that unique name or display name.

The function runs every check, even after one fails, and doesn't throw an error for a check that fails.
An error from Dataverse, such as a missing privilege, fails the check, and its message is in the check's result.

Returns a list of results, one for each check, each an object with these properties:

- Kind: 'Table' or 'App'.
- Name: the table's logical name, or the app's name as the caller gave it.
- Passed: $true or $false.
- Message: what the check found.

The function needs the Azure sign-in from 'connectAzure', for the Web API.

## EXAMPLES

### EXAMPLE 1

```powershell
$results = Invoke-DataverseSmokeTest -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Tables 'contoso_product', @{ name = 'contoso_category'; minimumRecords = 1 } -Apps 'contoso_Products'
$results | Where-Object { !$_.Passed }
```

Checks two tables and an app, and lists the checks that failed.

## PARAMETERS

### -Apps

The apps to check.
Each item is an app's unique name, such as 'contoso_Products' for a model-driven app or 'contoso_products_1a2b3' for a canvas app, or the app's display name, such as 'Contoso Products'.

```yaml
Type: System.String[]
DefaultValue: '@()'
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 2
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -EnvironmentUrl

The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'.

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

### -Tables

The tables to check.
Each item is a table's logical name, or a hashtable with 'name' and an optional 'minimumRecords', the fewest records that the table must have.

```yaml
Type: System.Object[]
DefaultValue: '@()'
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 1
  IsRequired: false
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

A list of results, one for each check, each with the kind of check, the name of the table or app, whether it passed, and a message.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
