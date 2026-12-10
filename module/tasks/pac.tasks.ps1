# <copyright file="pac.tasks.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

. $PSScriptRoot/pac.properties.ps1

# Synopsis: Checks that the Power Platform CLI ('pac') is installed and at the minimum version, installing it as a .NET global tool when it's missing. It doesn't run in a stage of its own. 'connectPowerPlatform' lists it as a dependency, so a deployment that doesn't use 'pac' doesn't install it.
task ensurePacCli -If { !$SkipEnsurePacCli } {

    if (!(Get-Command pac -ErrorAction Ignore)) {
        # Deployment agents often have no .NET SDK, and the error from a missing 'dotnet' doesn't mention 'pac'
        if (!(Get-Command dotnet -ErrorAction Ignore)) {
            throw "The Power Platform CLI ('pac') isn't on the PATH, and the deployment can't install it, because the .NET SDK ('dotnet') isn't installed. Install the .NET SDK or 'pac' on the agent, or put 'pac' on the PATH."
        }
        Write-Build White "The Power Platform CLI isn't on the PATH. Checking for the .NET global tool, and installing it if it's missing ($($PacCliVersion ? "version $PacCliVersion" : 'latest version'))."
        $installArgs = @{ Name = 'Microsoft.PowerApps.CLI.Tool'; Global = $true }
        if ($PacCliVersion) { $installArgs.Version = $PacCliVersion }
        Install-DotNetTool @installArgs
    }

    # Compare versions with four parts each, because .NET counts 2.16.1 as older than 2.16.1.0
    $toFourParts = { param ([version] $Version) [version]::new($Version.Major, $Version.Minor, [math]::Max($Version.Build, 0), [math]::Max($Version.Revision, 0)) }

    $installedVersion = _getPacCliVersion
    $pinnedVersion = $null
    if ($PacCliVersion -and [version]::TryParse($PacCliVersion, [ref]$pinnedVersion) -and (& $toFourParts $installedVersion) -ne (& $toFourParts $pinnedVersion)) {
        Write-Warning "The Power Platform CLI is version $installedVersion, but 'PacCliVersion' is $PacCliVersion. The deployment installs 'PacCliVersion' only when 'pac' is missing, so it uses the installed version."
    }
    if ((& $toFourParts $installedVersion) -lt (& $toFourParts ([version]$PacCliMinimumVersion))) {
        throw "The Power Platform CLI is version $installedVersion, but the deployment needs $PacCliMinimumVersion or later. To update it, run 'dotnet tool update --global Microsoft.PowerApps.CLI.Tool'."
    }

    Write-Build Green "Using the Power Platform CLI, version $installedVersion"
}
