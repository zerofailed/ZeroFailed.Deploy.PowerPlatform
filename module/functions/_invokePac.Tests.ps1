# <copyright file="_invokePac.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # A stand-in for 'pac', which echoes its arguments, and fails when its first argument is 'fail'
    $script:fakePac = Join-Path $TestDrive 'fake-pac.ps1'
    Set-Content -Path $script:fakePac -Value @'
if ($args[0] -eq 'fail') {
    'Microsoft PowerPlatform CLI'
    'Error: Something went wrong.'
    exit 3
}
if ($args[0] -eq 'fail-quietly') {
    1..15 | ForEach-Object { "line $_" }
    exit 1
}
'Microsoft PowerPlatform CLI'
"ARGS: $($args -join '|')"
exit 0
'@
}

Describe '_invokePac' {

    Context 'When the command succeeds' {
        It 'should return the output lines with -PassThru' {
            $result = _invokePac solution, pack -PassThru -PacCommand $fakePac

            $result | Should -Be @('Microsoft PowerPlatform CLI', 'ARGS: solution|pack')
        }

        It 'should pass arguments that contain spaces unchanged' {
            $result = _invokePac solution, pack, --folder, './My Solution' -PassThru -PacCommand $fakePac

            $result[1] | Should -Be 'ARGS: solution|pack|--folder|./My Solution'
        }

        It 'should write the output to the host, and return nothing, without -PassThru' {
            Mock Write-Host {}

            $result = _invokePac solution, pack -PacCommand $fakePac

            $result | Should -BeNullOrEmpty
            Should -Invoke Write-Host -Exactly -Times 1 -ParameterFilter { $Object -eq 'ARGS: solution|pack' }
        }
    }

    Context 'When the command fails' {
        It 'should throw an error that includes the exit code and the error lines' {
            { _invokePac fail, now -PassThru -PacCommand $fakePac } |
                Should -Throw "*'*fake-pac.ps1 fail now' failed with exit code 3:*Error: Something went wrong.*"
        }

        It 'should include the end of the output when there are no error lines' {
            $thrown = { _invokePac fail-quietly -PassThru -PacCommand $fakePac } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeLike '*line 15*'
            $thrown.Exception.Message | Should -BeLike '*line 6*'
            $thrown.Exception.Message | Should -Not -BeLike '*line 5*'
        }
    }

    Context 'When the command is not installed' {
        It 'should throw an error that names the ensurePacCli task' {
            { _invokePac help -PacCommand 'no-such-pac-command' } | Should -Throw "*isn't installed*ensurePacCli*"
        }
    }

    Context 'Logging the command line' {
        It 'should mask the values of secret arguments' {
            $verbose = _invokePac auth, create, --clientSecret, 'secret-1', -p, 'secret-2', --tenant, 'my-tenant' -PassThru -PacCommand $fakePac -Verbose 4>&1 |
                            Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }

            $verbose.Message | Should -BeLike '*auth create --clientSecret `*`*`* -p `*`*`* --tenant my-tenant'
            $verbose.Message | Should -Not -BeLike '*secret-*'
        }

        It "should not mask the value of '-p' outside 'pac auth'" {
            $verbose = _invokePac solution, pack, -p, 'Managed' -PassThru -PacCommand $fakePac -Verbose 4>&1 |
                            Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }

            $verbose.Message | Should -BeLike '*solution pack -p Managed'
        }
    }
}
