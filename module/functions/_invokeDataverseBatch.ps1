# <copyright file="_invokeDataverseBatch.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _invokeDataverseBatch {
    <#
    .SYNOPSIS
        Sends a list of changes to the Web API of a Dataverse environment in $batch requests, and returns the response to each change.
    .DESCRIPTION
        Splits the changes into batches of BatchSize, and sends each batch as one $batch request with one change set. Dataverse saves all the changes in a change set or none of them, so each batch either succeeds completely or saves nothing. The batches run in order, and the function stops at the first batch that fails. The batches before it stay saved.

        Each change is a hashtable with:

        - Method: POST, PATCH, PUT or DELETE. A change set can't hold a GET.
        - Path: the path after '/api/data/v9.2/', such as 'accounts(00000000-0000-0000-0000-000000000001)'.
        - Body: optional. Text is sent as it is. Any other value is turned into JSON.
        - Headers: optional. Headers for this change only, such as 'If-Match' or 'Prefer'.

        The function returns one hashtable for each change, in the same order, with StatusCode, Headers and Body. Body is the JSON response read with _convertFromDataverseJson, or $null when there is none. For a change that creates a record, the 'OData-EntityId' header holds the URL of the new record.

        Retries: each batch is sent through _sendDataverseRequest, so a 429 is always retried. A 429 for a change inside the batch is retried too, by sending the whole batch again: Dataverse rolled back the change set, so nothing in it was saved. A 502, 503 or 504 response, a dropped connection or a time-out is retried only when every change in the batch is a PUT or PATCH that is safe to run twice. A batch with a POST or a DELETE isn't retried after those, because a second run could create a record twice, or fail on a record that the first run deleted.

        Errors: when a change fails, Dataverse rolls back its change set, and the function throws an error with the status code and the error message from Dataverse. The error names the change by its number in the list, with its method and path, when Dataverse identifies it. Every error says which changes are saved: the earlier batches, and this batch when Dataverse saved it, or might have saved it, as after a time-out.
    .PARAMETER EnvironmentUrl
        The URL of the Dataverse environment, such as 'https://contoso-dev.crm.dynamics.com'.
    .PARAMETER Requests
        The changes to send. See the description for the keys of each one.
    .PARAMETER BatchSize
        The most changes in each $batch request. The default is 100. Dataverse accepts up to 1000.
    .PARAMETER MaxRetries
        The most times to retry a batch that Dataverse limited or couldn't handle. The default is 5.
    .PARAMETER MaxRetryDelaySeconds
        The longest time to wait before a retry. The default is 300 seconds.
    .PARAMETER TimeoutSeconds
        The longest time to wait for each batch. The default is 300 seconds.
    .EXAMPLE
        _invokeDataverseBatch -EnvironmentUrl $url -Requests @(
            @{ Method = 'PATCH'; Path = "accounts($id1)"; Body = @{ name = 'Contoso' } }
            @{ Method = 'PATCH'; Path = "accounts($id2)"; Body = @{ name = 'Fabrikam' } }
        )

        Creates or updates both accounts in one change set, and returns a response for each.
    #>
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param (
        [Parameter(Mandatory)]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.IDictionary[]] $Requests,

        [Parameter()]
        [ValidateRange(1, 1000)]
        [int] $BatchSize = 100,

        [Parameter()]
        [ValidateRange(0, 100)]
        [int] $MaxRetries = 5,

        [Parameter()]
        [ValidateRange(1, 3600)]
        [int] $MaxRetryDelaySeconds = 300,

        [Parameter()]
        [ValidateRange(1, 3600)]
        [int] $TimeoutSeconds = 300
    )

    $root = _getDataverseEnvironmentRoot -EnvironmentUrl $EnvironmentUrl

    for ($index = 0; $index -lt $Requests.Count; $index++) {
        $request = $Requests[$index]
        if ("$($request.Method)" -notin 'POST', 'PATCH', 'PUT', 'DELETE') {
            throw "Request $($index + 1) has the method '$($request.Method)'. A batch can only hold POST, PATCH, PUT and DELETE requests."
        }
        if ([string]::IsNullOrWhiteSpace($request.Path)) {
            throw "Request $($index + 1) has no path."
        }
    }

    $results = [System.Collections.Generic.List[hashtable]]::new()
    $batchCount = [math]::Ceiling($Requests.Count / $BatchSize)
    for ($start = 0; $start -lt $Requests.Count; $start += $BatchSize) {
        $end = [math]::Min($start + $BatchSize, $Requests.Count) - 1
        $batch = $Requests[$start..$end]
        $batchName = "batch $($start / $BatchSize + 1) of $batchCount"

        $safeToRepeat = $true
        foreach ($request in $batch) {
            if ($request.Method -notin 'PATCH', 'PUT' -or !(_testDataverseRequestRepeatable -Method $request.Method -Headers ($request.Headers ?? @{}))) {
                $safeToRepeat = $false
            }
        }

        $content = _newDataverseBatchContent -EnvironmentRoot $root -Requests $batch
        $uri = "$root/api/data/v9.2/`$batch"
        $range = "requests $($start + 1) to $($end + 1)"
        $saved = $start -eq 0 ? 'No earlier batch saved any changes.' : "The earlier batches saved requests 1 to $start."
        $savedWithThisBatch = "Dataverse saved requests 1 to $($end + 1), including this batch."
        $savedNone = "Dataverse saved none of the changes in this batch. $saved"
        $mightHaveSaved = "Dataverse might have saved the changes in this batch. $saved"
        # Joins the parts of an error message that aren't empty, leaving the text from Dataverse as it is
        $join = { ($args | Where-Object { $_ }) -join ' ' }

        $throttled = 0
        while ($true) {
            Write-Verbose "Dataverse Web API: sending $batchName, with $range."
            try {
                $response = _sendDataverseRequest -ResourceUrl $root -Method POST -Uri $uri -Body $content.Body -ContentType $content.ContentType -SafeToRepeat $safeToRepeat -ReturnErrorResponse `
                    -MaxRetries $MaxRetries -MaxRetryDelaySeconds $MaxRetryDelaySeconds -TimeoutSeconds $TimeoutSeconds
            }
            catch {
                # _sendDataverseRequest marks a failure that happened after the request might have reached Dataverse
                $outcome = $_.Exception.Data['DataverseRequestMightHaveRun'] ? $mightHaveSaved : $savedNone
                throw [System.Exception]::new((& $join "The request for $batchName ($range) failed." $_.Exception.Message $outcome), $_.Exception)
            }
            $succeeded = $response.StatusCode -ge 200 -and $response.StatusCode -lt 300

            $contentType = $null
            if ($response.Headers) {
                $key = @($response.Headers.Keys) | Where-Object { $_ -eq 'Content-Type' } | Select-Object -First 1
                if ($null -ne $key) {
                    $contentType = "$(@($response.Headers[$key])[0])"
                }
            }
            if ($contentType -notmatch '(?i)^\s*multipart/') {
                $dataverseError = _readDataverseError -Content $response.Content
                throw (& $join "The Dataverse Web API returned $($response.StatusCode) for $batchName (POST $uri)$($response.RetryText)." $dataverseError.Message ($succeeded ? $mightHaveSaved : $savedNone))
            }

            try {
                # A change set's responses are a multipart part of their own. A failed change set has a single response instead.
                $messages = @(foreach ($part in (_splitMultipartContent -ContentType $contentType -Content $response.Content)) {
                        if ("$($part.Headers['Content-Type'])" -match '(?i)^\s*multipart/') {
                            foreach ($inner in (_splitMultipartContent -ContentType $part.Headers['Content-Type'] -Content $part.Content)) {
                                @{ ContentId = $inner.Headers['Content-ID']; Message = (_readHttpResponseMessage -Message $inner.Content) }
                            }
                        }
                        else {
                            @{ ContentId = $part.Headers['Content-ID']; Message = (_readHttpResponseMessage -Message $part.Content) }
                        }
                    })
            }
            catch {
                throw [System.Exception]::new((& $join "The function can't read the response to $batchName ($range)." $_.Exception.Message ($succeeded ? $savedWithThisBatch : $mightHaveSaved)), $_.Exception)
            }

            $failure = $messages | Where-Object { $_.Message.StatusCode -lt 200 -or $_.Message.StatusCode -ge 300 } | Select-Object -First 1
            # Dataverse rolled back the change set, so the batch is safe to send again
            if ($null -ne $failure -and $failure.Message.StatusCode -eq 429 -and $throttled -lt $MaxRetries) {
                $throttled++
                $delay = _getHttpRetryDelay -Headers $failure.Message.Headers -Attempt $throttled -MaximumSeconds $MaxRetryDelaySeconds
                Write-Verbose "Dataverse limited a request in $batchName. Retrying the batch in $delay seconds (retry $throttled of $MaxRetries)."
                Start-Sleep -Seconds $delay
                continue
            }
            break
        }
        $retryText = $throttled -eq 0 ? $response.RetryText : ($throttled -eq 1 ? ', after 1 retry' : ", after $throttled retries")

        if ($null -ne $failure) {
            $dataverseError = _readDataverseError -Content $failure.Message.Content
            $which = "a request in $batchName ($range)"
            $position = 0
            if ([int]::TryParse("$($failure.ContentId)", [ref] $position) -and $position -ge 1 -and $position -le $batch.Count) {
                $failed = $batch[$position - 1]
                $which = "request $($start + $position) ($($failed.Method) $($failed.Path)) in $batchName"
            }
            throw (& $join "The Dataverse Web API returned $($failure.Message.StatusCode) for $which$retryText." $dataverseError.Message $savedNone)
        }
        if (!$succeeded) {
            throw "The Dataverse Web API returned $($response.StatusCode) for $batchName ($range)$retryText, but none of the responses in it failed. $mightHaveSaved"
        }

        if ($messages.Count -ne $batch.Count) {
            throw "The Dataverse Web API returned $($messages.Count) responses for $batchName, which has $($batch.Count) requests. $savedWithThisBatch"
        }
        # Match the responses to the requests by their Content-ID, which counts from 1. Without Content-IDs, the responses are in the order of the requests.
        $ordered = [hashtable[]]::new($batch.Count)
        for ($i = 0; $i -lt $messages.Count; $i++) {
            $position = 0
            $slot = [int]::TryParse("$($messages[$i].ContentId)", [ref] $position) -and $position -ge 1 -and $position -le $batch.Count ? $position - 1 : $i
            if ($null -ne $ordered[$slot]) {
                throw "The Dataverse Web API returned two responses for request $($start + $slot + 1) in $batchName. $savedWithThisBatch"
            }
            $message = $messages[$i].Message
            $body = $null
            if (![string]::IsNullOrWhiteSpace($message.Content)) {
                try {
                    $body = _convertFromDataverseJson $message.Content
                }
                catch {
                    throw "The Dataverse Web API returned a response to request $($start + $slot + 1) in $batchName that isn't JSON. $($_.Exception.Message) $savedWithThisBatch"
                }
            }
            $ordered[$slot] = @{ StatusCode = $message.StatusCode; Headers = $message.Headers; Body = $body }
        }
        $results.AddRange($ordered)
    }

    # The comma stops PowerShell from unrolling the list, so that a caller always gets an array
    , $results.ToArray()
}
