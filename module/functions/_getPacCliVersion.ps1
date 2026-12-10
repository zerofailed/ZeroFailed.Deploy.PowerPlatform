# <copyright file="_getPacCliVersion.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPacCliVersion {
    <#
    .SYNOPSIS
        Gets the version of the installed Power Platform CLI ('pac').
    .DESCRIPTION
        Runs 'pac help' and reads the version from the 'Version:' line of its output, ignoring any
        build metadata (such as '+gf5bc887') and runtime details after the version number.
    .EXAMPLE
        _getPacCliVersion

        Returns the version as a [version], for example 2.16.1.
    #>
    [CmdletBinding()]
    [OutputType([version])]
    param ()

    $versionPattern = '^\s*Version:\s*(?<version>\d+\.\d+\.\d+(\.\d+)?)'
    $output = @(_invokePac help -PassThru)
    $versionLine = $output | Where-Object { $_ -match $versionPattern } | Select-Object -First 1
    if (!$versionLine) {
        throw "The output of 'pac help' has no version number:$([Environment]::NewLine)$($output -join [Environment]::NewLine)"
    }

    $null = $versionLine -match $versionPattern
    return [version]$Matches.version
}
