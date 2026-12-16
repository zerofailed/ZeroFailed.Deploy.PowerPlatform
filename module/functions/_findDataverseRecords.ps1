# <copyright file="_findDataverseRecords.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _findDataverseRecords {
    <#
    .SYNOPSIS
        Returns the records of a Dataverse table that have some IDs.
    .DESCRIPTION
        Looks the IDs up through the Dataverse Web API, with the 'In' query function, 50 IDs in each request. Returns a hashtable of the records that exist, by their IDs in lowercase. Each record has its primary key and the columns in -Select.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER EntitySetName
        The table's entity set, such as 'zfs_products'.
    .PARAMETER PrimaryIdAttribute
        The table's primary key column, such as 'zfs_productid'.
    .PARAMETER Ids
        The IDs to look up.
    .PARAMETER Select
        Other columns to read, such as 'statecode'.
    .PARAMETER Filter
        Another condition that each record must meet, such as 'isdisabled eq false'.
    .EXAMPLE
        (_findDataverseRecords -EnvironmentUrl $url -EntitySetName 'zfs_products' -PrimaryIdAttribute 'zfs_productid' -Ids $ids).Keys

        Returns the IDs of the products that exist.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [string] $EntitySetName,

        [Parameter(Mandatory)]
        [string] $PrimaryIdAttribute,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Ids,

        [Parameter()]
        [string[]] $Select,

        [Parameter()]
        [string] $Filter
    )

    $found = @{}
    $columns = (@($PrimaryIdAttribute) + @($Select | Where-Object { $_ })) -join ','
    $unique = @($Ids | ForEach-Object { "$_".ToLowerInvariant() } | Select-Object -Unique)
    for ($start = 0; $start -lt $unique.Count; $start += 50) {
        $chunk = $unique[$start..([Math]::Min($start + 49, $unique.Count - 1))]
        $values = ($chunk | ForEach-Object { "'$_'" }) -join ','
        $condition = "Microsoft.Dynamics.CRM.In(PropertyName=@p1,PropertyValues=@p2)"
        if ($Filter) {
            $condition = "$condition and $Filter"
        }
        $path = "${EntitySetName}?`$select=$columns&`$filter=$condition&@p1='$PrimaryIdAttribute'&@p2=[$values]"
        $records = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path $path -All
        foreach ($record in @($records | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            $found["$($record[$PrimaryIdAttribute])".ToLowerInvariant()] = $record
        }
    }
    $found
}
