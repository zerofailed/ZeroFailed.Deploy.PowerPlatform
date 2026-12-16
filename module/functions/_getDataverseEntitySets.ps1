# <copyright file="_getDataverseEntitySets.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getDataverseEntitySets {
    <#
    .SYNOPSIS
        Returns the entity set and primary key of each table in a Dataverse environment, by the table's logical name.
    .DESCRIPTION
        A lookup in a Web API request names the record that it refers to by its entity set and ID, such as '/accounts(<id>)'. The restore needs the entity sets of the tables that its lookups refer to, including tables that it doesn't restore, and their primary keys to check that the records exist. So the function reads them all in one request.

        Returns a hashtable that maps each table's logical name onto a hashtable with EntitySetName and PrimaryIdAttribute. It leaves out the tables that have no entity set.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .EXAMPLE
        (_getDataverseEntitySets -EnvironmentUrl $url)['account'].EntitySetName

        Returns 'accounts'.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl
    )

    $sets = @{}
    $definitions = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path 'EntityDefinitions?$select=LogicalName,EntitySetName,PrimaryIdAttribute' -All
    foreach ($definition in @($definitions | Where-Object { $_ -is [System.Collections.IDictionary] })) {
        if ($definition['EntitySetName']) {
            $sets["$($definition['LogicalName'])"] = @{ EntitySetName = "$($definition['EntitySetName'])"; PrimaryIdAttribute = "$($definition['PrimaryIdAttribute'])" }
        }
    }
    $sets
}
