---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/11/2026
PlatyPS schema version: 2024-05-01
title: Merge-DeploymentSettings
---

# Merge-DeploymentSettings

## SYNOPSIS

Fills in a solution's deployment settings template with the values for one environment.

## SYNTAX

### __AllParameterSets

```
Merge-DeploymentSettings [-TemplatePath] <string> [[-EnvironmentVariables] <IDictionary>]
 [[-ConnectionReferences] <IDictionary>] [-OutputPath] <string> [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

A deployment settings file gives the values of a solution's environment variables and connection references, for the solution import.
ZeroFailed.Build.PowerPlatform creates a template for each solution, with 'pac solution create-settings'.
The template lists every environment variable and connection reference in the solution, usually with empty values.

The function writes a copy of the template to -OutputPath, with the values from -EnvironmentVariables and -ConnectionReferences.
It matches names without regard to case, and writes them as the template has them.
A connection reference keeps the connector ID from the template.

The copy lists only the items that have a value, from the parameters or from the template.
The import leaves the other items as they are in the environment.
The function throws when a parameter names an item that isn't in the template, so that a mistyped name doesn't go unnoticed.

Returns an object with these properties:

- Path: the full path of the file it wrote.
- EnvironmentVariables and ConnectionReferences: the names of the items with a value.
- MissingEnvironmentVariables and MissingConnectionReferences: the names of the items without a value.

## EXAMPLES

### EXAMPLE 1

```powershell
$values = @{
    TemplatePath = './_packages/powerplatform/Contoso/deploymentSettings.template.json'
    EnvironmentVariables = @{ contoso_ApiUrl = 'https://api.example.com' }
    ConnectionReferences = @{ contoso_dataverse = '00000000000000000000000000000000' }
    OutputPath = './contoso.test.json'
}
Merge-DeploymentSettings @values
```

Writes the deployment settings for the solution 'Contoso' in one environment, with a value for one environment variable and one connection reference.

## PARAMETERS

### -ConnectionReferences

The connection IDs for connection references, keyed by logical name.
Each value must be text, and not blank.

```yaml
Type: System.Collections.IDictionary
DefaultValue: '@{}'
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

### -EnvironmentVariables

The values of environment variables, keyed by schema name.
Each value must be text, and not blank.

```yaml
Type: System.Collections.IDictionary
DefaultValue: '@{}'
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

### -OutputPath

The path of the deployment settings file to write.
The function creates its folder if it doesn't exist, and replaces an existing file.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 3
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -TemplatePath

The path of the deployment settings template.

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

### System.Management.Automation.PSObject

An object with the path of the file that the function wrote, and the names of the items with and without a value.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
