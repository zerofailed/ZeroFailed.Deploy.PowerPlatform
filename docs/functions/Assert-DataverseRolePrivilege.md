---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-DataverseRolePrivilege
---

# Assert-DataverseRolePrivilege

## SYNOPSIS

Makes sure that a Dataverse security role has the privileges in the configuration, at the depths in the configuration.

## SYNTAX

### __AllParameterSets

```
Assert-DataverseRolePrivilege [[-EnvironmentUrl] <string>] [-RolePrivilege] <IDictionary>
 [[-Environment] <IDictionary>] [-NewEnvironment] [-AllowDestructive] [-WhatIfMode]
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

Some privileges, such as 'prvReadRecordAuditHistory' (view audit history), can't be set in a solution for a role that the solution doesn't own, such as a role that Dataverse supplies.
This function sets them after the solutions are imported.

The function finds the role by its name in the environment's root business unit.
Dataverse copies the role to each child business unit, with the same privileges.
The names ignore case.
The function then finds each privilege by its name, and reads the role's current privileges, through the Dataverse Web API.

The depth of a privilege says which records it applies to.
These are the depths, with the names that the Power Platform admin center uses:

- Basic: User.
- Local: Business Unit.
- Deep: Parent: Child Business Units.
- Global: Organization.
- None: the role doesn't have the privilege.

The function manages only the privileges that the configuration lists, and leaves the role's other privileges alone.
Adding a privilege, or raising its depth, is an ordinary change.
Lowering its depth, or removing it with the depth 'None', needs -AllowDestructive, because it takes access away from the people who have the role.
To lower a depth, the function removes the privilege, then adds it at the new depth.
A privilege with the depth 'None' that the environment doesn't have needs no change.
A depth that the privilege can't have stops the run, in what-if mode as well.

A role or privilege that the environment doesn't have stops a real run.
In what-if mode, it gives a warning instead, because a solution that the run would import may add it.

After it makes its changes, the function reads the role's privileges again, and stops with an error when a depth isn't the one that it set.
The change isn't in the list of changes then.

The function checks every change against the safeguards before it makes any.
When a change fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges'].

In what-if mode, the function doesn't change anything, and returns the changes that it would make.
With -NewEnvironment, the environment would be created, so the function reports each privilege that the role would get as a change, without reading anything.

Returns an object with these properties:

- Name: the role's name, from the configuration.
- Id: the role's ID in the root business unit, or nothing when the role doesn't exist in what-if mode.
- Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Web API.
The identity needs the System Administrator role in the environment.

## EXAMPLES

### EXAMPLE 1

```powershell
$rolePrivilege = @{ role = 'Auditor'; privileges = @(@{ name = 'prvReadRecordAuditHistory'; depth = 'Global' }) }
$result = Assert-DataverseRolePrivilege -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -RolePrivilege $rolePrivilege -Environment $DeploymentConfig.ppEnvironment
$result.Changes
```

Lets people with the role 'Auditor' view the audit history of every record in the environment.

## PARAMETERS

### -AllowDestructive

Allow lowering the depth of a privilege, and removing a privilege.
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

### -RolePrivilege

One item of 'rolePrivileges' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it.
It has 'role', the role's name, and 'privileges', a list of items with 'name' and 'depth'.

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
