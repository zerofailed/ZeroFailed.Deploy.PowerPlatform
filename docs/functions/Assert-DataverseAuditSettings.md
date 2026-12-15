---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-DataverseAuditSettings
---

# Assert-DataverseAuditSettings

## SYNOPSIS

Makes sure that a Dataverse environment's audit settings match the configuration.

## SYNTAX

### __AllParameterSets

```
Assert-DataverseAuditSettings [[-EnvironmentUrl] <string>] [-Environment] <IDictionary>
 [-NewEnvironment] [-AllowDestructive] [-WhatIfMode] [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The function compares these settings in 'ppEnvironment' with the environment's 'organization' record, through the Dataverse Web API:

| Setting | Organization column |
| ------- | ------------------- |
| auditEnabled | isauditenabled |
| auditRetentionDays | auditretentionperiodv2 (-1 keeps the logs forever) |
| auditUserAccess | isuseraccessauditenabled |

It compares only the settings that the configuration gives, and updates every one that differs in one request.
A new retention period applies only to new audit logs.
When the configuration turns user access logging on but doesn't set 'auditEnabled', auditing must already be on in the environment.
Otherwise the function stops, because Dataverse logs user access only when auditing is on.

In a production environment, a change that reduces auditing needs -AllowDestructive, because the environment then keeps less of its audit trail.
These changes reduce auditing: turning auditing off, turning user access logging off, and a shorter retention period.
In other environments, every change is an ordinary change.
In what-if mode, the function doesn't change anything, and returns the changes that it would make.

The function applies the settings even when 'adoptExisting' is true, because the configuration sets them on purpose.

With -NewEnvironment, the deployment would create the environment in what-if mode.
The function then reports each setting in the configuration as a change, without reading anything.

Returns an object with one property, Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Web API.
The identity needs the System Administrator or System Customizer role in the environment.

## EXAMPLES

### EXAMPLE 1

```powershell
$result = Assert-DataverseAuditSettings -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Environment $DeploymentConfig.ppEnvironment
$result.Changes
```

Turns auditing on or off, and sets the retention period and user access logging, as the configuration says.

## PARAMETERS

### -AllowDestructive

Allow a change that reduces auditing in a production environment.
Pass the value of 'PowerPlatformAllowDestructive'.

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Environment

The 'ppEnvironment' section of the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it.

```yaml
Type: System.Collections.IDictionary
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

### -EnvironmentUrl

The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'.
It can be empty with -NewEnvironment.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 0
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -NewEnvironment

The deployment would create the environment, in what-if mode.

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -WhatIfMode

Don't change the settings.
Return the changes that the function would make.
Pass the value of 'PowerPlatformWhatIf'.

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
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

An object with the change records.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
