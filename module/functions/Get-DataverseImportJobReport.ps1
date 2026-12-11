# <copyright file="Get-DataverseImportJobReport.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Get-DataverseImportJobReport {
    <#
    .SYNOPSIS
        Reads a solution import job from Dataverse, with the components that failed.
    .DESCRIPTION
        Every solution import creates an import job in Dataverse, which records the progress of the import and the result of each component. The function reads one import job through the Dataverse Web API, and returns an object with these properties:

        - ImportJobId: the ID of the import job.
        - SolutionName: the unique name of the solution.
        - Progress: how much of the import is done, from 0 to 100.
        - StartedOn and CompletedOn: when the import started and finished, as Dataverse wrote them. CompletedOn is $null while the import is running.
        - Problems: the components that failed or gave a warning, from the job's data. Each has the keys Component, Name, Result, ErrorCode and ErrorText.

        Give -ImportJobId to read one import job. Or give -SolutionName to read the most recent import job of that solution. With -Since, the function only looks at the jobs created since that time, so that it doesn't report an earlier import. It returns $null when there is no matching job.

        The function gets its access token from the Azure sign-in, which the 'connectAzure' task makes.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment, such as 'https://contoso-test.crm.dynamics.com'.
    .PARAMETER ImportJobId
        The ID of the import job.
    .PARAMETER SolutionName
        The unique name of the solution.
    .PARAMETER Since
        With -SolutionName, the earliest time at which the import job can have been created.
    .EXAMPLE
        ```powershell
        $report = Get-DataverseImportJobReport -EnvironmentUrl 'https://contoso-test.crm.dynamics.com' -SolutionName Contoso
        $report.Problems | Where-Object Result -eq 'failure'
        ```

        Lists the components that failed in the latest import of the solution 'Contoso'.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding(DefaultParameterSetName = 'BySolution')]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory, ParameterSetName = 'ById')]
        [guid] $ImportJobId,

        [Parameter(Mandatory, ParameterSetName = 'BySolution')]
        [ValidateNotNullOrEmpty()]
        [string] $SolutionName,

        [Parameter(ParameterSetName = 'BySolution')]
        [datetime] $Since
    )

    $select = '$select=importjobid,solutionname,progress,startedon,completedon,createdon,data'

    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        try {
            $job = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "importjobs($ImportJobId)?$select"
        }
        catch {
            # A missing record is 404, with the code for a record that doesn't exist
            if ($_.Exception.Message -match 'returned 404 for ' -and $_.Exception.Message -match '0x80040217') { return $null }
            throw
        }
    }
    else {
        $filter = "solutionname eq '$($SolutionName.Replace("'", "''"))'"
        if ($PSBoundParameters.ContainsKey('Since')) {
            $filter += " and createdon ge $($Since.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [cultureinfo]::InvariantCulture))"
        }
        $path = "importjobs?$select&`$filter=$([uri]::EscapeDataString($filter))&`$orderby=createdon desc&`$top=1"
        $job = @(_invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path $path -All) | Select-Object -First 1
    }

    if ($null -eq $job) {
        return $null
    }

    [pscustomobject]@{
        ImportJobId = $job['importjobid']
        SolutionName = $job['solutionname']
        Progress = $job['progress']
        StartedOn = $job['startedon']
        CompletedOn = $job['completedon']
        Problems = @(_readImportJobData -Data $job['data'])
    }
}
