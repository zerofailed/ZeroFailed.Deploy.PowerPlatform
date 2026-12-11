---
document type: cmdlet
external help file: ZeroFailed.Deploy.PowerPlatform-Help.xml
HelpUri: https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
Locale: en-US
Module Name: ZeroFailed.Deploy.PowerPlatform
ms.date: 12/11/2026
PlatyPS schema version: 2024-05-01
title: Get-DataverseImportJobReport
---

# Get-DataverseImportJobReport

## SYNOPSIS

Reads a solution import job from Dataverse, with the components that failed.

## SYNTAX

### BySolution (Default)

```
Get-DataverseImportJobReport -EnvironmentUrl <string> -SolutionName <string> [-Since <datetime>]
 [<CommonParameters>]
```

### ById

```
Get-DataverseImportJobReport -EnvironmentUrl <string> -ImportJobId <guid> [<CommonParameters>]
```

## ALIASES

## DESCRIPTION

Every solution import creates an import job in Dataverse, which records the progress of the import and the result of each component.
The function reads one import job through the Dataverse Web API, and returns an object with these properties:

- ImportJobId: the ID of the import job.
- SolutionName: the unique name of the solution.
- Progress: how much of the import is done, from 0 to 100.
- StartedOn and CompletedOn: when the import started and finished, as Dataverse wrote them.
CompletedOn is $null while the import is running.
- Problems: the components that failed or gave a warning, from the job's data.
Each has the keys Component, Name, Result, ErrorCode and ErrorText.

Give -ImportJobId to read one import job.
Or give -SolutionName to read the most recent import job of that solution.
With -Since, the function only looks at the jobs created since that time, so that it doesn't report an earlier import.
It returns $null when there is no matching job.

The function gets its access token from the Azure sign-in, which the 'connectAzure' task makes.

## EXAMPLES

### EXAMPLE 1

```powershell
$report = Get-DataverseImportJobReport -EnvironmentUrl 'https://contoso-test.crm.dynamics.com' -SolutionName Contoso
$report.Problems | Where-Object Result -eq 'failure'
```

Lists the components that failed in the latest import of the solution 'Contoso'.

## PARAMETERS

### -EnvironmentUrl

The URL of the Dataverse environment, such as 'https://contoso-test.crm.dynamics.com'.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -ImportJobId

The ID of the import job.

```yaml
Type: System.Guid
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: ById
  Position: Named
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Since

With -SolutionName, the earliest time at which the import job can have been created.

```yaml
Type: System.DateTime
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: BySolution
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -SolutionName

The unique name of the solution.

```yaml
Type: System.String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: BySolution
  Position: Named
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

The import job, with the properties ImportJobId, SolutionName, Progress, StartedOn, CompletedOn and Problems. The function returns $null when there is no matching job.

## NOTES

## RELATED LINKS

- [](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md)
