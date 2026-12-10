# <copyright file="_getHttpRetryDelay.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getHttpRetryDelay {
    <#
    .SYNOPSIS
        Works out how many seconds to wait before retrying an HTTP request.
    .DESCRIPTION
        Uses the response's Retry-After header when it has one. The header can be a number of seconds or an HTTP date. Without the header, the delay doubles with each attempt: 2, 4, 8 seconds and so on.

        The delay is at least 1 second, and at most MaximumSeconds.
    .PARAMETER Headers
        The response headers. Each value can be a string or a list of strings, as Invoke-WebRequest returns them.
    .PARAMETER Attempt
        The number of the attempt that failed, starting at 1.
    .PARAMETER MaximumSeconds
        The longest delay to return.
    .EXAMPLE
        _getHttpRetryDelay -Headers @{ 'Retry-After' = @('30') } -Attempt 1 -MaximumSeconds 300

        Returns 30.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param (
        [Parameter()]
        [System.Collections.IDictionary] $Headers,

        [Parameter(Mandatory)]
        [int] $Attempt,

        [Parameter(Mandatory)]
        [int] $MaximumSeconds
    )

    $seconds = [math]::Pow(2, [math]::Min($Attempt, 30))

    $retryAfter = $null
    if ($Headers) {
        $key = @($Headers.Keys) | Where-Object { $_ -eq 'Retry-After' } | Select-Object -First 1
        if ($null -ne $key) {
            $retryAfter = "$(@($Headers[$key])[0])".Trim()
        }
    }

    if ($retryAfter) {
        [double] $number = 0
        [DateTimeOffset] $date = [DateTimeOffset]::MinValue
        if ([double]::TryParse($retryAfter, [System.Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref] $number) -and [double]::IsFinite($number)) {
            $seconds = $number
        }
        elseif ([DateTimeOffset]::TryParse($retryAfter, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref] $date)) {
            $seconds = ($date - [DateTimeOffset]::UtcNow).TotalSeconds
        }
    }

    [int] [math]::Ceiling([math]::Max([double] 1, [math]::Min([double] $seconds, [double] $MaximumSeconds)))
}
