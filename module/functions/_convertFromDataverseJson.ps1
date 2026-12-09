# <copyright file="_convertFromDataverseJson.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _convertFromDataverseJson {
    <#
    .SYNOPSIS
        Reads JSON from the Dataverse Web API without changing any value.
    .DESCRIPTION
        ConvertFrom-Json isn't safe for Dataverse data, for two reasons. It turns text that looks like a date into a DateTime, so a text column or a date column could come back in another form or time zone. And it throws when an object has two names that differ only in case, which Dataverse can return.

        This function uses System.Text.Json instead, and returns:

        - an object as a Dictionary[string, object] whose names are case-sensitive, as in OData. PowerShell reads its entries as properties, such as $result.value;
        - an array as an object[];
        - text as a string, always, including dates;
        - a whole number as an [long] when it fits, and any other number as a [decimal] when it fits, otherwise as a [double], so that currency and decimal columns keep their precision;
        - true and false as Booleans, and null as $null.
    .PARAMETER Json
        The JSON text.
    .EXAMPLE
        (_convertFromDataverseJson '{"modifiedon":"2026-12-09T10:00:00Z"}').modifiedon

        Returns the string '2026-12-09T10:00:00Z', not a DateTime.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory, Position = 0)]
        [string] $Json
    )

    $document = [System.Text.Json.JsonDocument]::Parse($Json)
    try {
        # The comma stops PowerShell from unrolling an array
        , (_convertJsonElement $document.RootElement)
    }
    finally {
        $document.Dispose()
    }
}
