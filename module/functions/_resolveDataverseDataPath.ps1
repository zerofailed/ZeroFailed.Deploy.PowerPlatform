# <copyright file="_resolveDataverseDataPath.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _resolveDataverseDataPath {
    <#
    .SYNOPSIS
        Turns the folder in a data task's property into a full path.
    .DESCRIPTION
        A relative path is relative to the deployment script's folder, as for the extension's other paths. A path that starts with '~' is relative to the home folder, and a path on a PowerShell drive, such as 'Temp:/exports', is on that drive.

        Returns the full path. The function throws an error when the property is empty.
    .PARAMETER Path
        The value of the property.
    .PARAMETER Property
        The property's name, such as 'PowerPlatformDataPath', for the message.
    .PARAMETER Root
        The deployment script's folder, from '$here'. When it's empty, the function uses the current folder.
    .EXAMPLE
        _resolveDataverseDataPath -Path '_data' -Property 'PowerPlatformDataPath' -Root $here

        Returns the '_data' folder in the deployment script's folder.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Path,

        [Parameter(Mandatory)]
        [string] $Property,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $Root
    )

    $Path = $Path.Trim()
    if (!$Path) {
        throw "'$Property' is empty. It must be the path of a folder."
    }
    $sessionPath = $PSCmdlet.SessionState.Path
    if (![IO.Path]::IsPathRooted($Path) -and !$sessionPath.IsPSAbsolute($Path, [ref] $null) -and $Path -ne '~' -and !$Path.StartsWith('~/') -and !$Path.StartsWith('~\')) {
        $Path = Join-Path ($Root ? $Root : (Get-Location).Path) $Path
    }
    # Resolves '~', '..' and PowerShell drives, as the export and restore functions do
    $sessionPath.GetUnresolvedProviderPathFromPSPath($Path)
}
