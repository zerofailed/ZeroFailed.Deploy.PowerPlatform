# <copyright file="_setDataverseRoles.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1
    . $PSScriptRoot/_getDataverseEnvironmentRoot.ps1

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    $environment = @{ domain = 'contoso-test'; isProduction = $false; adoptExisting = $false }
    $plan = [pscustomobject]@{
        ToAdd = @(@{ Id = 'r-basic'; Name = 'Basic User' })
        ToRemove = @(@{ Id = 'r-cust'; Name = 'System Customizer'; Mode = 'Apply' })
    }

    function Invoke-Set {
        param ([string] $RecordId = 'u1', [bool] $WhatIfMode = $false)
        $script:changes = [System.Collections.Generic.List[object]]::new()
        _setDataverseRoles -EnvironmentUrl $url -EntitySet systemusers -RecordId $RecordId -Relationship systemuserroles_association -Plan $plan `
            -Owner "the application user 'Pipeline'" -Place "the environment 'contoso-test'" -Target "application user 'Pipeline'" -Changes $script:changes `
            -Environment $environment -WhatIfMode $WhatIfMode
    }
}

Describe '_setDataverseRoles' {

    BeforeEach {
        Mock _invokeDataverseWebApi {}
    }

    It 'should add and remove the roles, and record each change' {
        Invoke-Set

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $Method -eq 'POST' -and $Path -eq 'systemusers(u1)/systemuserroles_association/$ref' -and $Body['@odata.id'] -eq "$url/api/data/v9.2/roles(r-basic)"
        }
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Method -eq 'DELETE' -and $Path -eq 'systemusers(u1)/systemuserroles_association(r-cust)/$ref' }
        $script:changes.Description | Should -Be @("add the role 'Basic User'", "remove the role 'System Customizer'")
        $script:changes.Status | Should -Be @('Changed', 'Changed')
    }

    It 'should only record the changes in what-if mode' {
        $plan.ToRemove[0].Mode = 'WhatIf'

        Invoke-Set -WhatIfMode $true

        Should -Invoke _invokeDataverseWebApi -Times 0
        $script:changes.Status | Should -Be @('WouldChange', 'WouldChange')
        $plan.ToRemove[0].Mode = 'Apply'
    }
}
