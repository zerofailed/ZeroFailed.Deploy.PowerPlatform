---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-PowerPlatformBillingPolicyLink
---

# Assert-PowerPlatformBillingPolicyLink

## SYNOPSIS

Makes sure that an environment is linked to a pay-as-you-go billing policy, so that the policy's Azure subscription pays for it.

## SYNTAX

### __AllParameterSets

```
Assert-PowerPlatformBillingPolicyLink [[-BillingPolicyId] <string>] [-BillingPolicyName] <string>
 [[-EnvironmentId] <string>] [-Domain] <string> [[-Environment] <IDictionary>] [-AllowDestructive]
 [-WhatIfMode] [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The function lists the environments that are linked to the billing policy, through the Power Platform API.
When the environment isn't in the list, the function checks the tenant's other billing policies.
When no policy has the environment, the function adds it to the billing policy.

When another policy has the environment, the function throws, because moving the environment would change which Azure subscription pays for it.
In what-if mode, it writes a warning instead, and reports a change that a real run would stop at.
Remove the environment from the other policy first, or use that policy in the configuration.

In what-if mode, the policy or the environment might not exist yet, because the deployment would create it.
The function then reports the link as a change that it would make.
When the environment exists, it still checks that no other policy has it.
Outside what-if mode, both IDs are required.

The function never removes an environment from a policy.

Returns an object with one property, Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Power Platform API.
The identity must be able to link environments to the policy, as a Power Platform administrator can.

## EXAMPLES

### EXAMPLE 1

```powershell
$result = Assert-PowerPlatformBillingPolicyLink -BillingPolicyId $policy.Id -BillingPolicyName $policy.Name -EnvironmentId $environment.Id -Domain 'contoso-test'
$result.Changes
```

Links the environment 'contoso-test' to the billing policy, if it isn't linked yet.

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

### -BillingPolicyId

The billing policy's ID, from 'Assert-PowerPlatformBillingPolicy'.
It's $null in what-if mode when the deployment would create the policy.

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

### -BillingPolicyName

The billing policy's name, for the messages.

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

### -Domain

The environment's domain, for the messages.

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

### -EnvironmentId

The environment's ID, from 'Assert-PowerPlatformEnvironment'.
It's $null in what-if mode when the deployment would create the environment.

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

### -WhatIfMode

Don't link the environment.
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
