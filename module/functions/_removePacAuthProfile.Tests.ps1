# <copyright file="_removePacAuthProfile.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . (Join-Path $PSScriptRoot '_invokePac.ps1')
}

Describe '_removePacAuthProfile' {

    It 'should delete the profile' {
        Mock _invokePac {}

        _removePacAuthProfile -Name 'zf-deploy'

        Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { ($Arguments -join ' ') -eq 'auth delete --name zf-deploy' }
    }

    It 'should do nothing when the profile does not exist' {
        Mock _invokePac { throw "'pac auth delete' failed with exit code 1:`nError: AuthProfileNameDoesNotExist" }

        { _removePacAuthProfile -Name 'zf-deploy' } | Should -Not -Throw
    }

    It 'should throw for any other error' {
        Mock _invokePac { throw "'pac auth delete' failed with exit code 1:`nError: Something else" }

        { _removePacAuthProfile -Name 'zf-deploy' } | Should -Throw '*Something else*'
    }
}
