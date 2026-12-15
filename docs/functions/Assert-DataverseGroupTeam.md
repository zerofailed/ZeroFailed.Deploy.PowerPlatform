---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-DataverseGroupTeam
---

# Assert-DataverseGroupTeam

## SYNOPSIS

Makes sure that a Dataverse group team exists for an Entra ID security group, with the name and security roles in the configuration.

## SYNTAX

### __AllParameterSets

```
Assert-DataverseGroupTeam [[-EnvironmentUrl] <string>] [-Team] <IDictionary> [[-GroupId] <string>]
 [[-Environment] <IDictionary>] [-NewEnvironment] [-AllowDestructive] [-WhatIfMode]
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

A group team gives the members of an Entra ID security group access to a Dataverse environment, through the team's security roles.
One group can have a team for each membership type: 'Members', 'Owners', 'Guests' and 'MembersAndGuests'.
So the function finds the team by its group and membership type, through the Dataverse Web API.
A team's membership type can't change after the team is created.

When there's no team, the function creates one in the root business unit, with the name in the configuration.
When the team's name differs, the function renames it.
Both are ordinary changes.

When the configuration gives 'roles', the team gets exactly those roles.
The function finds each role by its name in the team's business unit, because each business unit has its own copy of a role.
Adding a role is an ordinary change.
Removing a role that the configuration doesn't list needs -AllowDestructive, because it takes access away from the group's members.
When the configuration doesn't give 'roles', the function doesn't change the team's roles.

When a change fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges'].

A role that the environment doesn't have stops a real run.
In what-if mode, it gives a warning instead, because a solution that the run would import may add the role.

In what-if mode, the function doesn't change anything, and returns the changes that it would make.
With -NewEnvironment, or without -GroupId, the environment or the group would be created, so the function reports the team and its roles as changes, without reading anything.

Returns an object with these properties:

- Name: the team's name.
- Id: the team's ID, or nothing when the team would be created in what-if mode.
- Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Web API.
The identity needs the System Administrator role in the environment.

## EXAMPLES

### EXAMPLE 1

```powershell
$team = @{ name = 'Makers'; entraGroup = 'Contoso test makers'; membershipType = 'Members'; roles = @('Environment Maker') }
$result = Assert-DataverseGroupTeam -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Team $team -GroupId $groupId -Environment $DeploymentConfig.ppEnvironment
$result.Changes
```

Creates or renames the team 'Makers' for the members of the group, and gives it the role 'Environment Maker' only.

## PARAMETERS

### -AllowDestructive

Allow removing a role from the team.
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

The 'ppEnvironment' section of the environment's configuration.
The function uses it for the safeguards and its messages.

```yaml
Type: System.Collections.IDictionary
DefaultValue: ''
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

### -GroupId

The object ID of the team's Entra ID security group.
It can be empty in what-if mode, when the group would be created.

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

### -Team

One item of 'dataverseTeams' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it.
It has 'name', 'entraGroup' and 'membershipType', and can have 'roles'.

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

### -WhatIfMode

Don't change anything.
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

An object with the results and the change records.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
