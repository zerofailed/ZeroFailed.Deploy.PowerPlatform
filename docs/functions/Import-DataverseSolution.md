---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/11/2026
PlatyPS schema version: 2024-05-01
title: Import-DataverseSolution
---

# Import-DataverseSolution

## SYNOPSIS

Imports a solution zip file into a Dataverse environment, and reports the components that failed when the import fails.

## SYNTAX

### __AllParameterSets

```
Import-DataverseSolution [-Path] <string> [-EnvironmentUrl] <string> [[-SettingsFile] <string>]
 [[-TimeoutMinutes] <int>] [[-Environment] <IDictionary>] [-Upgrade] [-ForceOverwrite]
 [-SkipLowerVersion] [-ActivatePlugins] [-PublishChanges] [-AllowDestructive] [-WhatIfMode]
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The function reads the solution's unique name and version from the zip file, and the installed version from the environment, through the Dataverse Web API.
Then it decides what to do:

- With -SkipLowerVersion, when the environment already has the same version or a later one, it doesn't import, and returns nothing.
- It applies the deployment's safeguards.
An import with -ForceOverwrite can't be undone, so it needs -AllowDestructive.
This applies to a first install too, because the solution's components can include ones that already have unmanaged customisations, such as a form of a standard table.
With -WhatIfMode, the function doesn't import.

The function compares versions with four parts, so 1.2.0 and 1.2.0.0 are the same version.

It imports with 'pac solution import --async', which waits for the import to finish, for at most -TimeoutMinutes.
'pac' must be signed in, which the 'connectPowerPlatform' task does.

When the import fails, the function reads the import job with Get-DataverseImportJobReport, and throws one error with the message from 'pac', the progress of the import, and the components that failed.
It notes the latest import job of the solution before the import, so that it doesn't report an earlier import as this one.
If it can't read the import jobs before the import, it writes a warning and imports anyway.
If the import job can't be read, the error says so, and still has the message from 'pac'.
After a time-out, Dataverse might still finish the import, and the error says that too.
When the import job finished with no failed components, the error says that 'pac' failed after the import, such as when it published the customisations.

The function returns a change record, with the properties Action, Target, Description and Status, for the list of changes at the end of the deployment.
The action is 'Create' when the environment doesn't have the solution, 'Update' when it does, and 'Overwrite' with -ForceOverwrite.
The status is 'Changed' when the function imported the solution, 'WouldChange' when it would import it in a real run, and 'WouldStop' when a real run would refuse the import.

## EXAMPLES

### EXAMPLE 1

```powershell
Import-DataverseSolution -Path ./Contoso_1.2.0.0_Managed.zip -EnvironmentUrl 'https://contoso-test.crm.dynamics.com' -Upgrade -SettingsFile ./test.settings.json
```

Upgrades the managed solution 'Contoso' to version 1.2.0.0, with the connection references and environment variables in the settings file.

### EXAMPLE 2

```powershell
Import-DataverseSolution -Path ./Contoso_1.2.0.0_Managed.zip -EnvironmentUrl $url -SkipLowerVersion -WhatIfMode
```

Returns a change with the status 'WouldChange' when the environment has an earlier version, and nothing when it has 1.2.0.0 or later.

## PARAMETERS

### -ActivatePlugins

Activate the plug-ins and workflows in the solution ('--activate-plugins').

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

### -AllowDestructive

Allow an import that can't be undone, with -ForceOverwrite.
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

The 'ppEnvironment' section of the environment's configuration, for the safeguards.

```yaml
Type: System.Collections.IDictionary
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 4
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -EnvironmentUrl

The URL of the Dataverse environment, such as 'https://contoso-test.crm.dynamics.com'.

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

### -ForceOverwrite

Overwrite unmanaged customisations ('--force-overwrite').
This can't be undone, so it needs -AllowDestructive.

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

### -Path

The path of the solution zip file.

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

### -PublishChanges

Publish the customisations after the import ('--publish-changes').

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

### -SettingsFile

The path of a deployment settings file, with the values of the solution's connection references and environment variables.

```yaml
Type: System.String
DefaultValue: ''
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

### -SkipLowerVersion

Don't import when the environment already has the same version of the solution, or a later one.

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

### -TimeoutMinutes

The longest time to wait for the import to finish, in minutes.
The default is 60.

```yaml
Type: System.Int32
DefaultValue: 60
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 3
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Upgrade

Upgrade a managed solution in one step ('--stage-and-upgrade').
Dataverse deletes the components that the new version no longer has, with their data.
The function adds the flag only when the zip and the installed solution are both managed, and the installed version is earlier, because otherwise there is nothing to upgrade.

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

Don't import.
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

A change record with the properties Action, Target, Description and Status. The function returns nothing when -SkipLowerVersion skips the import.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
