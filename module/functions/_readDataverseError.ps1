# <copyright file="_readDataverseError.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _readDataverseError {
    <#
    .SYNOPSIS
        Reads the error code and message from the body of a Dataverse Web API response that failed.
    .DESCRIPTION
        Dataverse returns errors as JSON, such as '{"error":{"code":"0x80040217","message":"..."}}'. The function returns a hashtable with:

        - Code: the error code, or $null.
        - Message: the message followed by the code, such as 'account With Id = 1 Does Not Exist (code 0x80040217)'.

        A body that isn't a Dataverse error, such as an HTML page from a gateway, becomes the Message, shortened to its first 500 characters. An empty body gives an empty Message.
    .PARAMETER Content
        The response body.
    .EXAMPLE
        _readDataverseError -Content '{"error":{"code":"0x80040217","message":"Does Not Exist"}}'

        Returns @{ Code = '0x80040217'; Message = 'Does Not Exist (code 0x80040217)' }.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter()]
        [AllowEmptyString()]
        [AllowNull()]
        [string] $Content
    )

    $dataverseError = $null
    try {
        $dataverseError = (_convertFromDataverseJson $Content).error
    }
    catch {
        # The body isn't JSON
    }

    if ($dataverseError.message) {
        $code = $dataverseError.code ? "$($dataverseError.code)" : $null
        $message = $code ? "$($dataverseError.message) (code $code)" : "$($dataverseError.message)"
        return @{ Code = $code; Message = $message }
    }

    $message = "$Content".Trim()
    if ($message.Length -gt 500) {
        $message = "$($message.Substring(0, 500))..."
    }
    @{ Code = $dataverseError.code ? "$($dataverseError.code)" : $null; Message = $message }
}
