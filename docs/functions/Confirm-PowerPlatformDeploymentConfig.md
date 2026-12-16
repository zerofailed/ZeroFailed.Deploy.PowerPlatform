---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/16/2026
PlatyPS schema version: 2024-05-01
title: Confirm-PowerPlatformDeploymentConfig
---

# Confirm-PowerPlatformDeploymentConfig

## SYNOPSIS

Checks the Power Platform settings in an environment's deployment configuration, and returns the configuration with those settings in their normal form.

## SYNTAX

### __AllParameterSets

```
Confirm-PowerPlatformDeploymentConfig [-DeploymentConfig] <hashtable> [[-EnvironmentName] <string>]
 [[-Schema] <hashtable>] [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

Checks each top-level setting that the schema covers, such as 'ppEnvironment', and reports the problems in one error.
Checks that compare settings run once each setting has a valid value, so fixing one value can reveal another problem.
The function doesn't check the other top-level settings, such as 'azureTenantId', because other extensions own them.

A setting that the schema doesn't know inside a Power Platform setting is an error, because it's probably a typing mistake.
For example, 'ppEnvironment.isProdution' would otherwise leave 'isProduction' false without notice.
For the same reason, a top-level name that isn't in the schema is an error when it starts with 'pp', 'entraGroup', 'dataverseTeam', 'applicationUser' or 'rolePrivilege', such as 'ppEnviroment', or when it differs from a setting's name only by an 's' at the end, such as 'dataTable'.

The function returns a copy of the configuration.
In the copy, each Power Platform setting is in its normal form:

- Spaces and line breaks at either end of text are removed.
- Text such as 'true' or '0' from an environment variable becomes $true or $false.
- Digits as text become a whole number.
- Settings that the configuration leaves out have their default value, or $null.
- Names have the spelling from the schema, whatever their case in the configuration.

Later tasks can then rely on the types of the settings.

## EXAMPLES

### Example 1 - Convert text from an environment variable to a Boolean

```powershell
$config = @{
    ppEnvironment = @{
        domain = 'contoso-test'
        type = 'Sandbox'
        adoptExisting = 'true'
    }
}
$result = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -EnvironmentName test
$result.ppEnvironment.adoptExisting
```

Returns $true, because the function converts the text 'true' to a Boolean.

### Example 2 - Report the problems in one error

```powershell
$config = @{ ppEnvironment = @{ domain = 'contoso'; type = 'Production' } }
Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -EnvironmentName prod
```

Throws one error that lists five problems: 'isProduction' isn't true for a production environment, and the four settings that the deployment needs to create the environment are missing.

## PARAMETERS

### -DeploymentConfig

The environment's deployment configuration, as the 'readConfiguration' task returns it in $DeploymentConfig.

```yaml
Type: System.Collections.Hashtable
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

### -EnvironmentName

The name of the environment, for the error message.

```yaml
Type: System.String
DefaultValue: ''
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

### -Schema

The schema to check against.
The default is the schema of this extension's settings, which is the right one outside tests.

```yaml
Type: System.Collections.Hashtable
DefaultValue: (_getPowerPlatformConfigSchema)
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

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

### System.Collections.Hashtable

A copy of the deployment configuration, with each Power Platform setting in its normal form.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
