# <copyright file="_testConfigValue.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _testConfigValue {
    <#
    .SYNOPSIS
        Checks one value from the deployment configuration against its schema, and returns the value in its normal form.
    .DESCRIPTION
        Adds a message to the Errors list for each problem, rather than stopping at the first one, so that the caller can report every problem at once. The function returns the value in its normal form, which later tasks can rely on:

        - A Boolean is $true or $false, even when the configuration gives text from an environment variable, such as 'true', '1', 'yes' or 'on'.
        - An Integer is an [int], even when the configuration gives digits as text.
        - A String with AllowedValues has the spelling from the schema, whatever its case in the configuration.
        - An Object is a hashtable whose keys have the spelling from the schema. Settings that the configuration leaves out get their Default, or $null.

        A missing value is $null, an empty string or a string of spaces. The function adds an error for a missing value only when the schema says it's Required. Otherwise it returns the Default, or $null.

        A schema is a hashtable with these keys:

        - Type: 'String', 'Integer', 'Boolean', 'Object' or 'Array'. Required.
        - Required: when $true, a missing value is an error.
        - Default: the value to return when the value is missing and isn't Required.
        - AllowedValues: for a String, the values it can have. The comparison ignores case. A String with AllowedValues doesn't use MaxLength or Pattern.
        - Pattern and PatternDescription: for a String, a case-sensitive regular expression that the whole value must match, and a description of it for the error message.
        - MaxLength: for a String, the most characters it can have.
        - Minimum and Maximum: for an Integer, the smallest and largest values it can have.
        - Properties: for an Object, a hashtable of the schemas of its settings. A setting that isn't in Properties is an error, because it's probably a typing mistake.
        - Rules: for an Object or an Array, scriptblocks that check settings together, such as names that must be unique in a list. Each one receives the Object or the list of items in its normal form, and returns a message for each problem. They run once each setting or item has a valid value, so that they never see a value that isn't in its normal form. An unknown setting doesn't stop the rules of an Object.
        - Items: for an Array, the schema of each item.
    .PARAMETER Value
        The value to check.
    .PARAMETER Schema
        The schema of the value.
    .PARAMETER Path
        The path of the value in the configuration, such as 'ppEnvironment.type', for the error messages.
    .PARAMETER Errors
        The list to add the error messages to.
    .EXAMPLE
        $errors = [System.Collections.Generic.List[string]]::new()
        _testConfigValue -Value 'yes' -Schema @{ Type = 'Boolean' } -Path 'ppEnvironment.isProduction' -Errors $errors

        Returns $true, and adds no errors.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [AllowNull()]
        [object] $Value,

        [Parameter(Mandatory)]
        [hashtable] $Schema,

        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[string]] $Errors
    )

    if ($null -eq $Value -or ($Value -is [string] -and [string]::IsNullOrWhiteSpace($Value))) {
        if ($Schema.Required) {
            $Errors.Add("'$Path' is required.")
            return $null
        }
        if ($Schema.Type -eq 'Array' -and $null -ne $Schema.Default) {
            # The comma stops PowerShell from unrolling the list, so that an empty or one-item list stays a list
            return , @($Schema.Default)
        }
        return $Schema.Default
    }

    switch ($Schema.Type) {
        'String' {
            if ($Value -isnot [string]) {
                $Errors.Add("'$Path' must be text, but it's $(_describeConfigValue $Value).")
                return $null
            }
            # Spaces and line breaks at either end are never part of a setting. They can come from an environment variable.
            $Value = $Value.Trim()
            if ($Schema.AllowedValues) {
                $match = $Schema.AllowedValues | Where-Object { $_ -eq $Value } | Select-Object -First 1
                if ($null -eq $match) {
                    $Errors.Add("'$Path' is '$Value'. It must be one of: $($Schema.AllowedValues -join ', ').")
                    return $null
                }
                return $match
            }
            if ($null -ne $Schema.MaxLength -and $Value.Length -gt $Schema.MaxLength) {
                $Errors.Add("'$Path' has $($Value.Length) characters. It can have at most $($Schema.MaxLength).")
                return $null
            }
            if ($Schema.Pattern -and $Value -cnotmatch "^(?:$($Schema.Pattern))$") {
                $Errors.Add("'$Path' is '$Value'. It must be $($Schema.PatternDescription).")
                return $null
            }
            return $Value
        }

        'Integer' {
            [decimal] $number = 0
            if ($Value -is [string]) {
                $isNumber = [decimal]::TryParse($Value.Trim(), [System.Globalization.NumberStyles]::AllowLeadingSign, [cultureinfo]::InvariantCulture, [ref] $number)
            }
            else {
                # Any number type, such as [int], [long] or [double], as long as the value is whole
                $isNumber = (_isConfigNumber $Value) -and
                            [decimal]::TryParse([string]::Format([cultureinfo]::InvariantCulture, '{0}', $Value), [System.Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref] $number)
            }
            if (!$isNumber -or $number -ne [decimal]::Truncate($number)) {
                $Errors.Add("'$Path' must be a whole number, but it's $(_describeConfigValue $Value).")
                return $null
            }
            if (($null -ne $Schema.Minimum -and $number -lt $Schema.Minimum) -or
                ($null -ne $Schema.Maximum -and $number -gt $Schema.Maximum) -or
                $number -lt [int]::MinValue -or $number -gt [int]::MaxValue) {
                $minimum = $Schema.Minimum ?? [int]::MinValue
                $maximum = $Schema.Maximum ?? [int]::MaxValue
                $Errors.Add("'$Path' is $number. It must be from $minimum to $maximum.")
                return $null
            }
            return [int] $number
        }

        'Boolean' {
            if ($Value -is [bool]) { return $Value }
            if ((_isConfigNumber $Value) -and $Value -in 0, 1) { return [bool] $Value }
            if ($Value -is [string]) {
                $text = $Value.Trim()
                if ($text -in 'true', '1', 'yes', 'on') { return $true }
                if ($text -in 'false', '0', 'no', 'off') { return $false }
            }
            $Errors.Add("'$Path' is $(_describeConfigValue $Value). It must be true or false, 1 or 0, yes or no, or on or off.")
            return $null
        }

        'Object' {
            if ($Value -isnot [System.Collections.IDictionary]) {
                $Errors.Add("'$Path' must be a hashtable, such as @{ ... }, but it's $(_describeConfigValue $Value).")
                return $null
            }

            $properties = $Schema.Properties ?? @{}
            # Sort the names, so that the order of the messages and settings doesn't depend on the hashtable
            $knownNames = @($properties.Keys | Sort-Object)
            foreach ($key in @($Value.Keys | Sort-Object)) {
                if ($knownNames -notcontains $key) {
                    $Errors.Add("'$Path.$key' isn't a known setting. The known settings are: $($knownNames -join ', ').")
                }
            }

            # Count the errors from here, so that an unknown name doesn't stop the rules from running
            $errorCount = $Errors.Count
            $result = @{}
            foreach ($name in $knownNames) {
                $key = @($Value.Keys) | Where-Object { $_ -eq $name } | Select-Object -First 1
                $item = $null -ne $key ? $Value[$key] : $null
                $result[$name] = _testConfigValue -Value $item -Schema $properties[$name] -Path "$Path.$name" -Errors $Errors
            }

            if ($Errors.Count -eq $errorCount) {
                foreach ($rule in @($Schema.Rules)) {
                    if ($rule) {
                        foreach ($message in @(& $rule $result)) {
                            if ($message) { $Errors.Add($message) }
                        }
                    }
                }
            }
            return $result
        }

        'Array' {
            if (!$Schema.Items) {
                throw "The schema for '$Path' has the type 'Array', but no Items."
            }
            if ($Value -is [string] -or $Value -is [System.Collections.IDictionary] -or $Value -isnot [System.Collections.IEnumerable]) {
                $Errors.Add("'$Path' must be a list, such as @( ... ), but it's $(_describeConfigValue $Value).")
                return $null
            }
            $errorCount = $Errors.Count
            $index = 0
            $items = foreach ($item in $Value) {
                _testConfigValue -Value $item -Schema $Schema.Items -Path "$Path[$index]" -Errors $Errors
                $index++
            }
            $items = @($items)
            if ($Errors.Count -eq $errorCount) {
                foreach ($rule in @($Schema.Rules)) {
                    if ($rule) {
                        foreach ($message in @(& $rule $items)) {
                            if ($message) { $Errors.Add($message) }
                        }
                    }
                }
            }
            # The comma stops PowerShell from unrolling the list, so that an empty or one-item list stays a list
            return , $items
        }

        default {
            throw "The schema for '$Path' has the type '$($Schema.Type)'. It must be String, Integer, Boolean, Object or Array."
        }
    }
}
