# <copyright file="Assert-DataverseRolePrivilege.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1
    . $PSScriptRoot/_getDataverseRootBusinessUnitId.ps1

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, $Headers, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    $unitId = '22222222-2222-2222-2222-222222222222'
    $environment = @{ domain = 'contoso-test'; isProduction = $false; adoptExisting = $false }

    function New-RolePrivilege {
        param ([string] $Depth = 'Global', [string] $Name = 'prvReadRecordAuditHistory')
        @{ role = 'Auditor'; privileges = @(@{ name = $Name; depth = $Depth }) }
    }

    function Set-Environment {
        param ([object[]] $Roles = @(@{ roleid = 'r1'; name = 'Auditor' }), [object[]] $Assigned = @(), [object[]] $Privileges = @(@{ privilegeid = 'p1'; name = 'prvReadRecordAuditHistory'; canbebasic = $false; canbelocal = $true; canbedeep = $true; canbeglobal = $true }))
        $script:roles = $Roles
        $script:assigned = $Assigned
        $script:privileges = $Privileges
    }

    function Invoke-Assert {
        param ([hashtable] $RolePrivilege = (New-RolePrivilege), [hashtable] $Options = @{})
        Assert-DataverseRolePrivilege -EnvironmentUrl $url -RolePrivilege $RolePrivilege -Environment $environment @Options
    }
}

Describe 'Assert-DataverseRolePrivilege' {

    BeforeEach {
        Mock Write-Warning {}
        Set-Environment
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'businessunits`?*' } { , @(@{ businessunitid = $unitId }) }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'roles`?*' } { , $script:roles }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'RetrieveRolePrivilegesRole*' } { , @{ RolePrivileges = $script:assigned } }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like 'privileges`?*' } { , $script:privileges }
        # Change the role's privileges as Dataverse would, so that the function's check after the changes passes
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -ne 'GET' } {
            if ($Path -like '*AddPrivilegesRole') {
                $added = $Body.Privileges[0]
                $script:assigned = @($script:assigned | Where-Object { $_.PrivilegeId -ne $added.PrivilegeId }) + @(@{ PrivilegeId = $added.PrivilegeId; Depth = $added.Depth })
            }
            elseif ($Path -like '*RemovePrivilegeRole') {
                $script:assigned = @($script:assigned | Where-Object { $_.PrivilegeId -ne $Body.Privilege.privilegeid })
            }
        }
    }

    Context 'The configuration' {

        It 'should throw without a role' {
            { Invoke-Assert -RolePrivilege @{ role = ' '; privileges = @() } } |
                Should -Throw "Each item of 'rolePrivileges' must have 'role': the name of a security role."
        }

        It 'should throw for a privilege without a name' {
            { Invoke-Assert -RolePrivilege @{ role = 'Auditor'; privileges = @(@{ depth = 'Global' }) } } |
                Should -Throw "Each privilege of the role 'Auditor' in 'rolePrivileges' must have 'name'*"
        }

        It 'should throw for a depth that is not one of the five' {
            { Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'Organization') } |
                Should -Throw "The privilege 'prvReadRecordAuditHistory' of the role 'Auditor' in 'rolePrivileges' must have 'depth': one of Basic, Local, Deep, Global or None. 'Organization' isn't one."
        }

        It 'should throw for a privilege that is listed twice' {
            $rolePrivilege = @{ role = 'Auditor'; privileges = @(@{ name = 'prvA'; depth = 'Global' }, @{ name = 'prvA'; depth = 'Local' }) }

            { Invoke-Assert -RolePrivilege $rolePrivilege } | Should -Throw "The role 'Auditor' in 'rolePrivileges' lists the privilege 'prvA' more than once."
        }

        It 'should throw without the URL' {
            { Assert-DataverseRolePrivilege -EnvironmentUrl '' -RolePrivilege (New-RolePrivilege) -Environment $environment } |
                Should -Throw "The deployment needs the URL of the environment 'contoso-test' to check the role 'Auditor'."
        }
    }

    It 'should read the role in the root business unit, its privileges and the privilege' {
        Set-Environment -Assigned @(@{ PrivilegeId = 'P1'; Depth = 'Global'; PrivilegeName = 'prvReadRecordAuditHistory' })

        $result = Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'global')

        $result.Name | Should -Be 'Auditor'
        $result.Id | Should -Be 'r1'
        $result.Changes | Should -HaveCount 0
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $All -and $Path -eq "roles?`$select=roleid,name&`$filter=_businessunitid_value eq $unitId" }
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { !$All -and $Path -eq 'RetrieveRolePrivilegesRole(RoleId=@p1)?@p1=r1' }
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $All -and $Path -eq "privileges?`$select=privilegeid,name,canbebasic,canbelocal,canbedeep,canbeglobal&`$filter=name eq 'prvReadRecordAuditHistory'"
        }
        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
    }

    It 'should add a privilege that the role does not have' {
        $result = Invoke-Assert

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $Method -eq 'POST' -and $Path -eq 'roles(r1)/Microsoft.Dynamics.CRM.AddPrivilegesRole' -and
            $Body.Privileges[0].PrivilegeId -eq 'p1' -and $Body.Privileges[0].Depth -eq 'Global' -and $Body.Privileges[0].BusinessUnitId -eq $unitId
        }
        $result.Changes.Description | Should -Be "add the privilege 'prvReadRecordAuditHistory' at the depth 'Global'"
        $result.Changes[0].Target | Should -Be "security role 'Auditor' in the environment 'contoso-test'"
        $result.Changes[0].Status | Should -Be 'Changed'
    }

    It 'should not add a privilege with the depth None' {
        $result = Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'None')

        $result.Changes | Should -HaveCount 0
        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
    }

    It 'should raise the depth as an ordinary change, when the Web API gives it as <Current>' -ForEach @(
        @{ Current = 'Local' }
        @{ Current = '1' }
    ) {
        Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = $Current })

        $result = Invoke-Assert

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like '*AddPrivilegesRole' -and $Body.Privileges[0].Depth -eq 'Global' }
        Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Path -like '*RemovePrivilegeRole' }
        $result.Changes.Description | Should -Be "privilege 'prvReadRecordAuditHistory': Local to Global"
    }

    It 'should throw for a depth that the privilege cannot have, and list the ones it can' {
        { Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'Basic') } |
            Should -Throw "The privilege 'prvReadRecordAuditHistory' can't have the depth 'Basic', so the deployment can't give it to the role 'Auditor'. It can have these depths: Local, Deep, Global."
    }

    Context 'A change that takes access away' {

        It 'should throw before it changes anything, for <Case>' -ForEach @(
            @{ Case = 'lowering the depth'; Depth = 'Local'; Current = 'Global'; Message = "The deployment can't lower the depth of the privilege 'prvReadRecordAuditHistory' of the role 'Auditor' in the environment 'contoso-test', from Global to Local unless*" }
            @{ Case = 'replacing a record filter'; Depth = 'Global'; Current = 'RecordFilter'; Message = "The deployment can't replace the depth of the privilege 'prvReadRecordAuditHistory' of the role 'Auditor' in the environment 'contoso-test', from RecordFilter to Global unless*" }
            @{ Case = 'the depth None'; Depth = 'None'; Current = 'Global'; Message = "The deployment can't remove the privilege 'prvReadRecordAuditHistory' from the role 'Auditor' in the environment 'contoso-test' unless*" }
        ) {
            $rolePrivilege = @{ role = 'Auditor'; privileges = @(@{ name = 'prvOther'; depth = 'Global' }, @{ name = 'prvReadRecordAuditHistory'; depth = $Depth }) }
            Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = $Current })
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like "privileges`?*'prvOther'" } { , @(@{ privilegeid = 'p2'; canbeglobal = $true }) }

            { Invoke-Assert -RolePrivilege $rolePrivilege } | Should -Throw $Message
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
        }

        It 'should lower the depth with AllowDestructive, by removing the privilege and adding it again' {
            Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = 'Global' })
            $script:calls = [System.Collections.Generic.List[string]]::new()
            Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'POST' } {
                $script:calls.Add(($Path -split '\.')[-1])
                $script:assigned = $Path -like '*AddPrivilegesRole' ? @(@{ PrivilegeId = 'p1'; Depth = $Body.Privileges[0].Depth }) : @()
            }

            $result = Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'Local') -Options @{ AllowDestructive = $true }

            $script:calls | Should -Be @('RemovePrivilegeRole', 'AddPrivilegesRole')
            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like '*AddPrivilegesRole' -and $Body.Privileges[0].Depth -eq 'Local' }
            $result.Changes.Description | Should -Be "privilege 'prvReadRecordAuditHistory': Global to Local"
        }

        It 'should remove the privilege with the depth None and AllowDestructive' {
            Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = 'Global' })

            $result = Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'None') -Options @{ AllowDestructive = $true }

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
                $Method -eq 'POST' -and $Path -eq 'roles(r1)/Microsoft.Dynamics.CRM.RemovePrivilegeRole' -and
                $Body.Privilege.privilegeid -eq 'p1' -and $Body.Privilege['@odata.type'] -eq 'Microsoft.Dynamics.CRM.privilege'
            }
            $result.Changes.Description | Should -Be "remove the privilege 'prvReadRecordAuditHistory'"
        }

        It 'should warn, and report the change as blocked, in what-if mode' {
            Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = 'Global' })

            $result = Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'None') -Options @{ WhatIfMode = $true }

            $result.Changes[0].Status | Should -Be 'WouldStop'
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Method -ne 'GET' }
        }
    }

    Context 'A role or privilege that does not exist' {

        It 'should throw for a role named twice' {
            Set-Environment -Roles @(@{ roleid = 'r1'; name = 'Auditor' }, @{ roleid = 'r2'; name = 'auditor' })

            { Invoke-Assert } | Should -Throw "The environment 'contoso-test' has 2 security roles named 'Auditor' in its root business unit, so the deployment can't tell which one to change."
        }

        It 'should throw for a role that does not exist' {
            Set-Environment -Roles @()

            { Invoke-Assert } | Should -Throw "The environment 'contoso-test' has no security role named 'Auditor' in its root business unit. Check the name, and that a solution that the deployment imports adds the role."
        }

        It 'should warn, and report the privileges that the role would get, in what-if mode' {
            Set-Environment -Roles @()

            $result = Invoke-Assert -Options @{ WhatIfMode = $true }

            $result.Id | Should -BeNullOrEmpty
            $result.Changes.Status | Should -Be 'WouldChange'
            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*A real run would stop here if the role still doesn't exist." }
            Should -Invoke _invokeDataverseWebApi -Times 0 -ParameterFilter { $Path -like 'RetrieveRolePrivilegesRole*' }
        }

        It 'should need no change for a privilege with the depth None that does not exist' {
            Set-Environment -Privileges @()

            $result = Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'None')

            $result.Changes | Should -HaveCount 0
            Should -Invoke Write-Warning -Times 0
        }

        It 'should throw for a privilege that does not exist' {
            Set-Environment -Privileges @()

            { Invoke-Assert } |
                Should -Throw "The environment 'contoso-test' has no privilege named 'prvReadRecordAuditHistory', for the role 'Auditor'. Check the name, and that a solution that the deployment imports adds the table that the privilege is for."
        }

        It 'should warn, and report the privilege, in what-if mode' {
            Set-Environment -Privileges @()

            $result = Invoke-Assert -Options @{ WhatIfMode = $true }

            $result.Changes.Status | Should -Be 'WouldChange'
            Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like "*A real run would stop here if the privilege still doesn't exist." }
        }

        It "should write a single quote in a privilege's name as two, and encode it" {
            $null = Invoke-Assert -RolePrivilege (New-RolePrivilege -Name "prv'x y")

            Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like "privileges`?*&`$filter=name eq 'prv%27%27x%20y'" }
        }
    }

    It 'should read the privileges again after the changes, and throw without recording a change that Dataverse did not make' {
        $rolePrivilege = @{ role = 'Auditor'; privileges = @(@{ name = 'prvOther'; depth = 'Global' }, @{ name = 'prvReadRecordAuditHistory'; depth = 'Local' }) }
        Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = 'Global' })
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like "privileges`?*'prvOther'" } { , @(@{ privilegeid = 'p2'; canbeglobal = $true }) }
        # Dataverse adds the new privilege, and accepts the other changes without making them
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'POST' } {
            if ($Path -like '*AddPrivilegesRole' -and $Body.Privileges[0].PrivilegeId -eq 'p2') { $script:assigned = @($script:assigned) + @(@{ PrivilegeId = 'p2'; Depth = 'Global' }) }
        }

        $failure = $null
        try { Invoke-Assert -RolePrivilege $rolePrivilege -Options @{ AllowDestructive = $true } } catch { $failure = $_ }

        $failure.Exception.Message | Should -Be "Dataverse didn't make all the changes to the privileges of the role 'Auditor' in the environment 'contoso-test', although it accepted them. The privilege 'prvReadRecordAuditHistory' is at the depth 'Global', not at the depth 'Local'."
        $failure.Exception.Data['PowerPlatformChanges'].Description | Should -Be "add the privilege 'prvOther' at the depth 'Global'"
        Should -Invoke _invokeDataverseWebApi -Times 2 -ParameterFilter { $Path -like 'RetrieveRolePrivilegesRole*' }
    }

    It 'should report a privilege that Dataverse did not remove' {
        Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = 'Global' })
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'POST' } {}

        { Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'None') -Options @{ AllowDestructive = $true } } |
            Should -Throw "*The privilege 'prvReadRecordAuditHistory' is at the depth 'Global', not removed."
    }

    It 'should not read the privileges again when it changed nothing' {
        Set-Environment -Assigned @(@{ PrivilegeId = 'p1'; Depth = 'Global' })

        $null = Invoke-Assert -RolePrivilege (New-RolePrivilege -Depth 'None') -Options @{ WhatIfMode = $true; AllowDestructive = $true }

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like 'RetrieveRolePrivilegesRole*' }
    }

    It 'should attach the changes that it made to the error when a later change fails' {
        $rolePrivilege = @{ role = 'Auditor'; privileges = @(@{ name = 'prvOther'; depth = 'Global' }, @{ name = 'prvReadRecordAuditHistory'; depth = 'Global' }) }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'GET' -and $Path -like "privileges`?*'prvOther'" } { , @(@{ privilegeid = 'p2'; canbeglobal = $true }) }
        Mock _invokeDataverseWebApi -ParameterFilter { $Method -eq 'POST' -and $Body.Privileges[0].PrivilegeId -eq 'p1' } { throw 'The Dataverse Web API returned 403.' }

        $failure = $null
        try { Invoke-Assert -RolePrivilege $rolePrivilege } catch { $failure = $_ }

        $failure.Exception.Message | Should -Be 'The Dataverse Web API returned 403.'
        $failure.Exception.Data['PowerPlatformChanges'] | Should -HaveCount 1
    }

    Context 'An environment that the deployment would create' {

        It 'should report each privilege that the role would get in what-if mode, without reading anything' {
            $rolePrivilege = @{ role = 'Auditor'; privileges = @(@{ name = 'prvA'; depth = 'Global' }, @{ name = 'prvB'; depth = 'None' }) }

            $result = Assert-DataverseRolePrivilege -EnvironmentUrl '' -RolePrivilege $rolePrivilege -Environment $environment -NewEnvironment -WhatIfMode

            Should -Invoke _invokeDataverseWebApi -Times 0
            $result.Changes.Description | Should -Be "add the privilege 'prvA' at the depth 'Global'"
        }

        It 'should throw outside what-if mode' {
            { Assert-DataverseRolePrivilege -EnvironmentUrl $url -RolePrivilege (New-RolePrivilege) -Environment $environment -NewEnvironment } |
                Should -Throw "The deployment can't change the privileges of the role 'Auditor', because the environment doesn't exist."
        }
    }
}
