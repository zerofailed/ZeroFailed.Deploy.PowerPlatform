# <copyright file="_isConfigNumber.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _isConfigNumber {
    <#
    .SYNOPSIS
        Tests whether a configuration value is a number of any type, such as [int], [long], [double] or [decimal].
    .DESCRIPTION
        Returns $false for text, even text that holds digits, and for Booleans and characters, which .NET can convert to numbers.
    .PARAMETER Value
        The value to test.
    .EXAMPLE
        _isConfigNumber ([byte] 1)

        Returns $true.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [AllowNull()]
        [object] $Value
    )

    $Value -is [byte] -or $Value -is [sbyte] -or $Value -is [short] -or $Value -is [ushort] -or
        $Value -is [int] -or $Value -is [uint] -or $Value -is [long] -or $Value -is [ulong] -or
        $Value -is [float] -or $Value -is [double] -or $Value -is [decimal]
}
