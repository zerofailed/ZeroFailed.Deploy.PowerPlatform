# <copyright file="_getLatestImportJobId.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getLatestImportJobId {
    <#
    .SYNOPSIS
        Gets the ID of the most recent import job of a solution, without its data.
    .DESCRIPTION
        Import-DataverseSolution calls this before an import, so that after a failure it can tell this run's import job from an earlier one. Returns the ID as text, or $null when the solution has no import job.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment.
    .PARAMETER SolutionName
        The unique name of the solution.
    .EXAMPLE
        _getLatestImportJobId -EnvironmentUrl 'https://contoso-test.crm.dynamics.com' -SolutionName Contoso

        Returns the ID of the latest import job of the solution 'Contoso'.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [string] $SolutionName
    )

    $filter = [uri]::EscapeDataString("solutionname eq '$($SolutionName.Replace("'", "''"))'")
    $job = @(_invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "importjobs?`$select=importjobid&`$filter=$filter&`$orderby=createdon desc&`$top=1" -All) |
        Select-Object -First 1

    return $job ? "$($job['importjobid'])" : $null
}
