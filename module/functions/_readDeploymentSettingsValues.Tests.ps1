# <copyright file="_readDeploymentSettingsValues.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    function New-ValuesFile {
        param ([string] $Content)
        $path = Join-Path $TestDrive 'test.json'
        Set-Content -Path $path -Value $Content
        $path
    }
}

Describe '_readDeploymentSettingsValues' {

    It 'should return the values of each solution, matching names without regard to case' {
        $path = New-ValuesFile @'
{
  "Contoso": {
    "environmentVariables": { "contoso_ApiUrl": "https://api.example.com" },
    "ConnectionReferences": { "contoso_dataverse": "abc123" }
  },
  "Fabrikam": {
    "environmentVariables": {}
  }
}
'@

        $result = _readDeploymentSettingsValues -Path $path

        $result.Keys | Sort-Object | Should -Be @('Contoso', 'Fabrikam')
        $result['contoso'].EnvironmentVariables['CONTOSO_APIURL'] | Should -Be 'https://api.example.com'
        $result['Contoso'].ConnectionReferences['contoso_dataverse'] | Should -Be 'abc123'
        $result['Fabrikam'].EnvironmentVariables.Count | Should -Be 0
        $result['Fabrikam'].ConnectionReferences.Count | Should -Be 0
    }

    It 'should return no solutions for an empty object' {
        $result = _readDeploymentSettingsValues -Path (New-ValuesFile '{}')

        $result.Count | Should -Be 0
    }

    It 'should throw when the file is not valid JSON' {
        { _readDeploymentSettingsValues -Path (New-ValuesFile '{ nope') } | Should -Throw "The deployment settings file '*test.json' isn't valid JSON.*"
    }

    It 'should throw when the file does not exist' {
        { _readDeploymentSettingsValues -Path (Join-Path $TestDrive 'missing.json') } | Should -Throw "The deployment settings file '*missing.json' doesn't exist."
    }

    It 'should throw when the file holds <description>' -ForEach @(
        @{ Description = 'a list'; Content = '[]' }
        @{ Description = 'nothing'; Content = '' }
    ) {
        { _readDeploymentSettingsValues -Path (New-ValuesFile $Content) } | Should -Throw "The deployment settings file '*' must hold a JSON object, with a property for each solution."
    }

    It 'should list every problem in the file' {
        $path = New-ValuesFile @'
{
  "Contoso": {
    "environmentVariables": { "a": "", "b": 5, "c": null, "d": "ok", "D": "again", "e": "  " },
    "connectionReferences": [],
    "connectionreferences": {},
    "flows": {}
  },
  "CONTOSO": {},
  "Fabrikam": "values",
  "Northwind": {
    "connectionReferences": { "n": "x" },
    "connectionreferences": { "m": "y" }
  }
}
'@

        $thrown = { _readDeploymentSettingsValues -Path $path } | Should -Throw -PassThru

        $lines = $thrown.Exception.Message -split "`n"
        $lines[0] | Should -BeLike "The deployment settings file '*test.json' has problems:"
        $lines | Select-Object -Skip 1 | Should -Be @(
            "- 'Contoso.environmentVariables.a' must be text, and not blank."
            "- 'Contoso.environmentVariables.b' must be text, and not blank."
            "- 'Contoso.environmentVariables.c' must be text, and not blank."
            "- 'Contoso.environmentVariables.D' appears more than once, in different cases."
            "- 'Contoso.environmentVariables.e' must be text, and not blank."
            "- 'Contoso.connectionReferences' must be an object, with a property for each name."
            "- 'Contoso.connectionreferences' appears more than once, in different cases."
            "- 'Contoso.flows' isn't a known setting. A solution can have 'environmentVariables' and 'connectionReferences'."
            "- 'CONTOSO' appears more than once, in different cases."
            "- 'Fabrikam' must be an object, with 'environmentVariables' and 'connectionReferences'."
            "- 'Northwind.connectionreferences' appears more than once, in different cases."
        )
    }
}
