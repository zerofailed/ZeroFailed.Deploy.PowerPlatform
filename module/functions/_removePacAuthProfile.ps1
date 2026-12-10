# <copyright file="_removePacAuthProfile.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _removePacAuthProfile {
    <#
    .SYNOPSIS
        Deletes a named 'pac' authentication profile, if it exists.
    .DESCRIPTION
        Runs 'pac auth delete --name <Name>'. Does nothing when the profile doesn't exist. Throws for any other error from 'pac'. The command changes the local profile store only, and doesn't contact a tenant.
    .PARAMETER Name
        The name of the profile.
    .EXAMPLE
        _removePacAuthProfile -Name zf-deploy

        Deletes the profile 'zf-deploy' when it exists.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string] $Name
    )

    try {
        _invokePac auth, delete, --name, $Name -PassThru | Out-Null
    }
    catch {
        if ($_.Exception.Message -notmatch 'AuthProfileNameDoesNotExist') { throw }
    }
}
