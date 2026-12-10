# <copyright file="_invokePac.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _invokePac {
    <#
    .SYNOPSIS
        Runs a Power Platform CLI ('pac') command.
    .DESCRIPTION
        Every 'pac' command in this extension runs through this function, so that tests can mock it.

        By default, the function writes the output of 'pac' to the host as the command runs, so that the
        output shows in the deployment log. With -PassThru, the function returns the output as lines of text
        instead, for the caller to parse.

        If 'pac' exits with a non-zero exit code, the function throws an error. The error includes the
        'Error:' lines from the output, or the last 10 lines when there are none.

        The function logs the command line on the verbose stream. It masks the values of secret
        arguments, such as '--clientSecret', in that command line.
    .PARAMETER Arguments
        The arguments to pass to 'pac', for example @('solution', 'pack', '--zipfile', 'out.zip').
    .PARAMETER PassThru
        Return the output as an array of strings, instead of writing it to the host.
    .PARAMETER PacCommand
        The command to run. Defaults to 'pac', found on the PATH.
    .EXAMPLE
        _invokePac solution, pack, --zipfile, ./out/MySolution.zip, --folder, ./src/MySolution

        Packs a solution, writing the output of 'pac' to the deployment log.
    .EXAMPLE
        $lines = _invokePac help -PassThru

        Returns the output of 'pac help', which includes the CLI's version.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [string[]] $Arguments,

        [Parameter()]
        [switch] $PassThru,

        [Parameter()]
        [string] $PacCommand = 'pac'
    )

    if (!(Get-Command $PacCommand -ErrorAction Ignore)) {
        throw "The Power Platform CLI ('$PacCommand') isn't installed, or isn't on the PATH. The 'ensurePacCli' task installs it."
    }

    # Mask the values of secret arguments in the logged command line. Only 'pac auth' uses '-p' for a password.
    $secretArguments = @('--clientSecret', '-cs', '--password', '--certificatePassword', '-cp')
    if ($Arguments[0] -eq 'auth') { $secretArguments += '-p' }
    $loggedArguments = for ($i = 0; $i -lt $Arguments.Count; $i++) {
        if ($i -gt 0 -and $Arguments[$i - 1] -in $secretArguments) { '***' } else { $Arguments[$i] }
    }
    Write-Verbose "Running: $PacCommand $($loggedArguments -join ' ')"

    $output = [System.Collections.Generic.List[string]]::new()
    & $PacCommand @Arguments 2>&1 | ForEach-Object {
        $line = "$_"
        $output.Add($line)
        if (!$PassThru) { Write-Host $line }
    }
    $exitCode = $LASTEXITCODE

    if ($exitCode -ne 0) {
        $errorLines = @($output | Where-Object { $_ -match '^\s*Error:' })
        $detail = ($errorLines.Count -gt 0 ? $errorLines : ($output | Select-Object -Last 10)) -join [Environment]::NewLine
        $command = ($Arguments | Where-Object { $_ -notlike '-*' } | Select-Object -First 2) -join ' '
        throw "'$PacCommand $command' failed with exit code $($exitCode):$([Environment]::NewLine)$detail"
    }

    if ($PassThru) {
        return $output.ToArray()
    }
}
