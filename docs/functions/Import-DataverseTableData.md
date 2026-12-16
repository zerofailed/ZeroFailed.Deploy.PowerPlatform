---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/16/2026
PlatyPS schema version: 2024-05-01
title: Import-DataverseTableData
---

# Import-DataverseTableData

## SYNOPSIS

Restores the records of some Dataverse tables, with their IDs, lookups, owners, states and many-to-many relationships.

## SYNTAX

### __AllParameterSets

```
Import-DataverseTableData [-EnvironmentUrl] <string> [-Data] <IDictionary>
 [[-OwnerMap] <IDictionary>] [[-DefaultOwnerId] <string>] [[-Environment] <IDictionary>]
 [-RunCustomLogic] [-AllowDestructive] [-WhatIfMode] [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

Systems outside Dataverse can refer to records by their IDs, so the restore keeps each record's ID.
It creates a record that doesn't exist, and overwrites one that does, with an upsert: a PATCH to the record's URL.
It leaves alone the records in the environment that aren't in the data, and the columns that the data doesn't have.

The restore overwrites records, so it needs -AllowDestructive in every environment.
The function checks this before it reads or writes anything else.

The function works out the order of the tables with Get-DataverseTableLoadOrder.
It checks the data and the owners.
It also checks that each record that a lookup or a many-to-many relationship refers to is in the data or in the environment.
A problem stops the function before it writes anything.
Then it restores the data in these steps:

- The function activates each inactive record that the data makes active, because Dataverse doesn't allow changes to some inactive records.
- The first pass creates or updates each record, table by table, without the lookups that wait for the second pass.
- The second pass sets those lookups, once every record exists.
- The function sets the state (statecode and statuscode) of each other record whose state in the environment differs from the data, because Dataverse creates records active.
- It adds the many-to-many relationships in the data that the environment doesn't have, and doesn't remove any.

Each step sends its requests in $batch requests of 100, with _invokeDataverseBatch.
Dataverse saves each batch completely or not at all, and the function stops at the first batch that fails.

Owners: the restore gives each record of a user-owned table the owner in the data.
The owner needs its 'Microsoft.Dynamics.CRM.lookuplogicalname' annotation, which says whether it's a user or a team.
The owner map changes the ID of an owner, such as a user whose ID differs in the target environment.
The function stops when a mapped owner doesn't exist.
The default owner replaces an owner that isn't an enabled user, or a team that can own records, in the environment.
Without a default owner, the function stops before it writes anything, and lists the missing owners.

Created on: a new record keeps the date in its 'createdon', through 'overriddencreatedon'.
Dataverse can't change the date of a record that exists.

Custom logic: by default, each request bypasses the environment's custom plugins and workflows, with the header 'MSCRM.BypassBusinessLogicExecution: CustomSync,CustomAsync'.
It doesn't start Power Automate flows either, because of the header 'MSCRM.SuppressCallbackRegistrationExpanderJob: true'.
So the restore doesn't send emails or change other records.
Bypassing custom logic needs the privilege prvBypassCustomBusinessLogic, which the System Administrator role has.
Use -RunCustomLogic to send neither header.

The function doesn't copy file and image columns.
It gives a warning for each table that has them.

Some tables, such as cases and opportunities, close their records with their own messages, so Dataverse doesn't let the restore set their states.
Dataverse also doesn't allow changes to some records once they're closed.
A restore of these tables can fail.

In what-if mode, the function doesn't change anything.
It reads the environment, and reports the records that it would create and overwrite, and the relationships that it would add.

When a step fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges'].
They include the table or relationship of the failed batch, because the batches before it stay saved.

Returns an object with these properties:

- Order: the tables' logical names, in the order that the function loaded them.
- Changes: the change records, for the list at the end of the run.

The function needs the Azure sign-in from 'connectAzure', for the Web API.

## EXAMPLES

### EXAMPLE 1

```powershell
$data = @{
    Tables = @{
        zfs_product = @(
            @{ zfs_productid = '00000000-0000-0000-0000-000000000001'; zfs_name = 'Widget'; statecode = 0; statuscode = 1 }
        )
    }
}
$result = Import-DataverseTableData -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Data $data -Environment $DeploymentConfig.ppEnvironment -AllowDestructive
$result.Changes
```

Creates the product 'Widget' with its ID, or overwrites it.

## PARAMETERS

### -AllowDestructive

Allow the restore, which overwrites records.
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

### -Data

The data to restore, a hashtable with two keys.
'Tables' maps each table's logical name onto its records, as the Dataverse Web API returns them, with the 'Microsoft.Dynamics.CRM.lookuplogicalname' annotations.
'ManyToMany' is optional, and maps the schema name of each many-to-many relationship onto its associations: each a hashtable with the IDs of the two records, by the relationship's intersect columns.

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

### -DefaultOwnerId

The ID of the user that owns the records whose owners aren't in the environment.

```yaml
Type: System.String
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

The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'.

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

### -OwnerMap

Maps the ID of an owner in the data onto the ID of a user or team in the environment.
A user maps onto a user, and a team onto a team.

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

### -RunCustomLogic

Let the environment's custom plugins, workflows and Power Automate flows run for the restored records.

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

An object with the load order and the change records.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
