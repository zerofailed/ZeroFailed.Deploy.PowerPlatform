---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-PowerPlatformManagedEnvironment
---

# Assert-PowerPlatformManagedEnvironment

## SYNOPSIS

Makes sure that an environment is, or isn't, a Managed Environment, as 'ppEnvironment.managed' says.

## SYNTAX

### __AllParameterSets

```
Assert-PowerPlatformManagedEnvironment [-Environment] <IDictionary> [-NewEnvironment]
 [-AllowDestructive] [-WhatIfMode] [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

When 'managed' isn't set, the function does nothing.

The function finds the environment by its domain, through the Power Platform API, and reads its protection level.
'Standard' means that the environment is a Managed Environment, and 'Basic' means that it isn't.
An environment without a protection level counts as 'Basic'.

When the protection level differs from the configuration, the function sets it with 'pac admin set-governance-config'.
Turning Managed Environments on is an ordinary change.
Turning them off needs -AllowDestructive, because the environment loses the governance features that it uses, such as sharing limits and solution checker rules.
Microsoft advises checking that no Managed Environment features are in use first.
In what-if mode, the function doesn't change anything, and returns the change that it would make.

The function applies 'managed' even when 'adoptExisting' is true, because the configuration sets it on purpose.

With -NewEnvironment, the deployment would create the environment in what-if mode.
A new environment isn't managed, so the function reports the change to turn it on when 'managed' is true, without reading anything.

Returns an object with one property, Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Power Platform API, and the 'pac' sign-in from 'connectPowerPlatform'.
Only a Power Platform administrator or a Dynamics 365 administrator can change the setting.

## EXAMPLES

### EXAMPLE 1

```powershell
$result = Assert-PowerPlatformManagedEnvironment -Environment $DeploymentConfig.ppEnvironment
$result.Changes
```

Turns Managed Environments on or off, as 'ppEnvironment.managed' says.

## PARAMETERS

### -AllowDestructive

Allow turning Managed Environments off.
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
It must have 'domain'.

```yaml
Type: System.Collections.IDictionary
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

Don't change the setting.
Return the change that the function would make.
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
