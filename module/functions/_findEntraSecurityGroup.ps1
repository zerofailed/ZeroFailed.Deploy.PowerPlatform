# <copyright file="_findEntraSecurityGroup.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _findEntraSecurityGroup {
    <#
    .SYNOPSIS
        Finds the Entra ID security group with a display name, through Microsoft Graph.
    .DESCRIPTION
        Returns the group as a dictionary with the properties 'id', 'displayName', 'description', 'securityEnabled', 'mailEnabled' and 'groupTypes'. It returns $null when there is none.

        Display names aren't unique in Entra ID, so the function throws when it finds more than one group with the name. It also throws when the group isn't a security group, because a Dataverse group team needs one. A Microsoft 365 group isn't a security group here, even when it's security-enabled.

        The identity needs permission to read groups in Microsoft Graph, such as 'Group.Read.All'.
    .PARAMETER Name
        The group's display name.
    .EXAMPLE
        _findEntraSecurityGroup -Name 'Contoso makers'

        Returns the security group 'Contoso makers', or $null.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Name
    )

    # OData writes a single quote in a string as two
    $filter = [uri]::EscapeDataString("displayName eq '$($Name.Replace("'", "''"))'")
    $list = _invokeGraphApi -Method GET -Path "groups?`$filter=$filter&`$select=id,displayName,description,securityEnabled,mailEnabled,groupTypes" -All
    $groups = @($list | Where-Object { $_ -is [System.Collections.IDictionary] })
    if ($groups.Count -eq 0) {
        return $null
    }
    if ($groups.Count -gt 1) {
        throw "There are $($groups.Count) groups named '$Name' in Entra ID, so the deployment can't tell which one to use. Give the group a name that no other group has."
    }

    $group = $groups[0]
    if ($group['securityEnabled'] -ne $true -or @($group['groupTypes']) -contains 'Unified') {
        throw "The group '$Name' in Entra ID isn't a security group. Use a security group, or give the configuration's group a name that no other group has."
    }
    return $group
}
