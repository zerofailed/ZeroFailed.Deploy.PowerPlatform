# <copyright file="_getDataverseSolution.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseSolution {
    <#
    .SYNOPSIS
        Reads the version of a solution that is installed in a Dataverse environment.
    .DESCRIPTION
        Reads the solution with the given unique name through the Dataverse Web API. Returns a hashtable with UniqueName, Version (a [version]) and Managed, or $null when the environment doesn't have the solution.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment.
    .PARAMETER UniqueName
        The unique name of the solution.
    .EXAMPLE
        _getDataverseSolution -EnvironmentUrl 'https://contoso-test.crm.dynamics.com' -UniqueName Contoso

        Returns @{ UniqueName = 'Contoso'; Version = 1.2.0.0; Managed = $true } when version 1.2.0.0 of the managed solution is installed.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [string] $UniqueName
    )

    $filter = [uri]::EscapeDataString("uniquename eq '$($UniqueName.Replace("'", "''"))'")
    $solution = @(_invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path "solutions?`$select=uniquename,version,ismanaged&`$filter=$filter" -All) |
        Select-Object -First 1

    if ($null -eq $solution) {
        return $null
    }

    $version = $null
    if (![version]::TryParse("$($solution['version'])", [ref]$version)) {
        throw "The solution '$UniqueName' in $EnvironmentUrl has the version '$($solution['version'])', which isn't a version number."
    }

    return @{
        UniqueName = $solution['uniquename']
        Version = $version
        Managed = $solution['ismanaged'] -eq $true
    }
}
