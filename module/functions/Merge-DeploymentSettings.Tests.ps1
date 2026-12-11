# <copyright file="Merge-DeploymentSettings.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Writes a template like the one that 'pac solution create-settings' writes
    function New-Template {
        param ([object] $Content)
        $path = Join-Path $TestDrive 'deploymentSettings.template.json'
        if ($null -eq $Content) {
            $Content = [ordered]@{
                EnvironmentVariables = @(
                    [ordered]@{ SchemaName = 'contoso_ApiUrl'; Value = '' }
                    [ordered]@{ SchemaName = 'contoso_Region'; Value = '' }
                )
                ConnectionReferences = @(
                    [ordered]@{ LogicalName = 'contoso_dataverse'; ConnectionId = ''; ConnectorId = '/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps' }
                )
            }
        }
        ($Content -is [string] ? $Content : ($Content | ConvertTo-Json -Depth 5)) | Set-Content -Path $path
        $path
    }

    $outputPath = Join-Path $TestDrive 'out/test.json'
}

Describe 'Merge-DeploymentSettings' {

    BeforeEach {
        Remove-Item -Path (Join-Path $TestDrive 'out') -Recurse -Force -ErrorAction Ignore
    }

    It 'should write the values, keeping the connector ID and the names as the template has them' {
        $template = New-Template

        $result = Merge-DeploymentSettings -TemplatePath $template -EnvironmentVariables @{ CONTOSO_APIURL = 'https://api.example.com'; contoso_Region = 'west' } -ConnectionReferences @{ contoso_dataverse = 'abc123' } -OutputPath $outputPath

        $settings = Get-Content -Raw $outputPath | ConvertFrom-Json
        $settings.EnvironmentVariables.SchemaName | Should -Be @('contoso_ApiUrl', 'contoso_Region')
        $settings.EnvironmentVariables.SchemaName[0] | Should -BeExactly 'contoso_ApiUrl'
        $settings.EnvironmentVariables.Value | Should -Be @('https://api.example.com', 'west')
        $settings.ConnectionReferences.LogicalName | Should -Be 'contoso_dataverse'
        $settings.ConnectionReferences.ConnectionId | Should -Be 'abc123'
        $settings.ConnectionReferences.ConnectorId | Should -Be '/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps'
        $result.Path | Should -Be (Convert-Path $outputPath)
        $result.EnvironmentVariables | Should -Be @('contoso_ApiUrl', 'contoso_Region')
        $result.ConnectionReferences | Should -Be @('contoso_dataverse')
        $result.MissingEnvironmentVariables | Should -BeNullOrEmpty
        $result.MissingConnectionReferences | Should -BeNullOrEmpty
    }

    It 'should leave out the items without a value, and report them as missing' {
        $template = New-Template

        $result = Merge-DeploymentSettings -TemplatePath $template -EnvironmentVariables @{ contoso_Region = 'west' } -OutputPath $outputPath

        $settings = Get-Content -Raw $outputPath | ConvertFrom-Json -AsHashtable
        $settings.EnvironmentVariables.SchemaName | Should -Be 'contoso_Region'
        $settings.ConnectionReferences | Should -HaveCount 0
        $result.MissingEnvironmentVariables | Should -Be @('contoso_ApiUrl')
        $result.MissingConnectionReferences | Should -Be @('contoso_dataverse')
    }

    It 'should keep a value that the template already has, unless a parameter replaces it' {
        $template = New-Template -Content @{
            EnvironmentVariables = @(
                @{ SchemaName = 'contoso_ApiUrl'; Value = 'https://default.example.com' }
                @{ SchemaName = 'contoso_Region'; Value = 'north' }
            )
        }

        $result = Merge-DeploymentSettings -TemplatePath $template -EnvironmentVariables @{ contoso_Region = 'west' } -OutputPath $outputPath

        $settings = Get-Content -Raw $outputPath | ConvertFrom-Json
        $settings.EnvironmentVariables.Value | Should -Be @('https://default.example.com', 'west')
        $result.MissingEnvironmentVariables | Should -BeNullOrEmpty
    }

    It 'should write empty lists for a template with no items, or without the lists' -ForEach @(
        @{ Content = '{ "EnvironmentVariables": [], "ConnectionReferences": [] }' }
        @{ Content = '{}' }
    ) {
        $template = New-Template -Content $Content

        $result = Merge-DeploymentSettings -TemplatePath $template -OutputPath $outputPath

        $settings = Get-Content -Raw $outputPath | ConvertFrom-Json -AsHashtable
        $settings.Keys | Should -Be @('EnvironmentVariables', 'ConnectionReferences')
        $settings.EnvironmentVariables | Should -HaveCount 0
        $settings.ConnectionReferences | Should -HaveCount 0
        $result.EnvironmentVariables | Should -HaveCount 0
        $result.MissingConnectionReferences | Should -HaveCount 0
    }

    It 'should replace an existing output file, and write a relative path from the current folder' {
        $template = New-Template
        New-Item -ItemType Directory -Path (Join-Path $TestDrive 'out') | Out-Null
        Set-Content -Path $outputPath -Value 'old'

        Push-Location $TestDrive
        try {
            $result = Merge-DeploymentSettings -TemplatePath $template -OutputPath 'out/test.json'
        }
        finally {
            Pop-Location
        }

        $result.Path | Should -Be (Convert-Path $outputPath)
        (Get-Content -Raw $outputPath | ConvertFrom-Json).EnvironmentVariables | Should -HaveCount 0
    }

    It 'should write to a path on a PowerShell drive' {
        $template = New-Template
        New-PSDrive -Name ZfMergeTest -PSProvider FileSystem -Root $TestDrive | Out-Null
        try {
            $result = Merge-DeploymentSettings -TemplatePath $template -OutputPath 'ZfMergeTest:/out/drive.json'
        }
        finally {
            Remove-PSDrive -Name ZfMergeTest
        }

        $result.Path | Should -Be (Join-Path $TestDrive 'out/drive.json')
        Test-Path (Join-Path $TestDrive 'out/drive.json') | Should -BeTrue
    }

    It 'should throw when a parameter names items that the template does not list' {
        $template = New-Template

        { Merge-DeploymentSettings -TemplatePath $template -EnvironmentVariables @{ contoso_ApiUrl = 'x'; contoso_Zone = 'a'; contoso_Area = 'b' } -OutputPath $outputPath } |
            Should -Throw "-EnvironmentVariables names 'contoso_Area', 'contoso_Zone', but the deployment settings template '*' doesn't list them in 'EnvironmentVariables'. It lists: contoso_ApiUrl, contoso_Region."
        Test-Path $outputPath | Should -BeFalse
    }

    It 'should give the unknown names in the error record' {
        $template = New-Template

        $thrown = { Merge-DeploymentSettings -TemplatePath $template -ConnectionReferences @{ contoso_other = 'x' } -OutputPath $outputPath } | Should -Throw -PassThru

        $thrown.FullyQualifiedErrorId | Should -BeLike 'UnknownDeploymentSettingsName*'
        $thrown.TargetObject.ParameterName | Should -Be 'ConnectionReferences'
        $thrown.TargetObject.Names | Should -Be @('contoso_other')
        $thrown.TargetObject.Known | Should -Be 'It lists: contoso_dataverse.'
    }

    It 'should say so when the template lists no connection references' {
        $template = New-Template -Content '{ "EnvironmentVariables": [] }'

        { Merge-DeploymentSettings -TemplatePath $template -ConnectionReferences @{ contoso_dataverse = 'abc' } -OutputPath $outputPath } |
            Should -Throw "-ConnectionReferences names 'contoso_dataverse', but * doesn't list them in 'ConnectionReferences'. It lists none."
    }

    It 'should throw when a value is <description>' -ForEach @(
        @{ Description = 'empty'; Value = '' }
        @{ Description = 'blank'; Value = '  ' }
        @{ Description = 'null'; Value = $null }
        @{ Description = 'a number'; Value = 5 }
    ) {
        $template = New-Template

        { Merge-DeploymentSettings -TemplatePath $template -ConnectionReferences @{ contoso_dataverse = $Value } -OutputPath $outputPath } |
            Should -Throw "-ConnectionReferences gives 'contoso_dataverse' a value that isn't text, or is blank. Each value must be text."
    }

    It 'should throw when a parameter names an item twice, in different cases' {
        $template = New-Template
        $values = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
        $values.Add('contoso_ApiUrl', 'a')
        $values.Add('CONTOSO_APIURL', 'b')

        { Merge-DeploymentSettings -TemplatePath $template -EnvironmentVariables $values -OutputPath $outputPath } |
            Should -Throw "-EnvironmentVariables names 'CONTOSO_APIURL' more than once, in different cases."
    }

    It 'should throw when the template does not exist' {
        { Merge-DeploymentSettings -TemplatePath (Join-Path $TestDrive 'missing.json') -OutputPath $outputPath } |
            Should -Throw "The deployment settings template '*missing.json' doesn't exist."
    }

    It 'should throw when the output path is a folder' {
        $template = New-Template

        { Merge-DeploymentSettings -TemplatePath $template -OutputPath $TestDrive } |
            Should -Throw "The output path '*' is a folder. It must be the path of the file to write."
    }

    It 'should throw when the template is not valid JSON' {
        $template = New-Template -Content '{ not json'

        { Merge-DeploymentSettings -TemplatePath $template -OutputPath $outputPath } |
            Should -Throw "The deployment settings template '*' isn't valid JSON.*"
    }

    It 'should throw when the template is <description>' -ForEach @(
        @{ Description = 'a list'; Content = '[]' }
        @{ Description = 'empty'; Content = '' }
        @{ Description = 'an object whose list is not a list'; Content = '{ "EnvironmentVariables": {} }' }
    ) {
        $template = New-Template -Content $Content

        { Merge-DeploymentSettings -TemplatePath $template -OutputPath $outputPath } |
            Should -Throw "The file '*' isn't a deployment settings template. It must be an object with lists called 'EnvironmentVariables' and 'ConnectionReferences', as 'pac solution create-settings' writes."
    }

    It 'should throw when an item in the template has <description>' -ForEach @(
        @{ Description = 'no name'; Content = '{ "ConnectionReferences": [ { "ConnectionId": "" } ] }'; Expected = "*has an item in 'ConnectionReferences' without a 'LogicalName'." }
        @{ Description = 'a name that is not text'; Content = '{ "EnvironmentVariables": [ { "SchemaName": 5 } ] }'; Expected = "*has an item in 'EnvironmentVariables' without a 'SchemaName'." }
        @{ Description = 'no object'; Content = '{ "EnvironmentVariables": [ "contoso_ApiUrl" ] }'; Expected = "*has an item in 'EnvironmentVariables' without a 'SchemaName'." }
        @{ Description = 'the same name twice'; Content = '{ "EnvironmentVariables": [ { "SchemaName": "a" }, { "SchemaName": "A" } ] }'; Expected = "*lists 'A' in 'EnvironmentVariables' more than once." }
    ) {
        $template = New-Template -Content $Content

        { Merge-DeploymentSettings -TemplatePath $template -OutputPath $outputPath } | Should -Throw $Expected
    }
}
