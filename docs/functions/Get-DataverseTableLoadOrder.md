---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/16/2026
PlatyPS schema version: 2024-05-01
title: Get-DataverseTableLoadOrder
---

# Get-DataverseTableLoadOrder

## SYNOPSIS

Works out the order in which to restore the data of some Dataverse tables, and which lookups to set in a second pass, from the lookups between the tables.

## SYNTAX

### __AllParameterSets

```
Get-DataverseTableLoadOrder [-EnvironmentUrl] <string> [-Tables] <string[]> [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

A record can only refer to a record that exists.
So when a table has a lookup to another table in the list, the other table loads first.
When the lookups form a cycle, such as two tables with lookups to each other, no order works.
The restore then leaves some lookups out of the first pass, and sets them in a second pass, once every record exists.
A lookup from a table to itself always waits for the second pass.

The function reads each table's metadata from the environment's Dataverse Web API, so the solutions that add the tables must be imported first.

It sorts the tables so that each one loads after the tables that its lookups refer to.
Tables that could load in either order keep the order of the list.
When the lookups form a cycle, the function chooses a table to load next, and moves its lookups to the tables that haven't loaded yet to the second pass.
It chooses among the tables on the cycle: the table that needs the fewest lookups moved, then the one that the most other tables are waiting for, then the first in the list.

A lookup that Dataverse requires (its required level is SystemRequired) can't wait for the second pass, because Dataverse won't create a record without it.
Neither can a lookup that Dataverse can't update.
When a cycle can only be broken by moving such a lookup, the function throws an error that names the tables on the cycle.
A lookup that Dataverse can only set on a record that exists always waits for the second pass, and doesn't affect the order.

Lookups to tables that aren't in the list don't affect the order.
The restore sets them in the first pass, so the records that they refer to must exist in the environment.

Returns an object with these properties:

- Order: the tables' logical names, in the order to load them.
- Tables: the metadata of each table, by logical name, in the order to load them, where each lookup has Deferred, which is $true when the restore sets it in the second pass.
- ManyToMany: the many-to-many relationships between tables in the list, once each, which the restore sets after both passes.

## EXAMPLES

### EXAMPLE 1

```powershell
$plan = Get-DataverseTableLoadOrder -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Tables 'zfs_productmatching', 'zfs_product'
$plan.Order
```

Returns 'zfs_product', then 'zfs_productmatching', because each product match has a lookup to a product.

## PARAMETERS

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

### -Tables

The logical names of the tables to restore, such as 'zfs_product'.
The names ignore case.

```yaml
Type: System.String[]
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

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

### System.Management.Automation.PSObject

An object with the load order and the metadata of the tables.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
