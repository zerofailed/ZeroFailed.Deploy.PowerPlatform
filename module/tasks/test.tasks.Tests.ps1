# <copyright file="test.tasks.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # Stand-in for the InvokeBuild 'task' command, which records each task's condition, jobs and position
    $script:tasks = @{}
    function Add-TestTask {
        param (
            [Parameter(Position = 0)] [string] $Name,
            [Parameter(Position = 1)] [object[]] $Jobs,
            [scriptblock] $If,
            [string[]] $After,
            [string[]] $Before
        )
        $script:tasks[$Name] = @{ If = $If; Jobs = $Jobs; After = $After; Before = $Before }
    }

    # Stand-in for the InvokeBuild 'property' command, which reads the values that a test puts in $script:environmentVariables
    $script:environmentVariables = @{}
    function Get-TestProperty {
        param ($Name, $Default)
        $script:environmentVariables.ContainsKey($Name) ? $script:environmentVariables[$Name] : $Default
    }

    # InvokeBuild defines 'task' and 'property' as aliases when these tests run as part of a build.
    # Aliases take precedence over functions, so use local aliases to replace them.
    Set-Alias -Name task -Value Add-TestTask -Scope Local
    Set-Alias -Name property -Value Get-TestProperty -Scope Local

    function Write-Build { param ($Color, $Text) }

    # Make other functions available for mocking
    function Invoke-DataverseSmokeTest { param ($EnvironmentUrl, $Tables, $Apps) }
    . (Join-Path $PSScriptRoot '../functions/_getPowerPlatformConfigSchema.ps1')
    . (Join-Path $PSScriptRoot '../functions/_testConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_describeConfigValue.ps1')
    . (Join-Path $PSScriptRoot '../functions/_isConfigNumber.ps1')

    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    $testTask = $script:tasks['testPowerPlatformEnvironment']
    $checkTask = $script:tasks['checkPowerPlatformSmokeTests']
    $runTask = $script:tasks['runPowerPlatformSmokeTests']
    $checkAction = $checkTask.Jobs | Where-Object { $_ -is [scriptblock] }
    $runAction = $runTask.Jobs | Where-Object { $_ -is [scriptblock] }

    $url = 'https://contoso-test.crm11.dynamics.com'

    function New-Result {
        param ([string] $Name, [bool] $Passed)
        [pscustomobject]@{ Kind = 'Table'; Name = $Name; Passed = $Passed; Message = "Checked '$Name'." }
    }
}

Describe 'Test properties' {

    BeforeEach {
        $script:environmentVariables = @{}
    }

    It 'should run the smoke tests by default' {
        . (Join-Path $PSScriptRoot 'test.properties.ps1')

        $SkipPowerPlatformSmokeTests | Should -BeFalse
    }

    It 'should read the property from its environment variable' {
        $script:environmentVariables = @{ ZF_DEPLOY_PP_SKIP_SMOKE_TESTS = 'yes' }

        . (Join-Path $PSScriptRoot 'test.properties.ps1')

        $SkipPowerPlatformSmokeTests | Should -BeTrue
    }
}

Describe 'The test tasks' {

    It 'should run the smoke tests in the Test stage, and check the settings in Init before the sign-in' {
        $testTask.After | Should -Be @('TestCore')
        @($testTask.Jobs) | Should -Be @('readConfiguration', 'checkPowerPlatformSmokeTests', 'runPowerPlatformSmokeTests')
        $checkTask.After | Should -Be @('InitCore')
        $checkTask.Before | Should -Be @('connectAzure')
        @($runTask.Jobs | Where-Object { $_ -is [string] }) | Should -Be @('connectAzure', 'resolvePowerPlatformEnvironment')
    }

    It 'should not depend on the import, so that the Test stage can run on its own' {
        @($runTask.Jobs) | Should -Not -Contain 'importSolutions'
        @($runTask.Jobs) | Should -Not -Contain 'ensurePowerPlatformEnvironment'
    }

    It 'should skip the tasks when SkipPowerPlatformSmokeTests is <Value>' -ForEach @(
        @{ Value = $true; Expected = $false }
        @{ Value = $false; Expected = $true }
    ) {
        $SkipPowerPlatformSmokeTests = $Value

        & $testTask.If | Should -Be $Expected
        & $checkTask.If | Should -Be $Expected
    }
}

Describe 'checkPowerPlatformSmokeTests' {

    BeforeEach {
        $script:PowerPlatformSmokeTestSettings = 'stale'
        $script:DeploymentConfig = @{ ppEnvironment = @{ domain = 'contoso-test' } }
    }

    It 'should find nothing to check without the setting, or with empty lists' -ForEach @(
        @{ SmokeTests = $null }
        @{ SmokeTests = @{ tables = @(); apps = @() } }
    ) {
        $script:DeploymentConfig.smokeTests = $SmokeTests

        & $checkAction

        $script:PowerPlatformSmokeTestSettings | Should -BeNullOrEmpty
        & $runTask.If | Should -BeFalse
    }

    It 'should keep the tables and apps in their normal form' {
        $script:DeploymentConfig.smokeTests = @{ tables = @('contoso_product', @{ name = 'contoso_category'; minimumRecords = '1' }); apps = @(' contoso_Products ') }

        & $checkAction

        $settings = $script:PowerPlatformSmokeTestSettings
        $settings.Tables | Should -HaveCount 2
        $settings.Tables[0].name | Should -Be 'contoso_product'
        $settings.Tables[1].minimumRecords | Should -Be 1
        $settings.Apps | Should -Be @('contoso_Products')
        & $runTask.If | Should -BeTrue
    }

    It 'should not take a single app as text, rather than a list' {
        $script:DeploymentConfig.smokeTests = @{ apps = 'contoso_Products' }

        { & $checkAction } | Should -Throw "The 'smokeTests' settings have problems:`n- 'smokeTests.apps' must be a list, such as @( ... ), but it's the text 'contoso_Products'."
    }

    It 'should report the problems in the setting' {
        $script:DeploymentConfig.smokeTests = @{ tables = @('Contoso'); app = @('x') }

        { & $checkAction } | Should -Throw "The 'smokeTests' settings have problems:*'smokeTests.app' isn't a known setting*'smokeTests.tables``[0``].name' is 'Contoso'*"
    }

    It 'should report a missing domain with the other problems' {
        $script:DeploymentConfig = @{ smokeTests = @{ tables = @('Contoso') } }

        { & $checkAction } | Should -Throw "The 'smokeTests' settings have problems:*'smokeTests.tables``[0``].name' is 'Contoso'*'smokeTests' needs 'ppEnvironment.domain'*"
    }

    It 'should need the domain, to find the environment' {
        $script:DeploymentConfig = @{ smokeTests = @{ tables = @('contoso_product') } }

        { & $checkAction } | Should -Throw "The 'smokeTests' settings have problems:`n- 'smokeTests' needs 'ppEnvironment.domain', to find the environment to test."
    }
}

Describe 'runPowerPlatformSmokeTests' {

    BeforeEach {
        $script:PowerPlatformWhatIf = $false
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Url = $url; Exists = $true }
        $script:PowerPlatformSmokeTestSettings = @{ Tables = @(@{ name = 'contoso_product'; minimumRecords = 0 }); Apps = @('contoso_Products') }
        Mock Write-Build {}
        Mock Write-Warning {}
    }

    It 'should run the checks, and report each one and the total' {
        Mock Invoke-DataverseSmokeTest { , @((New-Result 'a' $true), (New-Result 'b' $true)) }

        & $runAction

        Should -Invoke Invoke-DataverseSmokeTest -Times 1 -ParameterFilter { $EnvironmentUrl -eq $url -and $Tables[0].name -eq 'contoso_product' -and @($Apps) -join ',' -eq 'contoso_Products' }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Green' -and $Text -eq "Passed: Checked 'a'." }
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "All 2 smoke tests passed in the environment 'contoso-test'" }
    }

    It 'should count a single check as one result' {
        Mock Invoke-DataverseSmokeTest { , @(New-Result 'a' $true) }

        & $runAction

        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "All 1 smoke tests passed in the environment 'contoso-test'" }
    }

    It 'should fail the deployment, and list every failed check' {
        Mock Invoke-DataverseSmokeTest { , @((New-Result 'a' $false), (New-Result 'b' $true), (New-Result 'c' $false)) }

        { & $runAction } | Should -Throw "2 of 3 smoke tests failed in the environment 'contoso-test':`n- Checked 'a'.`n- Checked 'c'."
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Color -eq 'Red' -and $Text -eq "Failed: Checked 'a'." }
    }

    It 'should only warn about failed checks in what-if mode' {
        $script:PowerPlatformWhatIf = $true
        Mock Invoke-DataverseSmokeTest { , @(New-Result 'a' $false) }

        & $runAction

        Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -eq "1 of 1 smoke tests failed in the environment 'contoso-test':`n- Checked 'a'.`nIn what-if mode, the run didn't import the solutions, so a real run may pass." }
    }

    It 'should fail a real run when the environment does not exist' {
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Url = $null; Exists = $false }
        Mock Invoke-DataverseSmokeTest {}

        { & $runAction } | Should -Throw "The environment 'contoso-test' doesn't exist, so the smoke tests can't run."
        Should -Invoke Invoke-DataverseSmokeTest -Times 0
    }

    It 'should not test an environment that a what-if run would create' {
        $script:PowerPlatformWhatIf = $true
        $script:PowerPlatformEnvironment = @{ Domain = 'contoso-test'; Url = $null; Exists = $false }
        Mock Invoke-DataverseSmokeTest {}

        & $runAction

        Should -Invoke Invoke-DataverseSmokeTest -Times 0
        Should -Invoke Write-Build -Times 1 -ParameterFilter { $Text -eq "What-if: the environment 'contoso-test' doesn't exist yet, so the smoke tests can't run" }
    }
}
