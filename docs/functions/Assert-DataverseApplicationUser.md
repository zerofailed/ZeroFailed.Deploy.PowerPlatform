---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-DataverseApplicationUser
---

# Assert-DataverseApplicationUser

## SYNOPSIS

Makes sure that a Dataverse application user exists for an Entra ID application, is enabled, and has the security roles in the configuration.

## SYNTAX

### __AllParameterSets

```
Assert-DataverseApplicationUser [[-EnvironmentUrl] <string>] [-ApplicationUser] <IDictionary>
 [[-Environment] <IDictionary>] [-NewEnvironment] [-AllowDestructive] [-WhatIfMode]
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

An application user lets a service principal or a managed identity, such as a pipeline or a service that reads or writes data, sign in to a Dataverse environment.
Dataverse has one application user for each application.
So the function finds the user by the application's client ID, through the Dataverse Web API.

When there's no application user, the function creates one in the root business unit.
Dataverse fills in its name from the application.
The service principal must exist in the environment's tenant.
When the user is disabled, the function enables it.
Both are ordinary changes.
The function never deletes or disables an application user.

When the configuration gives 'roles', the user gets exactly those roles, from its business unit.
Adding a role is an ordinary change.
Removing a role that the configuration doesn't list needs -AllowDestructive, because it takes access away from the application.
When the configuration doesn't give 'roles', the function doesn't change the user's roles.
A role that the environment doesn't have stops a real run.
In what-if mode, it gives a warning instead, because a solution that the run would import may add the role.

The function checks every change against the safeguards before it makes any.
When a change fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges'].

In what-if mode, the function doesn't change anything, and returns the changes that it would make.
With -NewEnvironment, the environment would be created, so the function reports the user and its roles as changes, without reading anything.

Returns an object with these properties:

- Name: the user, as messages name it: the 'name' in the configuration with the client ID, or the client ID.
- Id: the application user's ID, or nothing when the user would be created in what-if mode.
- Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Web API.
The identity needs the System Administrator role in the environment.

## EXAMPLES

### EXAMPLE 1

```powershell
$user = @{ appId = '00000000-0000-0000-0000-000000000000'; name = 'Contoso pipeline'; roles = @('System Customizer') }
$result = Assert-DataverseApplicationUser -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -ApplicationUser $user -Environment $DeploymentConfig.ppEnvironment
$result.Changes
```

Creates or enables the application user for the pipeline's application, and gives it the role 'System Customizer' only.

## PARAMETERS

### -AllowDestructive

Allow removing a role from the user.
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

### -ApplicationUser

One item of 'applicationUsers' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it.
It has 'appId', and can have 'name' and 'roles'.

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
