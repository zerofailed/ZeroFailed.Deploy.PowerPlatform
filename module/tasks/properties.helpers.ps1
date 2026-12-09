# <copyright file="properties.helpers.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

# ZeroFailed loads an extension's task files before its functions, so the properties files can't use the functions in 'functions/'.
# Each properties file that needs these helpers loads this file.

function _getBooleanProperty {
    <#
    .SYNOPSIS
        Reads a true or false property, from a variable, an environment variable or a default.
    .DESCRIPTION
        Reads the property with the InvokeBuild 'property' command, then converts the value. A value of $true or $false stays as it is. A number is true unless it's 0. A string can be 'true', '1', 'yes' or 'on', or 'false', '0', 'no' or 'off', in any case. An empty or blank string gives the default, because some CI systems set a variable to an empty string when it has no value.

        Any other value throws an error that names the property, so that a typing mistake can't change the deployment without notice.
    .PARAMETER Name
        The name of the property, which is also the name of its environment variable.
    .PARAMETER Default
        The value to use when neither a variable nor an environment variable sets the property.
    .EXAMPLE
        $SkipValidatePowerPlatformConfig = _getBooleanProperty ZF_DEPLOY_PP_SKIP_VALIDATE_CONFIG $false

        Gives $true when ZF_DEPLOY_PP_SKIP_VALIDATE_CONFIG is '1', and $false when it isn't set.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory, Position = 0)]
        [string] $Name,

        [Parameter(Mandatory, Position = 1)]
        [bool] $Default
    )

    $value = property $Name $Default
    if ($value -is [bool]) {
        return $value
    }
    # A number from a build script: any value but 0 is true, as with [Convert]::ToBoolean
    if ($value -is [int] -or $value -is [long] -or $value -is [double] -or $value -is [decimal]) {
        return [Convert]::ToBoolean($value)
    }

    $text = "$value".Trim()
    if (!$text) { return $Default }
    if ($text -in 'true', '1', 'yes', 'on') { return $true }
    if ($text -in 'false', '0', 'no', 'off') { return $false }
    throw "The property '$Name' is '$value'. It must be true or false, 1 or 0, yes or no, or on or off."
}
