---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/15/2026
PlatyPS schema version: 2024-05-01
title: Assert-PowerPlatformEnvironment
---

# Assert-PowerPlatformEnvironment

## SYNOPSIS

Makes sure that a Power Platform environment exists, with the type, region, language and currency in the configuration.

## SYNTAX

### __AllParameterSets

```
Assert-PowerPlatformEnvironment [-Environment] <IDictionary> [[-TimeoutMinutes] <int>]
 [-AllowDestructive] [-WhatIfMode] [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

The function finds the environment by its domain, through the Power Platform API.
The domain is the first part of the environment's Dataverse URL, such as 'contoso-test' in 'https://contoso-test.crm11.dynamics.com'.

When there is no such environment, the function creates it with 'pac admin create', with a Dataverse database, and waits for it.
It then waits for the Power Platform API to list the new environment, for up to 10 minutes, and checks that the environment has the type, region, language and currency in the configuration.
The function never creates an environment when 'adoptExisting' is true.
It throws instead, because an adopted environment must already exist.
Nor does it create an environment when the configuration gives 'url', because the URL means that the environment already exists.
The deployment's identity probably can't see it.

If another environment already uses the domain, 'pac' adds a number to it, such as 'contoso-test1'.
The function then can't find the new environment, so it throws, and names the environment that 'pac' created.
Before it creates an environment, the function also looks for such a numbered copy with the configured display name and type, and throws if it finds one, so that a second run doesn't create another copy.

When the environment exists, the function compares it with the configuration.
It reads the type and region from the Power Platform API, and the language and currency from the environment's Dataverse Web API.
It compares only the settings that the configuration gives.

- A difference in the type, region, language or currency throws, with every difference listed, because the deployment can't change these.
In what-if mode, the function writes a warning instead, and reports each difference as a change that a real run would stop at.
When 'adoptExisting' is true, the function reports each difference as a change that it left as it is, and doesn't throw.
- The region in the configuration matches when it's the environment's geography ('geo') or its Azure region ('azureRegion'), ignoring case.
- A difference in the display name is reported as a change that the function left as it is, because the Power Platform API can't rename an environment.
- 'url', when the configuration gives it, must be the environment's URL.
A different URL always throws, because later tasks use the URL.

The function follows the deployment's safeguards.
In what-if mode it doesn't create the environment, and returns the change that it would make.

Returns an object with these properties:

- Id: the environment's ID, or $null when it doesn't exist yet in what-if mode.
- Url: the environment's Dataverse URL, without a trailing '/', or $null when it doesn't exist yet.
- DisplayName: the environment's display name.
- Exists: $false only in what-if mode, when the function would create the environment.
- Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the APIs, and the 'pac' sign-in from 'connectPowerPlatform', to create an environment.

## EXAMPLES

### EXAMPLE 1

```powershell
$result = Assert-PowerPlatformEnvironment -Environment $DeploymentConfig.ppEnvironment
$result.Url
```

Creates the environment in the configuration if it doesn't exist, checks its settings, and returns its URL.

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

### -Environment

The 'ppEnvironment' section of the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it.
It must have 'domain' and 'type'.
It must also have 'displayName', 'region', 'language' and 'currency' when the function creates the environment.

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

### -TimeoutMinutes

The longest time for 'pac admin create' to wait for a new environment, in minutes.
The default is 60.
After 'pac' finishes, the function waits up to 10 more minutes for the Power Platform API to list the environment, and up to 5 more minutes for its Dataverse Web API.

```yaml
Type: System.Int32
DefaultValue: 60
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

Don't create the environment.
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

An object with the ID, URL and display name of the environment, whether it exists, and the change records.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
