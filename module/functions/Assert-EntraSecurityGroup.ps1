# <copyright file="Assert-EntraSecurityGroup.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-EntraSecurityGroup {
    <#
    .SYNOPSIS
        Makes sure that an Entra ID security group exists, with the description in the configuration.
    .DESCRIPTION
        The function finds the group by its display name, through Microsoft Graph. Display names aren't unique in Entra ID, so the function stops when more than one group has the name, or when the group with the name isn't a security group.

        When there's no group with the name, the function creates a security group that isn't mail-enabled, with the deployment's identity as its owner. So the identity can update the group later, even when it has only 'Group.Create'. When the configuration gives a description that differs from the group's, the function updates it. Both are ordinary changes. The function never deletes a group, and doesn't manage its members.

        With -LookupOnly, the function only finds the group. A missing group stops the run, and a different description is reported and left as it is. Use it when the deployment's identity can read groups but can't create them.

        In what-if mode, the function doesn't change anything, and returns the changes that it would make. A group that's missing with -LookupOnly gives a warning, and a change that would stop a real run.

        Returns an object with these properties:

        - Name: the group's display name.
        - Id: the group's object ID, or nothing when the group would be created in what-if mode.
        - Exists: whether the group exists.
        - Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for Microsoft Graph. The identity needs permission to read groups, such as 'Group.Read.All'. To create groups, it needs 'Group.Create' as well. To update the description of a group that it didn't create, it must own the group, or have 'Group.ReadWrite.All'.
    .PARAMETER Group
        One item of 'entraGroups' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it. It has 'name', and can have 'description' and 'mailNickname'.
    .PARAMETER LookupOnly
        Only find the group. Don't create it or change it. Pass the value of 'EntraGroupsLookupOnly'.
    .PARAMETER WhatIfMode
        Don't change anything. Return the changes that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $result = Assert-EntraSecurityGroup -Group @{ name = 'Contoso test makers'; description = 'Makers of the test environment' }
        $result.Id
        ```

        Finds or creates the security group 'Contoso test makers', and returns its object ID.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Group,

        [Parameter()]
        [switch] $LookupOnly,

        [Parameter()]
        [switch] $WhatIfMode
    )

    $name = "$($Group.name)".Trim()
    if (!$name) {
        throw "Each item of 'entraGroups' must have 'name'."
    }
    $description = $null -ne $Group.description ? "$($Group.description)" : $null
    $target = "Entra security group '$name'"
    $changes = [System.Collections.Generic.List[object]]::new()
    $modeSettings = @{ Environment = $null; AllowDestructive = $false; WhatIfMode = $WhatIfMode.IsPresent }

    $found = _findEntraSecurityGroup -Name $name
    if (!$found) {
        if ($LookupOnly) {
            $message = "There's no security group named '$name' in Entra ID, and 'EntraGroupsLookupOnly' is true, so the deployment can't create it. Create the group, or set 'EntraGroupsLookupOnly' to false."
            if (!$WhatIfMode) {
                throw $message
            }
            Write-Warning "$message A real run would stop here."
            $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description 'security group' -Mode Blocked))
            return [pscustomobject]@{ Name = $name; Id = $null; Exists = $false; Changes = $changes.ToArray() }
        }

        $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "create the security group '$name' in Entra ID" @modeSettings
        $id = $null
        if ($mode -eq 'Apply') {
            # The mail nickname is required, even for a group that isn't mail-enabled
            $nickname = $Group.mailNickname ? "$($Group.mailNickname)" : ($name -replace '[^A-Za-z0-9_-]', '')
            if (!$nickname) {
                $nickname = 'group'
            }
            $body = [ordered]@{
                displayName = $name
                mailEnabled = $false
                mailNickname = $nickname.Substring(0, [Math]::Min(64, $nickname.Length))
                securityEnabled = $true
            }
            if ($description) {
                $body.description = $description
            }
            # Make the deployment's identity an owner, so that it can update the group later without 'Group.ReadWrite.All'
            $ownerId = _getGraphCallerObjectId
            if ($ownerId) {
                $body['owners@odata.bind'] = @("https://graph.microsoft.com/v1.0/directoryObjects/$ownerId")
            }
            else {
                Write-Warning "The deployment can't find the object ID of its identity in its Microsoft Graph access token, so it can't make the identity an owner of the security group '$name'. Without 'Group.ReadWrite.All', the deployment can't update the group later."
            }
            $created = _invokeGraphApi -Method POST -Path 'groups' -Body $body
            $id = $created -is [System.Collections.IDictionary] ? "$($created['id'])" : ''
            if (!$id) {
                throw "Microsoft Graph created the security group '$name', but returned no object ID for it."
            }
        }
        $changes.Add((_newPowerPlatformChange -Action Create -Target $target -Description 'security group' -Mode $mode))
        return [pscustomobject]@{ Name = $name; Id = $id; Exists = $mode -eq 'Apply'; Changes = $changes.ToArray() }
    }

    $id = "$($found['id'])"
    $current = "$($found['description'])"
    if ($null -ne $description -and $current -cne $description) {
        $mode = $LookupOnly ? 'Report' : (_resolvePowerPlatformChangeMode -Kind Change -Operation "update the description of the security group '$name'" @modeSettings)
        if ($mode -eq 'Apply') {
            $null = _invokeGraphApi -Method PATCH -Path "groups/$id" -Body @{ description = $description }
        }
        $show = { param ($text) $text ? "'$text'" : 'none' }
        $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "description: $(& $show $current) to $(& $show $description)" -Mode $mode))
    }
    return [pscustomobject]@{ Name = $name; Id = $id; Exists = $true; Changes = $changes.ToArray() }
}
