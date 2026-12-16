# <copyright file="Confirm-PowerPlatformDeploymentConfig.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_testConfigValue.ps1
    . $PSScriptRoot/_describeConfigValue.ps1
    . $PSScriptRoot/_isConfigNumber.ps1
    . $PSScriptRoot/_getPowerPlatformConfigSchema.ps1

    $testSchema = @{
        ppThing = @{
            Type = 'Object'
            Properties = @{
                name = @{ Type = 'String'; Required = $true }
                enabled = @{ Type = 'Boolean'; Default = $false }
            }
        }
        ppOther = @{ Type = 'Integer' }
    }
}

Describe 'Confirm-PowerPlatformDeploymentConfig' {

    It 'should return the configuration with the Power Platform settings in their normal form' {
        $config = @{ ppThing = @{ name = 'a'; enabled = 'yes' }; ppOther = '5' }

        $result = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $testSchema

        $result.ppThing.enabled | Should -BeTrue
        $result.ppOther | Should -Be 5
        $result.ppOther | Should -BeOfType [int]
    }

    It 'should keep the other settings, and not check them' {
        $config = @{ azureTenantId = 'not checked'; RequiredConfiguration = @('azureTenantId'); ppOther = 1 }

        $result = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $testSchema

        $result.azureTenantId | Should -Be 'not checked'
        $result.RequiredConfiguration | Should -Be @('azureTenantId')
    }

    It 'should not change the configuration that it was given' {
        $config = @{ ppThing = @{ name = 'a'; enabled = 'yes' } }

        $null = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $testSchema

        $config.ppThing.enabled | Should -Be 'yes'
        $config.ContainsKey('ppOther') | Should -BeFalse
    }

    It 'should give a top-level setting the spelling from the schema' {
        $config = @{ PPTHING = @{ name = 'a' } }

        $result = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $testSchema

        @($result.Keys) -ccontains 'ppThing' | Should -BeTrue
        @($result.Keys) -ccontains 'PPTHING' | Should -BeFalse
    }

    It 'should accept an empty configuration, as when the environment sets no Power Platform settings' {
        $result = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig @{} -Schema $testSchema

        $result.ppThing | Should -BeNullOrEmpty
    }

    It 'should report every problem in one error that names the environment' {
        $config = @{ ppThing = @{ enabled = 'maybe' }; ppOther = 'x' }

        { Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -EnvironmentName test -Schema $testSchema } |
            Should -Throw ("The deployment configuration for the environment 'test' has 3 problems:`n" +
                "- 'ppOther' must be a whole number, but it's the text 'x'.`n" +
                "- 'ppThing.enabled' is the text 'maybe'. It must be true or false, 1 or 0, yes or no, or on or off.`n" +
                "- 'ppThing.name' is required.")
    }

    It 'should say "a problem" for one problem, and work without an environment name' {
        $config = @{ ppOther = 'x' }

        { Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $testSchema } |
            Should -Throw "The deployment configuration for the environment has a problem:`n- 'ppOther' must be a whole number, but it's the text 'x'."
    }

    It 'should report a top-level name that starts with pp but is not in the schema' {
        $config = @{ ppThng = @{ name = 'a' }; ppOther = 1 }

        { Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $testSchema } |
            Should -Throw "The deployment configuration for the environment has a problem:`n- 'ppThng' isn't a known Power Platform setting. The known settings are: ppOther, ppThing."
    }

    It 'should report a top-level name that starts with <prefix> but is not in the schema, and not other names that start with entra, dataverse or data' -ForEach @(
        @{ Prefix = 'entraGroup'; Name = 'entraGroup' }
        @{ Prefix = 'dataverseTeam'; Name = 'dataverseTeam' }
        @{ Prefix = 'applicationUser'; Name = 'applicationUser' }
        @{ Prefix = 'rolePrivilege'; Name = 'rolePrivilegeList' }
    ) {
        $config = @{ $name = @(); ppOther = 1; azureTenantId = 'x'; entraAppRegistrations = @(); dataverseConnection = 'x'; dataLakeUrl = 'x' }

        { Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $testSchema } |
            Should -Throw "The deployment configuration for the environment has a problem:`n- '$name' isn't a known Power Platform setting. The known settings are: ppOther, ppThing."
    }

    It 'should report a top-level name that differs from a setting only by an s at the end, and not other names' {
        $config = @{ ppThings = 1; ppOther = 1; dataTable = @(); dataStorages = @{}; dataStorageAccountName = 'x'; dataTablesFolder = 'x' }
        $schema = @{ ppThing = @{ Type = 'Integer' }; ppOther = @{ Type = 'Integer' }; dataTables = @{ Type = 'Array'; Items = @{ Type = 'String' } }; dataStorage = @{ Type = 'Object'; Properties = @{} } }

        $errors = $null
        try { Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -Schema $schema } catch { $errors = $_.Exception.Message }

        $errors | Should -BeLike "The deployment configuration for the environment has 3 problems:*"
        $errors | Should -BeLike "*- 'dataStorages' isn't a known Power Platform setting.*"
        $errors | Should -BeLike "*- 'dataTable' isn't a known Power Platform setting.*"
        $errors | Should -BeLike "*- 'ppThings' isn't a known Power Platform setting.*"
        $errors | Should -Not -BeLike '*dataStorageAccountName*'
        $errors | Should -Not -BeLike '*dataTablesFolder*'
    }

    It 'should use the extension schema by default' {
        $config = @{ ppEnvironment = @{ domain = 'contoso-test'; type = 'sandbox'; adoptExisting = 'true' } }

        $result = Confirm-PowerPlatformDeploymentConfig -DeploymentConfig $config -EnvironmentName test

        $result.ppEnvironment.type | Should -BeExactly 'Sandbox'
        $result.ppEnvironment.adoptExisting | Should -BeTrue
    }
}
