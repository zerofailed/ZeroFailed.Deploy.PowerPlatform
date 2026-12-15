# <copyright file="_getGraphCallerObjectId.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getGraphCallerObjectId {
    <#
    .SYNOPSIS
        Returns the Entra ID object ID of the identity that the deployment signed in with, from its Microsoft Graph access token.
    .DESCRIPTION
        Reads the 'oid' claim of the access token for Microsoft Graph, which the Azure sign-in from 'connectAzure' gives. For a service principal or a managed identity, it's the service principal's object ID. For a user, it's the user's object ID.

        Reading the token needs no extra Graph permission, and no other module. The function doesn't check the token's signature, because it only reads the ID of the identity that sent the token. It returns $null when the token has no 'oid' claim, or isn't a JSON web token.
    .EXAMPLE
        _getGraphCallerObjectId

        Returns the object ID of the deployment's identity, such as '00000000-0000-0000-0000-000000000000'.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param ()

    $token = _getPowerPlatformAccessToken -ResourceUrl 'https://graph.microsoft.com'
    $parts = "$token".Split('.')
    if ($parts.Count -lt 2) {
        return $null
    }

    # The payload is base64url text without padding
    $payload = $parts[1].Replace('-', '+').Replace('_', '/')
    $payload = $payload.PadRight($payload.Length + (4 - $payload.Length % 4) % 4, '=')
    try {
        $claims = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json -AsHashtable
    }
    catch {
        return $null
    }
    $objectId = $claims -is [System.Collections.IDictionary] ? "$($claims['oid'])" : ''
    return $objectId -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' ? $objectId : $null
}
