# <copyright file="_describeConfigValue.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _describeConfigValue {
    <#
    .SYNOPSIS
        Describes a configuration value in words, for an error message.
    .DESCRIPTION
        Returns a short description of the value and its type, such as "the text 'abc'" or "a hashtable". It doesn't list the contents of a hashtable or a list, which could be long.
    .PARAMETER Value
        The value to describe.
    .EXAMPLE
        _describeConfigValue 42

        Returns 'the number 42'.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [AllowNull()]
        [object] $Value
    )

    if ($null -eq $Value) { return 'empty' }
    if ($Value -is [string]) { return "the text '$Value'" }
    if ($Value -is [bool]) { return "`$$($Value.ToString().ToLowerInvariant())" }
    if ($Value -is [System.Collections.IDictionary]) { return 'a hashtable' }
    if ($Value -is [System.Collections.IEnumerable]) { return 'a list' }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal] -or $Value -is [short] -or $Value -is [byte] -or $Value -is [float]) {
        return "the number $([string]::Format([cultureinfo]::InvariantCulture, '{0}', $Value))"
    }
    return "a value of type $($Value.GetType().Name)"
}
