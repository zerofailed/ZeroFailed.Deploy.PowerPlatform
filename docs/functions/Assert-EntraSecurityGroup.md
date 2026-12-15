---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-EntraSecurityGroup
---

# Assert-EntraSecurityGroup

## SYNOPSIS

Makes sure that an Entra ID security group exists, with the description in the configuration.

## SYNTAX

### __AllParameterSets

```
Assert-EntraSecurityGroup [-Group] <IDictionary> [-LookupOnly] [-WhatIfMode] [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The function finds the group by its display name, through Microsoft Graph.
Display names aren't unique in Entra ID, so the function stops when more than one group has the name, or when the group with the name isn't a security group.

When there's no group with the name, the function creates a security group that isn't mail-enabled, with the deployment's identity as its owner.
So the identity can update the group later, even when it has only 'Group.Create'.
When the configuration gives a description that differs from the group's, the function updates it.
Both are ordinary changes.
The function never deletes a group, and doesn't manage its members.

With -LookupOnly, the function only finds the group.
A missing group stops the run, and a different description is reported and left as it is.
Use it when the deployment's identity can read groups but can't create them.

In what-if mode, the function doesn't change anything, and returns the changes that it would make.
A group that's missing with -LookupOnly gives a warning, and a change that would stop a real run.

Returns an object with these properties:

- Name: the group's display name.
- Id: the group's object ID, or nothing when the group would be created in what-if mode.
- Exists: whether the group exists.
- Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for Microsoft Graph.
The identity needs permission to read groups, such as 'Group.Read.All'.
To create groups, it needs 'Group.Create' as well.
To update the description of a group that it didn't create, it must own the group, or have 'Group.ReadWrite.All'.

## EXAMPLES

### EXAMPLE 1

```powershell
$result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso test makers'; description = 'Makers of the test environment' }
$result.Id
```

Finds or creates the security group 'Contoso test makers', and returns its object ID.

## PARAMETERS

### -Group

One item of 'entraGroups' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it.
It has 'name', and can have 'description' and 'mailNickname'.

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

### -LookupOnly

Only find the group.
Don't create it or change it.
Pass the value of 'EntraGroupsLookupOnly'.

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
