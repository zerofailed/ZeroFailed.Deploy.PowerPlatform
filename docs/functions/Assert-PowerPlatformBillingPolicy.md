---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-PowerPlatformBillingPolicy
---

# Assert-PowerPlatformBillingPolicy

## SYNOPSIS

Makes sure that a pay-as-you-go billing policy exists, with the location, Azure subscription and resource group in the configuration, and that it's enabled.

## SYNTAX

### __AllParameterSets

```
Assert-PowerPlatformBillingPolicy [-BillingPolicy] <IDictionary> [[-EnvironmentId] <string>]
 [[-Domain] <string>] [[-Environment] <IDictionary>] [-AllowDestructive] [-WhatIfMode]
 [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

A billing policy links Power Platform environments to an Azure subscription, which pays for what the environments use.
The function finds the policy by its name, through the Power Platform API.
It ignores case, and throws when it finds more than one policy with the name.

When there is no such policy, the function creates it, enabled, with the location, subscription and resource group in the configuration.
Azure then has a Power Platform account resource, with the policy's name, in the resource group.
The resource group must exist.
With -EnvironmentId, before it creates or enables a policy, the function checks that no other policy has the environment.
It throws if one does, so that it doesn't change a policy that the environment can't be linked to.

When the policy exists, the function compares it with the configuration:

- A difference in the location, subscription or resource group throws, with every difference listed, because the Power Platform API can't change these after it creates a policy.
In what-if mode, the function writes a warning instead, and reports each difference as a change that a real run would stop at.
- A policy whose status is 'Disabled' is enabled.

The function follows the deployment's safeguards.
In what-if mode it doesn't create or enable the policy, and returns the changes that it would make.

Returns an object with these properties:

- Id: the policy's ID, or $null when it doesn't exist yet in what-if mode.
- Name: the policy's name.
- Exists: $false only in what-if mode, when the function would create the policy.
- Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Power Platform API.
The identity must be able to create billing policies, as a Power Platform administrator can.
It also needs permission to create resources in the resource group, and to register resource providers in the subscription.

## EXAMPLES

### EXAMPLE 1

```powershell
$policy = @{ name = 'Contoso pay-as-you-go'; location = 'unitedkingdom'; subscriptionId = '00000000-0000-0000-0000-000000000000'; resourceGroup = 'contoso-billing' }
$result = Assert-PowerPlatformBillingPolicy -BillingPolicy $policy -Environment $DeploymentConfig.ppEnvironment
$result.Id
```

Creates the billing policy if it doesn't exist, checks its settings, and returns its ID.

## PARAMETERS

### -AllowDestructive

Pass the value of 'PowerPlatformAllowDestructive', for the safeguards.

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

### -BillingPolicy

The 'ppBillingPolicy' section of the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it, with 'subscriptionId' set.
It must have 'name', 'location', 'subscriptionId' and 'resourceGroup'.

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

### -Domain

The environment's domain, for the messages.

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

### -Environment

The 'ppEnvironment' section of the environment's configuration, for the safeguards.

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

### -EnvironmentId

The ID of the environment that the deployment links to the policy, when the environment exists.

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

### -WhatIfMode

Don't create or enable the policy.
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

An object with the ID and name of the billing policy, whether it exists, and the change records.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
