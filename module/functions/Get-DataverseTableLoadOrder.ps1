# <copyright file="Get-DataverseTableLoadOrder.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Get-DataverseTableLoadOrder {
    <#
    .SYNOPSIS
        Works out the order in which to restore the data of some Dataverse tables, and which lookups to set in a second pass, from the lookups between the tables.
    .DESCRIPTION
        A record can only refer to a record that exists. So when a table has a lookup to another table in the list, the other table loads first. When the lookups form a cycle, such as two tables with lookups to each other, no order works. The restore then leaves some lookups out of the first pass, and sets them in a second pass, once every record exists. A lookup from a table to itself always waits for the second pass.

        The function reads each table's metadata from the environment's Dataverse Web API, so the solutions that add the tables must be imported first.

        It sorts the tables so that each one loads after the tables that its lookups refer to. Tables that could load in either order keep the order of the list. When the lookups form a cycle, the function chooses a table to load next, and moves its lookups to the tables that haven't loaded yet to the second pass. It chooses among the tables on the cycle: the table that needs the fewest lookups moved, then the one that the most other tables are waiting for, then the first in the list.

        A lookup that Dataverse requires (its required level is SystemRequired) can't wait for the second pass, because Dataverse won't create a record without it. Neither can a lookup that Dataverse can't update. When a cycle can only be broken by moving such a lookup, the function throws an error that names the tables on the cycle. A lookup that Dataverse can only set on a record that exists always waits for the second pass, and doesn't affect the order.

        Lookups to tables that aren't in the list don't affect the order. The restore sets them in the first pass, so the records that they refer to must exist in the environment.

        Returns an object with these properties:

        - Order: the tables' logical names, in the order to load them.
        - Tables: the metadata of each table, by logical name, in the order to load them, where each lookup has Deferred, which is $true when the restore sets it in the second pass.
        - ManyToMany: the many-to-many relationships between tables in the list, once each, which the restore sets after both passes.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'.
    .PARAMETER Tables
        The logical names of the tables to restore, such as 'zfs_product'. The names ignore case.
    .EXAMPLE
        ```powershell
        $plan = Get-DataverseTableLoadOrder -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -Tables 'zfs_productmatching', 'zfs_product'
        $plan.Order
        ```

        Returns 'zfs_product', then 'zfs_productmatching', because each product match has a lookup to a product.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [string[]] $Tables
    )

    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($table in $Tables) {
        $name = "$table".Trim().ToLowerInvariant()
        if ($name -cnotmatch '^[a-z][a-z0-9_]*\z') {
            throw "'$table' isn't the logical name of a table. A logical name has lowercase letters, digits and underscores, such as 'zfs_product'."
        }
        if (!$names.Contains($name)) {
            $names.Add($name)
        }
    }

    $metadata = @{}
    foreach ($name in $names) {
        $metadata[$name] = _getDataverseTableMetadata -EnvironmentUrl $EnvironmentUrl -LogicalName $name
    }

    # For each table, the lookups to other tables in the list that it waits for. A lookup from a table to itself always waits for the second pass.
    $waitsFor = @{}
    foreach ($name in $names) {
        $waitsFor[$name] = @{}
        foreach ($lookupName in @($metadata[$name].Lookups.Keys | Sort-Object)) {
            $lookup = $metadata[$name].Lookups[$lookupName]
            $lookup.Deferred = $false
            # A lookup that Dataverse requires, or can't update, must be set when the record is created
            $lookup.MustBeSetOnCreate = $lookup.Required -or !$lookup.CanUpdate
            if (!$lookup.CanCreate) {
                # Dataverse can only set it on a record that exists
                $lookup.Deferred = $true
                continue
            }
            $targets = @($lookup.Targets.Keys | Where-Object { $names.Contains($_) })
            if ($targets -contains $name) {
                if ($lookup.MustBeSetOnCreate) {
                    throw "The lookup '$lookupName' of the table '$name' refers to the same table, and must be set when a record is created, because Dataverse requires it or can't update it. So the restore can't create the records in any order."
                }
                $lookup.Deferred = $true
                continue
            }
            if ($targets.Count -gt 0) {
                $waitsFor[$name][$lookupName] = $targets
            }
        }
    }

    $order = [System.Collections.Generic.List[string]]::new()
    $remaining = [System.Collections.Generic.List[string]]::new($names)
    # The lookups of a table that refer to tables that haven't loaded yet, and haven't moved to the second pass
    $pending = {
        param ($Name)
        @($waitsFor[$Name].Keys | Where-Object {
            !$metadata[$Name].Lookups[$_].Deferred -and @($waitsFor[$Name][$_] | Where-Object { !$order.Contains($_) }).Count -gt 0
        } | Sort-Object)
    }

    # The tables that haven't loaded yet, that a table waits for through its pending lookups
    $waitsOn = {
        param ($Name)
        @(& $pending $Name | ForEach-Object { $waitsFor[$Name][$_] } | Where-Object { !$order.Contains($_) } | Select-Object -Unique)
    }
    # Whether a table waits, through other tables, for itself
    $isOnCycle = {
        param ($Name)
        $seen = [System.Collections.Generic.HashSet[string]]::new()
        $queue = [System.Collections.Generic.Queue[string]]::new()
        foreach ($table in (& $waitsOn $Name)) { $queue.Enqueue($table) }
        while ($queue.Count -gt 0) {
            $table = $queue.Dequeue()
            if ($table -eq $Name) {
                return $true
            }
            if ($seen.Add($table)) {
                foreach ($next in (& $waitsOn $table)) { $queue.Enqueue($next) }
            }
        }
        return $false
    }

    while ($remaining.Count -gt 0) {
        $next = $remaining | Where-Object { (& $pending $_).Count -eq 0 } | Select-Object -First 1
        if (!$next) {
            # Every table that's left waits for another one, so the lookups form at least one cycle. Only a table on a cycle can break it.
            $onCycle = @($remaining | Where-Object { & $isOnCycle $_ })
            $best = $null
            foreach ($candidate in $onCycle) {
                $lookupNames = & $pending $candidate
                if (@($lookupNames | Where-Object { $metadata[$candidate].Lookups[$_].MustBeSetOnCreate }).Count -gt 0) {
                    continue
                }
                $waiting = @($remaining | Where-Object { $_ -ne $candidate -and (& $waitsOn $_) -contains $candidate }).Count
                if (!$best -or $lookupNames.Count -lt $best.Lookups.Count -or ($lookupNames.Count -eq $best.Lookups.Count -and $waiting -gt $best.Waiting)) {
                    $best = @{ Name = $candidate; Lookups = $lookupNames; Waiting = $waiting }
                }
            }
            if (!$best) {
                throw "The lookups between the tables $(($onCycle | ForEach-Object { "'$_'" }) -join ', ') form one or more cycles. Each lookup that could break them must be set when a record is created, because Dataverse requires it or can't update it. So the restore can't create the records in any order."
            }
            foreach ($lookupName in $best.Lookups) {
                $metadata[$best.Name].Lookups[$lookupName].Deferred = $true
                Write-Verbose "The lookup '$lookupName' of the table '$($best.Name)' is part of a cycle, so the restore sets it in a second pass."
            }
            $next = $best.Name
        }
        $order.Add($next)
        $null = $remaining.Remove($next)
    }

    $orderedTables = [ordered]@{}
    foreach ($name in $order) {
        foreach ($lookup in $metadata[$name].Lookups.Values) {
            # Only the ordering needs it
            $lookup.Remove('MustBeSetOnCreate')
        }
        $orderedTables[$name] = $metadata[$name]
    }

    # Each many-to-many relationship is in the metadata of both its tables
    $manyToMany = [ordered]@{}
    foreach ($name in $order) {
        foreach ($relationship in $metadata[$name].ManyToMany) {
            if ($names.Contains($relationship.Entity1) -and $names.Contains($relationship.Entity2) -and !$manyToMany.Contains($relationship.SchemaName)) {
                $manyToMany[$relationship.SchemaName] = $relationship
            }
        }
    }

    [pscustomobject]@{
        Order = $order.ToArray()
        Tables = $orderedTables
        ManyToMany = @($manyToMany.Values)
    }
}
