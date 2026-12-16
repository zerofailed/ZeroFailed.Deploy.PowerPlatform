# <copyright file="_findDataverseOwnerId.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _findDataverseOwnerId {
    <#
    .SYNOPSIS
        Finds the ID of a user or team that can own records in a Dataverse environment, from the user's sign-in name, the client ID of an application user's application, or the team's name.
    .DESCRIPTION
        The IDs of users and teams differ in each environment, and change when an environment is created again, so the configuration names them instead.

        For a user, a value that is a GUID is the client ID of an application user's Entra ID application. Any other value is a user's sign-in name, which Dataverse keeps in 'domainname'. The user must be enabled, because Dataverse can't give records to a disabled user.

        For a team, the value is the team's name. Access teams don't count, because they can't own records.

        The function throws an error when the environment has no such user or team, or more than one, or when the user is disabled.

        Returns the ID ('systemuserid' or 'teamid'), in lowercase.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL.
    .PARAMETER User
        The user's sign-in name, such as 'restore@contoso.com', or the client ID of an application user's application.
    .PARAMETER Team
        The team's name, such as 'Contoso makers'.
    .PARAMETER Setting
        The setting that names the owner, such as 'dataRestore.defaultOwner', for the messages.
    .PARAMETER Place
        The environment, as the messages name it, such as "the environment 'contoso-test'".
    .EXAMPLE
        _findDataverseOwnerId -EnvironmentUrl $url -User 'restore@contoso.com' -Setting 'dataRestore.defaultOwner' -Place "the environment 'contoso-test'"

        Returns the ID of the user who signs in as 'restore@contoso.com'.
    #>
    [CmdletBinding(DefaultParameterSetName = 'User')]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory, ParameterSetName = 'User')]
        [string] $User,

        [Parameter(Mandatory, ParameterSetName = 'Team')]
        [string] $Team,

        [Parameter(Mandatory)]
        [string] $Setting,

        [Parameter(Mandatory)]
        [string] $Place
    )

    # A parameter alias, so that characters such as '+' and '&' in a name reach Dataverse unchanged
    $alias = { param ($text) "@p1&@p1=$([uri]::EscapeDataString("'$($text.Replace("'", "''"))'"))" }
    if ($PSCmdlet.ParameterSetName -eq 'Team') {
        $Team = $Team.Trim()
        $path = "teams?`$select=teamid&`$filter=name eq $(& $alias $Team) and teamtype ne 1"
        $who = "the team '$Team'"
        $idName = 'teamid'
    }
    else {
        $User = $User.Trim()
        if ($User -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z') {
            $path = "systemusers?`$select=systemuserid,isdisabled&`$filter=applicationid eq $User"
            $who = "an application user for the application '$User'"
        }
        else {
            $path = "systemusers?`$select=systemuserid,isdisabled&`$filter=domainname eq $(& $alias $User)"
            $who = "a user with the sign-in name '$User'"
        }
        $idName = 'systemuserid'
    }

    $list = _invokeDataverseWebApi -EnvironmentUrl $EnvironmentUrl -Method GET -Path $path -All
    $found = @($list | Where-Object { $_ -is [System.Collections.IDictionary] })
    if ($found.Count -eq 0) {
        $kind = $PSCmdlet.ParameterSetName -eq 'Team' ? 'team that can own records' : 'user'
        throw "'$Setting' names $who, but there's no such $kind in $Place."
    }
    if ($found.Count -gt 1) {
        throw "'$Setting' names $who, but $Place has $($found.Count) of them, so the deployment can't tell which one to use."
    }
    if ($found[0]['isdisabled'] -eq $true) {
        throw "'$Setting' names $who, but the user is disabled in $Place, so Dataverse can't give records to it."
    }
    "$($found[0][$idName])".ToLowerInvariant()
}
