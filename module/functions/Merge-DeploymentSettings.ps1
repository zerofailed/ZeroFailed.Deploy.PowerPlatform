# <copyright file="Merge-DeploymentSettings.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Merge-DeploymentSettings {
    <#
    .SYNOPSIS
        Fills in a solution's deployment settings template with the values for one environment.
    .DESCRIPTION
        A deployment settings file gives the values of a solution's environment variables and connection references, for the solution import. ZeroFailed.Build.PowerPlatform creates a template for each solution, with 'pac solution create-settings'. The template lists every environment variable and connection reference in the solution, usually with empty values.

        The function writes a copy of the template to -OutputPath, with the values from -EnvironmentVariables and -ConnectionReferences. It matches names without regard to case, and writes them as the template has them. A connection reference keeps the connector ID from the template.

        The copy lists only the items that have a value, from the parameters or from the template. The import leaves the other items as they are in the environment. The function throws when a parameter names an item that isn't in the template, so that a mistyped name doesn't go unnoticed.

        Returns an object with these properties:

        - Path: the full path of the file it wrote.
        - EnvironmentVariables and ConnectionReferences: the names of the items with a value.
        - MissingEnvironmentVariables and MissingConnectionReferences: the names of the items without a value.
    .PARAMETER TemplatePath
        The path of the deployment settings template.
    .PARAMETER EnvironmentVariables
        The values of environment variables, keyed by schema name. Each value must be text, and not blank.
    .PARAMETER ConnectionReferences
        The connection IDs for connection references, keyed by logical name. Each value must be text, and not blank.
    .PARAMETER OutputPath
        The path of the deployment settings file to write. The function creates its folder if it doesn't exist, and replaces an existing file.
    .EXAMPLE
        ```powershell
        $values = @{
            TemplatePath = './_packages/powerplatform/Contoso/deploymentSettings.template.json'
            EnvironmentVariables = @{ contoso_ApiUrl = 'https://api.example.com' }
            ConnectionReferences = @{ contoso_dataverse = '00000000000000000000000000000000' }
            OutputPath = './contoso.test.json'
        }
        Merge-DeploymentSettings @values
        ```

        Writes the deployment settings for the solution 'Contoso' in one environment, with a value for one environment variable and one connection reference.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [string] $TemplatePath,

        [Parameter()]
        [System.Collections.IDictionary] $EnvironmentVariables = @{},

        [Parameter()]
        [System.Collections.IDictionary] $ConnectionReferences = @{},

        [Parameter(Mandatory)]
        [string] $OutputPath
    )

    if (!(Test-Path -LiteralPath $TemplatePath -PathType Leaf)) {
        throw "The deployment settings template '$TemplatePath' doesn't exist."
    }
    # Resolve '~' and PowerShell drives, which .NET's file methods don't understand
    $OutputPath = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    if (Test-Path -LiteralPath $OutputPath -PathType Container) {
        throw "The output path '$OutputPath' is a folder. It must be the path of the file to write."
    }

    try {
        $template = Get-Content -LiteralPath $TemplatePath -Raw | ConvertFrom-Json -AsHashtable
    }
    catch {
        throw "The deployment settings template '$TemplatePath' isn't valid JSON. $($_.Exception.Message)"
    }

    $notATemplate = "The file '$TemplatePath' isn't a deployment settings template. It must be an object with lists called 'EnvironmentVariables' and 'ConnectionReferences', as 'pac solution create-settings' writes."
    if ($template -isnot [System.Collections.IDictionary]) { throw $notATemplate }

    # Reads one of the template's lists, and returns its items in order, with their names and values
    $readList = {
        param ([string] $ListName, [string] $NameKey, [string] $ValueKey)
        $list = $template[$ListName]
        if ($null -eq $list) { return }
        if ($list -isnot [System.Collections.IList]) { throw $notATemplate }
        $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($item in $list) {
            if ($item -isnot [System.Collections.IDictionary] -or $item[$NameKey] -isnot [string] -or !$item[$NameKey]) {
                throw "The deployment settings template '$TemplatePath' has an item in '$ListName' without a '$NameKey'."
            }
            if (!$seen.Add($item[$NameKey])) {
                throw "The deployment settings template '$TemplatePath' lists '$($item[$NameKey])' in '$ListName' more than once."
            }
            [pscustomobject]@{ Name = $item[$NameKey]; Item = $item; Value = $item[$ValueKey] }
        }
    }

    # Matches the given values to the template's items, and returns the items with their new values
    $mergeList = {
        param ($Items, [System.Collections.IDictionary] $Values, [string] $ParameterName, [string] $ListName, [string] $ValueKey)
        $byName = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($key in $Values.Keys) {
            if ($byName.ContainsKey("$key")) {
                throw "-$ParameterName names '$key' more than once, in different cases."
            }
            $value = $Values[$key]
            if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)) {
                throw "-$ParameterName gives '$key' a value that isn't text, or is blank. Each value must be text."
            }
            $byName["$key"] = $value
        }

        $templateNames = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Items | ForEach-Object Name), [StringComparer]::OrdinalIgnoreCase)
        $unknown = @($byName.Keys | Where-Object { !$templateNames.Contains($_) } | Sort-Object)
        if ($unknown) {
            $known = $templateNames.Count ? "It lists: $(@($Items | ForEach-Object Name) -join ', ')." : "It lists none."
            # The error ID and target let a caller describe the names in its own terms
            $message = "-$ParameterName names $($unknown | ForEach-Object { "'$_'" } | Join-String -Separator ', '), but the deployment settings template '$TemplatePath' doesn't list them in '$ListName'. $known"
            $target = [pscustomobject]@{ ParameterName = $ParameterName; Names = [string[]] $unknown; Known = $known }
            throw [System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new($message), 'UnknownDeploymentSettingsName', 'InvalidArgument', $target)
        }

        foreach ($item in $Items) {
            $value = $byName.ContainsKey($item.Name) ? $byName[$item.Name] : $item.Value
            $merged = [ordered]@{}
            foreach ($key in $item.Item.Keys) { $merged[$key] = $item.Item[$key] }
            $merged[$ValueKey] = $value
            [pscustomobject]@{ Name = $item.Name; Item = $merged; HasValue = ($value -is [string] -and $value -ne '') }
        }
    }

    $variables = @(& $mergeList @(& $readList EnvironmentVariables SchemaName Value) $EnvironmentVariables EnvironmentVariables EnvironmentVariables Value)
    $references = @(& $mergeList @(& $readList ConnectionReferences LogicalName ConnectionId) $ConnectionReferences ConnectionReferences ConnectionReferences ConnectionId)

    $settings = [ordered]@{
        EnvironmentVariables = @($variables | Where-Object HasValue | ForEach-Object Item)
        ConnectionReferences = @($references | Where-Object HasValue | ForEach-Object Item)
    }

    $outputFolder = Split-Path $OutputPath -Parent
    if ($outputFolder -and !(Test-Path -LiteralPath $outputFolder)) {
        New-Item -ItemType Directory -Path $outputFolder -Force | Out-Null
    }
    [IO.File]::WriteAllText($OutputPath, ($settings | ConvertTo-Json -Depth 5) + "`n", [Text.UTF8Encoding]::new($false))

    return [pscustomobject]@{
        Path = $OutputPath
        EnvironmentVariables = [string[]] @($variables | Where-Object HasValue | ForEach-Object Name)
        ConnectionReferences = [string[]] @($references | Where-Object HasValue | ForEach-Object Name)
        MissingEnvironmentVariables = [string[]] @($variables | Where-Object { !$_.HasValue } | ForEach-Object Name)
        MissingConnectionReferences = [string[]] @($references | Where-Object { !$_.HasValue } | ForEach-Object Name)
    }
}
