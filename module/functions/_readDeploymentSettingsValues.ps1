# <copyright file="_readDeploymentSettingsValues.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _readDeploymentSettingsValues {
    <#
    .SYNOPSIS
        Reads an environment's deployment settings values file.
    .DESCRIPTION
        The file gives, for each solution, the values of its environment variables and connection references in one environment. It's a JSON object keyed by the solution's name in the build:

        ```json
        {
          "Contoso": {
            "environmentVariables": { "contoso_ApiUrl": "https://api.example.com" },
            "connectionReferences": { "contoso_dataverse": "<connection ID>" }
          }
        }
        ```

        Both 'environmentVariables' and 'connectionReferences' are optional. Each value must be text, and not blank. Names are matched without regard to case.

        Returns a hashtable keyed by solution name, without regard to case. Each value is a hashtable with the keys EnvironmentVariables and ConnectionReferences, each a hashtable of names and values. The function throws with a list of every problem in the file.
    .PARAMETER Path
        The path of the file.
    .EXAMPLE
        _readDeploymentSettingsValues -Path ./deploymentSettings/test.json

        Reads the values for the environment 'test'.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string] $Path
    )

    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "The deployment settings file '$Path' doesn't exist."
    }
    try {
        $content = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -AsHashtable
    }
    catch {
        throw "The deployment settings file '$Path' isn't valid JSON. $($_.Exception.Message)"
    }

    if ($content -isnot [System.Collections.IDictionary]) {
        throw "The deployment settings file '$Path' must hold a JSON object, with a property for each solution."
    }

    $errors = [System.Collections.Generic.List[string]]::new()
    $result = [hashtable]::new([StringComparer]::OrdinalIgnoreCase)
    $sections = [ordered]@{ environmentVariables = 'EnvironmentVariables'; connectionReferences = 'ConnectionReferences' }

    foreach ($solutionName in $content.Keys) {
        if ($result.ContainsKey($solutionName)) {
            $errors.Add("'$solutionName' appears more than once, in different cases.")
            continue
        }
        $solution = $content[$solutionName]
        $values = @{ EnvironmentVariables = [hashtable]::new([StringComparer]::OrdinalIgnoreCase); ConnectionReferences = [hashtable]::new([StringComparer]::OrdinalIgnoreCase) }
        $result[$solutionName] = $values
        if ($solution -isnot [System.Collections.IDictionary]) {
            $errors.Add("'$solutionName' must be an object, with 'environmentVariables' and 'connectionReferences'.")
            continue
        }

        $seenSections = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($sectionName in $solution.Keys) {
            $key = $sections.Keys | Where-Object { $_ -eq $sectionName }
            if (!$key) {
                $errors.Add("'$solutionName.$sectionName' isn't a known setting. A solution can have 'environmentVariables' and 'connectionReferences'.")
                continue
            }
            $target = $values[$sections[$key]]
            if (!$seenSections.Add($key)) {
                $errors.Add("'$solutionName.$sectionName' appears more than once, in different cases.")
                continue
            }
            $section = $solution[$sectionName]
            if ($section -isnot [System.Collections.IDictionary]) {
                $errors.Add("'$solutionName.$sectionName' must be an object, with a property for each name.")
                continue
            }
            foreach ($name in $section.Keys) {
                $value = $section[$name]
                if ($target.ContainsKey($name)) {
                    $errors.Add("'$solutionName.$sectionName.$name' appears more than once, in different cases.")
                }
                elseif ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)) {
                    $errors.Add("'$solutionName.$sectionName.$name' must be text, and not blank.")
                }
                else {
                    $target[$name] = $value
                }
            }
        }
    }

    if ($errors.Count -gt 0) {
        throw "The deployment settings file '$Path' has problems:`n$(($errors | ForEach-Object { "- $_" }) -join "`n")"
    }
    return $result
}
