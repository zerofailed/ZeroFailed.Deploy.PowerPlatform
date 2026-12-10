# <copyright file="_convertJsonElement.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _convertJsonElement {
    <#
    .SYNOPSIS
        Converts one System.Text.Json element to a PowerShell value, for _convertFromDataverseJson.
    .DESCRIPTION
        See _convertFromDataverseJson for the types that it returns.
    .PARAMETER Element
        The element to convert.
    .EXAMPLE
        _convertJsonElement $document.RootElement

        Returns the converted root of the document.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, Position = 0)]
        [System.Text.Json.JsonElement] $Element
    )

    switch ($Element.ValueKind) {
        'Object' {
            $result = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
            foreach ($property in $Element.EnumerateObject()) {
                $result[$property.Name] = _convertJsonElement $property.Value
            }
            return , $result
        }
        'Array' {
            $items = [System.Collections.Generic.List[object]]::new()
            foreach ($item in $Element.EnumerateArray()) {
                $items.Add((_convertJsonElement $item))
            }
            return , $items.ToArray()
        }
        'String' { return $Element.GetString() }
        'Number' {
            [long] $long = 0
            if ($Element.TryGetInt64([ref] $long)) { return $long }
            [decimal] $decimal = 0
            if ($Element.TryGetDecimal([ref] $decimal)) { return $decimal }
            return $Element.GetDouble()
        }
        'True' { return $true }
        'False' { return $false }
        default { return $null }
    }
}
