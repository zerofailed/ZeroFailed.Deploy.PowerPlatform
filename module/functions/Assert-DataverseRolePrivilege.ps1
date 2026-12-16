# <copyright file="Assert-DataverseRolePrivilege.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function Assert-DataverseRolePrivilege {
    <#
    .SYNOPSIS
        Makes sure that a Dataverse security role has the privileges in the configuration, at the depths in the configuration.
    .DESCRIPTION
        Some privileges, such as 'prvReadRecordAuditHistory' (view audit history), can't be set in a solution for a role that the solution doesn't own, such as a role that Dataverse supplies. This function sets them after the solutions are imported.

        The function finds the role by its name in the environment's root business unit. Dataverse copies the role to each child business unit, with the same privileges. The names ignore case. The function then finds each privilege by its name, and reads the role's current privileges, through the Dataverse Web API.

        The depth of a privilege says which records it applies to. These are the depths, with the names that the Power Platform admin center uses:

        - Basic: User.
        - Local: Business Unit.
        - Deep: Parent: Child Business Units.
        - Global: Organization.
        - None: the role doesn't have the privilege.

        The function manages only the privileges that the configuration lists, and leaves the role's other privileges alone. Adding a privilege, or raising its depth, is an ordinary change. Lowering its depth, or removing it with the depth 'None', needs -AllowDestructive, because it takes access away from the people who have the role. To lower a depth, the function removes the privilege, then adds it at the new depth. A privilege with the depth 'None' that the environment doesn't have needs no change. A depth that the privilege can't have stops the run, in what-if mode as well.

        A role or privilege that the environment doesn't have stops a real run. In what-if mode, it gives a warning instead, because a solution that the run would import may add it.

        After it makes its changes, the function reads the role's privileges again, and stops with an error when a depth isn't the one that it set. The change isn't in the list of changes then.

        The function checks every change against the safeguards before it makes any. When a change fails, the error has the changes that the function made before it, in its Exception.Data['PowerPlatformChanges'].

        In what-if mode, the function doesn't change anything, and returns the changes that it would make. With -NewEnvironment, the environment would be created, so the function reports each privilege that the role would get as a change, without reading anything.

        Returns an object with these properties:

        - Name: the role's name, from the configuration.
        - Id: the role's ID in the root business unit, or nothing when the role doesn't exist in what-if mode.
        - Changes: the change records, for the list at the end of the run.

        The function needs the Azure sign-in from 'connectAzure', for the Web API. The identity needs the System Administrator role in the environment.
    .PARAMETER EnvironmentUrl
        The environment's Dataverse URL, such as 'https://contoso-test.crm11.dynamics.com'. It can be empty with -NewEnvironment.
    .PARAMETER RolePrivilege
        One item of 'rolePrivileges' from the environment's configuration, as 'Confirm-PowerPlatformDeploymentConfig' returns it. It has 'role', the role's name, and 'privileges', a list of items with 'name' and 'depth'.
    .PARAMETER Environment
        The 'ppEnvironment' section of the environment's configuration. The function uses it for the safeguards and its messages.
    .PARAMETER NewEnvironment
        The deployment would create the environment, in what-if mode.
    .PARAMETER AllowDestructive
        Allow lowering the depth of a privilege, and removing a privilege. Pass the value of 'PowerPlatformAllowDestructive'.
    .PARAMETER WhatIfMode
        Don't change anything. Return the changes that the function would make. Pass the value of 'PowerPlatformWhatIf'.
    .EXAMPLE
        ```powershell
        $rolePrivilege = @{ role = 'Auditor'; privileges = @(@{ name = 'prvReadRecordAuditHistory'; depth = 'Global' }) }
        $result = Assert-DataverseRolePrivilege -EnvironmentUrl 'https://contoso-test.crm11.dynamics.com' -RolePrivilege $rolePrivilege -Environment $DeploymentConfig.ppEnvironment
        $result.Changes
        ```

        Lets people with the role 'Auditor' view the audit history of every record in the environment.
    .OUTPUTS
        System.Management.Automation.PSObject
    .LINK
        https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/HELP.md
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param (
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string] $EnvironmentUrl,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $RolePrivilege,

        [Parameter()]
        [AllowNull()]
        [System.Collections.IDictionary] $Environment,

        [Parameter()]
        [switch] $NewEnvironment,

        [Parameter()]
        [switch] $AllowDestructive,

        [Parameter()]
        [switch] $WhatIfMode
    )

    # The depths in order, so that the function can tell raising from lowering
    $depths = @('Basic', 'Local', 'Deep', 'Global')

    $roleName = "$($RolePrivilege.role)".Trim()
    if (!$roleName) {
        throw "Each item of 'rolePrivileges' must have 'role': the name of a security role."
    }
    $wanted = [System.Collections.Generic.List[object]]::new()
    foreach ($item in @($RolePrivilege.privileges)) {
        if ($null -eq $item) {
            continue
        }
        $name = $item -is [System.Collections.IDictionary] ? "$($item.name)".Trim() : ''
        if (!$name) {
            throw "Each privilege of the role '$roleName' in 'rolePrivileges' must have 'name': the name of a privilege, such as 'prvReadRecordAuditHistory'."
        }
        $depth = @($depths + 'None') | Where-Object { $_ -eq "$($item.depth)".Trim() }
        if (!$depth) {
            throw "The privilege '$name' of the role '$roleName' in 'rolePrivileges' must have 'depth': one of Basic, Local, Deep, Global or None. '$($item.depth)' isn't one."
        }
        if ($wanted | Where-Object { $_.Name -eq $name }) {
            throw "The role '$roleName' in 'rolePrivileges' lists the privilege '$name' more than once."
        }
        $wanted.Add(@{ Name = $name; Depth = $depth })
    }

    $domain = $Environment ? "$($Environment.domain)".Trim() : ''
    $place = $domain ? "the environment '$domain'" : 'the environment'
    $placeAtStart = $place.Substring(0, 1).ToUpperInvariant() + $place.Substring(1)
    $owner = "the role '$roleName'"
    $target = "security role '$roleName' in $place"
    $changes = [System.Collections.Generic.List[object]]::new()
    $modeSettings = @{ Environment = $Environment; AllowDestructive = $AllowDestructive.IsPresent; WhatIfMode = $WhatIfMode.IsPresent }

    if ($NewEnvironment) {
        if (!$WhatIfMode) {
            throw "The deployment can't change the privileges of $owner, because the environment doesn't exist."
        }
        foreach ($privilege in ($wanted | Where-Object { $_.Depth -ne 'None' })) {
            $mode = _resolvePowerPlatformChangeMode -Kind Change -Operation "add the privilege '$($privilege.Name)' to $owner in $place" @modeSettings
            $changes.Add((_newPowerPlatformChange -Action Update -Target $target -Description "add the privilege '$($privilege.Name)' at the depth '$($privilege.Depth)'" -Mode $mode))
        }
        return [pscustomobject]@{ Name = $roleName; Id = $null; Changes = $changes.ToArray() }
    }

    $EnvironmentUrl = "$EnvironmentUrl".Trim()
    if (!$EnvironmentUrl) {
        throw "The deployment needs the URL of $place to check $owner."
    }
    $webApi = @{ EnvironmentUrl = $EnvironmentUrl }

    # Read everything, and check every change against the safeguards, before changing anything
    $businessUnitId = _getDataverseRootBusinessUnitId -EnvironmentUrl $EnvironmentUrl -Purpose "change the privileges of $owner"
    $roles = _invokeDataverseWebApi @webApi -Method GET -Path "roles?`$select=roleid,name&`$filter=_businessunitid_value eq $businessUnitId" -All
    $candidates = @($roles | Where-Object { $_ -is [System.Collections.IDictionary] -and "$($_['name'])" -eq $roleName })
    if ($candidates.Count -gt 1) {
        throw "$placeAtStart has $($candidates.Count) security roles named '$roleName' in its root business unit, so the deployment can't tell which one to change."
    }
    # Returns the role's privileges, with the depth of each by the privilege's ID in lowercase. The Web API can return a depth as its name or its number.
    $readPrivileges = {
        param ($Id)
        $byId = @{}
        $response = _invokeDataverseWebApi @webApi -Method GET -Path "RetrieveRolePrivilegesRole(RoleId=@p1)?@p1=$Id"
        $assigned = $response -is [System.Collections.IDictionary] ? @($response['RolePrivileges']) : @()
        foreach ($item in ($assigned | Where-Object { $_ -is [System.Collections.IDictionary] })) {
            $depth = "$($item['Depth'])"
            if ($depth -match '^\d+$') {
                $depth = [int] $depth -lt $depths.Count ? $depths[[int] $depth] : 'RecordFilter'
            }
            $byId["$($item['PrivilegeId'])".ToLowerInvariant()] = $depth
        }
        $byId
    }

    $roleId = $null
    $current = @{}
    if ($candidates.Count -eq 1) {
        $roleId = "$($candidates[0]['roleid'])"
        $current = & $readPrivileges $roleId
    }
    else {
        $message = "$placeAtStart has no security role named '$roleName' in its root business unit. Check the name, and that a solution that the deployment imports adds the role."
        if (!$WhatIfMode) {
            throw $message
        }
        Write-Warning "$message A real run would stop here if the role still doesn't exist."
    }

    $plan = [System.Collections.Generic.List[object]]::new()
    foreach ($privilege in $wanted) {
        $filterName = $privilege.Name.Replace("'", "''")
        $found = _invokeDataverseWebApi @webApi -Method GET -Path "privileges?`$select=privilegeid,name,canbebasic,canbelocal,canbedeep,canbeglobal&`$filter=name eq '$([uri]::EscapeDataString($filterName))'" -All
        $found = @($found | Where-Object { $_ -is [System.Collections.IDictionary] })
        if ($found.Count -eq 0 -and $privilege.Depth -eq 'None') {
            # The role can't have a privilege that doesn't exist
            continue
        }
        if ($found.Count -eq 0) {
            $message = "$placeAtStart has no privilege named '$($privilege.Name)', for $owner. Check the name, and that a solution that the deployment imports adds the table that the privilege is for."
            if (!$WhatIfMode) {
                throw $message
            }
            Write-Warning "$message A real run would stop here if the privilege still doesn't exist."
            if ($privilege.Depth -ne 'None') {
                $plan.Add(@{ Privilege = $privilege; Id = $null; Action = 'Add'; Description = "add the privilege '$($privilege.Name)' at the depth '$($privilege.Depth)'"; Kind = 'Change' })
            }
            continue
        }
        $privilegeId = "$($found[0]['privilegeid'])"
        if ($privilege.Depth -ne 'None' -and $found[0]["canbe$($privilege.Depth.ToLowerInvariant())"] -ne $true) {
            $allowed = @($depths | Where-Object { $found[0]["canbe$($_.ToLowerInvariant())"] -eq $true }) -join ', '
            throw "The privilege '$($privilege.Name)' can't have the depth '$($privilege.Depth)', so the deployment can't give it to $owner. It can have these depths: $allowed."
        }

        if (!$roleId) {
            # The role doesn't exist yet, in what-if mode
            if ($privilege.Depth -ne 'None') {
                $plan.Add(@{ Privilege = $privilege; Id = $privilegeId; Action = 'Add'; Description = "add the privilege '$($privilege.Name)' at the depth '$($privilege.Depth)'"; Kind = 'Change' })
            }
            continue
        }

        $key = $privilegeId.ToLowerInvariant()
        if (!$current.ContainsKey($key)) {
            if ($privilege.Depth -ne 'None') {
                $plan.Add(@{ Privilege = $privilege; Id = $privilegeId; Action = 'Add'; Description = "add the privilege '$($privilege.Name)' at the depth '$($privilege.Depth)'"; Kind = 'Change' })
            }
            continue
        }

        $currentDepth = $current[$key]
        if ($privilege.Depth -eq 'None') {
            $plan.Add(@{ Privilege = $privilege; Id = $privilegeId; Action = 'Remove'; Description = "remove the privilege '$($privilege.Name)'"; Kind = 'Destructive'; Operation = "remove the privilege '$($privilege.Name)' from $owner in $place" })
        }
        elseif ($currentDepth -ne $privilege.Depth) {
            # Lowering the depth takes access away. Replacing a depth that a record filter decides may too.
            $currentRank = [array]::IndexOf($depths, $currentDepth)
            $isRaise = $currentRank -ge 0 -and $currentRank -lt [array]::IndexOf($depths, $privilege.Depth)
            $verb = $currentRank -ge 0 ? 'lower' : 'replace'
            $plan.Add(@{
                Privilege = $privilege
                Id = $privilegeId
                Action = 'Add'
                Description = "privilege '$($privilege.Name)': $currentDepth to $($privilege.Depth)"
                Kind = $isRaise ? 'Change' : 'Destructive'
                Operation = "$verb the depth of the privilege '$($privilege.Name)' of $owner in $place, from $currentDepth to $($privilege.Depth)"
            })
        }
    }

    foreach ($step in $plan) {
        $operation = $step.Kind -eq 'Destructive' ? $step.Operation : "$($step.Description) for $owner in $place"
        $step.Mode = _resolvePowerPlatformChangeMode -Kind $step.Kind -Operation $operation @modeSettings
    }

    try {
        foreach ($step in $plan) {
            if ($step.Mode -eq 'Apply') {
                # AddPrivilegesRole may only add a privilege or raise its depth. So to lower the depth, which needs -AllowDestructive, remove the privilege first.
                if ($step.Action -eq 'Remove' -or $step.Kind -eq 'Destructive') {
                    $body = @{ Privilege = [ordered]@{ '@odata.type' = 'Microsoft.Dynamics.CRM.privilege'; privilegeid = $step.Id } }
                    $null = _invokeDataverseWebApi @webApi -Method POST -Path "roles($roleId)/Microsoft.Dynamics.CRM.RemovePrivilegeRole" -Body $body
                }
                if ($step.Action -ne 'Remove') {
                    $body = @{ Privileges = @([ordered]@{ PrivilegeId = $step.Id; Depth = $step.Privilege.Depth; BusinessUnitId = $businessUnitId }) }
                    $null = _invokeDataverseWebApi @webApi -Method POST -Path "roles($roleId)/Microsoft.Dynamics.CRM.AddPrivilegesRole" -Body $body
                }
            }
            $step.Change = _newPowerPlatformChange -Action Update -Target $target -Description $step.Description -Mode $step.Mode
            $changes.Add($step.Change)
        }

        # The Web API reference doesn't say what AddPrivilegesRole does to a privilege that the role has already. So read the privileges again, to check that each depth changed.
        $applied = @($plan | Where-Object { $_.Mode -eq 'Apply' })
        if ($applied.Count -gt 0) {
            $after = & $readPrivileges $roleId
            $failed = [System.Collections.Generic.List[string]]::new()
            foreach ($step in $applied) {
                $actual = $after[$step.Id.ToLowerInvariant()]
                $expected = $step.Action -eq 'Remove' ? $null : $step.Privilege.Depth
                if ($actual -ne $expected) {
                    $null = $changes.Remove($step.Change)
                    $failed.Add("'$($step.Privilege.Name)' is $($actual ? "at the depth '$actual'" : 'not in the role'), not $($expected ? "at the depth '$expected'" : 'removed')")
                }
            }
            if ($failed.Count -gt 0) {
                throw "Dataverse didn't make all the changes to the privileges of $owner in $place, although it accepted them. The privilege $($failed -join '; the privilege ')."
            }
        }
    }
    catch {
        # Attach the changes that the function made before the error, so that the run's list of changes has them
        $_.Exception.Data['PowerPlatformChanges'] = $changes.ToArray()
        throw
    }

    return [pscustomobject]@{ Name = $roleName; Id = $roleId; Changes = $changes.ToArray() }
}
