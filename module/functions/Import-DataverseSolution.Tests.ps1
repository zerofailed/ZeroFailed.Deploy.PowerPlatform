# <copyright file="Import-DataverseSolution.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_readSolutionZipManifest.ps1
    . $PSScriptRoot/_getDataverseEnvironmentRoot.ps1
    . $PSScriptRoot/_resolvePowerPlatformChangeMode.ps1
    . $PSScriptRoot/_getPowerPlatformEnvironmentSafety.ps1
    . $PSScriptRoot/_newPowerPlatformChange.ps1

    # Make other functions available for mocking
    function _invokePac { param ([string[]] $Arguments, [switch] $PassThru) }
    function _getDataverseSolution { param ($EnvironmentUrl, $UniqueName) }
    function Get-DataverseImportJobReport { param ($EnvironmentUrl, $SolutionName, $Since) }
    function _getLatestImportJobId { param ($EnvironmentUrl, $SolutionName) }

    Add-Type -AssemblyName System.IO.Compression.FileSystem

    # Creates a solution zip file that holds only 'solution.xml'
    function New-SolutionZip {
        param ([string] $Version = '1.2.0.0', [string] $Managed = '1')
        $path = Join-Path $TestDrive "Contoso_$([guid]::NewGuid()).zip"
        $zip = [IO.Compression.ZipFile]::Open($path, [IO.Compression.ZipArchiveMode]::Create)
        try {
            $writer = [IO.StreamWriter]::new($zip.CreateEntry('solution.xml').Open())
            $writer.Write("<ImportExportXml><SolutionManifest><UniqueName>Contoso</UniqueName><Version>$Version</Version><Managed>$Managed</Managed></SolutionManifest></ImportExportXml>")
            $writer.Dispose()
        }
        finally {
            $zip.Dispose()
        }
        $path
    }

    $url = 'https://contoso-test.crm.dynamics.com'
}

Describe 'Import-DataverseSolution' {

    BeforeEach {
        $zip = New-SolutionZip
        Mock _invokePac {}
        Mock _getDataverseSolution { @{ UniqueName = 'Contoso'; Version = [version]'1.1.0.0'; Managed = $true } }
        Mock Get-DataverseImportJobReport {}
        Mock _getLatestImportJobId { 'job-before' }
        Mock Write-Warning {}
    }

    Context 'Importing' {
        It 'should import the zip with pac, asynchronously, into the environment root' {
            $change = Import-DataverseSolution -Path $zip -EnvironmentUrl "$url/main.aspx"

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter {
                ($Arguments -join ' ') -eq "solution import --environment $url --path $zip --async --max-async-wait-time 60"
            }
            $change.Action | Should -BeExactly 'Update'
            $change.Target | Should -BeExactly "solution 'Contoso'"
            $change.Description | Should -BeExactly 'version 1.1.0.0 to 1.2.0.0, managed'
            $change.Status | Should -BeExactly 'Changed'
        }

        It 'should pass each option to pac' {
            $settings = Join-Path $TestDrive 'settings.json'
            Set-Content -Path $settings -Value '{}'

            Import-DataverseSolution -Path $zip -EnvironmentUrl $url -SettingsFile $settings -Upgrade -ForceOverwrite -SkipLowerVersion -ActivatePlugins -PublishChanges -TimeoutMinutes 90 -AllowDestructive | Out-Null

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter {
                ($Arguments -join ' ') -eq "solution import --environment $url --path $zip --async --max-async-wait-time 90 --settings-file $settings --stage-and-upgrade --force-overwrite --skip-lower-version --activate-plugins --publish-changes"
            }
        }

        It "should record a 'Create' when the environment doesn't have the solution, and not upgrade it" {
            Mock _getDataverseSolution {}

            $change = Import-DataverseSolution -Path $zip -EnvironmentUrl $url -Upgrade

            $change.Action | Should -BeExactly 'Create'
            $change.Description | Should -BeExactly 'version 1.2.0.0, managed'
            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { $Arguments -notcontains '--stage-and-upgrade' }
        }

        It 'should not upgrade an unmanaged solution' {
            $zip = New-SolutionZip -Managed 0

            $change = Import-DataverseSolution -Path $zip -EnvironmentUrl $url -Upgrade

            $change.Description | Should -BeExactly 'version 1.1.0.0 to 1.2.0.0, unmanaged'
            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { $Arguments -notcontains '--stage-and-upgrade' }
        }

        It 'should not upgrade when the environment has version <installed>, or an unmanaged copy' -ForEach @(
            @{ Installed = '1.2.0.0'; Managed = $true }
            @{ Installed = '1.3.0.0'; Managed = $true }
            @{ Installed = '1.1.0.0'; Managed = $false }
        ) {
            Mock _getDataverseSolution { @{ UniqueName = 'Contoso'; Version = [version]$Installed; Managed = $Managed } }

            (Import-DataverseSolution -Path $zip -EnvironmentUrl $url -Upgrade).Description | Should -Not -BeLike '*upgrade*'

            Should -Invoke _invokePac -Exactly -Times 1 -ParameterFilter { $Arguments -notcontains '--stage-and-upgrade' }
        }

        It 'should say in the record that it upgraded the solution' {
            (Import-DataverseSolution -Path $zip -EnvironmentUrl $url -Upgrade).Description | Should -BeExactly "version 1.1.0.0 to 1.2.0.0, managed, upgrade, which deletes the components that 1.2.0.0 doesn't have"
        }
    }

    Context 'Checks before the import' {
        It 'should throw, without importing, when <description>' -ForEach @(
            @{ Description = 'the zip file does not exist'; Arguments = @{ Path = 'missing.zip' }; Expected = "The solution zip file 'missing.zip' doesn't exist." }
            @{ Description = 'the settings file does not exist'; Arguments = @{ SettingsFile = 'missing.json' }; Expected = "The deployment settings file 'missing.json' doesn't exist." }
            @{ Description = 'the URL is not https'; Arguments = @{ EnvironmentUrl = 'http://contoso-test.crm.dynamics.com' }; Expected = '*https*' }
        ) {
            $parameters = @{ Path = $zip; EnvironmentUrl = $url }
            foreach ($key in $Arguments.Keys) { $parameters[$key] = $Arguments[$key] }

            { Import-DataverseSolution @parameters } | Should -Throw $Expected
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It 'should skip the import, and return nothing, when the environment has version <installed> and SkipLowerVersion is set' -ForEach @(
            @{ Installed = '1.2.0.0' }
            @{ Installed = '1.3.0.0' }
        ) {
            Mock _getDataverseSolution { @{ UniqueName = 'Contoso'; Version = [version]$Installed; Managed = $true } }

            Import-DataverseSolution -Path $zip -EnvironmentUrl $url -SkipLowerVersion | Should -BeNullOrEmpty
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It 'should treat <installed> as the same version as 1.2.0.0' -ForEach @(
            @{ Installed = '1.2.0' }
            @{ Installed = '1.2' }
        ) {
            Mock _getDataverseSolution { @{ UniqueName = 'Contoso'; Version = [version]$Installed; Managed = $true } }

            Import-DataverseSolution -Path $zip -EnvironmentUrl $url -SkipLowerVersion | Should -BeNullOrEmpty
        }

        It 'should import the same version again without SkipLowerVersion' {
            Mock _getDataverseSolution { @{ UniqueName = 'Contoso'; Version = [version]'1.2.0.0'; Managed = $true } }

            Import-DataverseSolution -Path $zip -EnvironmentUrl $url | Out-Null

            Should -Invoke _invokePac -Exactly -Times 1
        }
    }

    Context 'Safeguards' {
        It 'should not import in what-if mode, and return the change it would make' {
            $change = Import-DataverseSolution -Path $zip -EnvironmentUrl $url -WhatIfMode

            $change.Status | Should -BeExactly 'WouldChange'
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It 'should throw, without importing, for ForceOverwrite without AllowDestructive' {
            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url -ForceOverwrite } |
                Should -Throw "The deployment can't import the solution 'Contoso' 1.2.0.0 with force-overwrite unless 'PowerPlatformAllowDestructive' is true*"
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It "should record an 'Overwrite' for ForceOverwrite that a real run would stop at, in what-if mode" {
            $change = Import-DataverseSolution -Path $zip -EnvironmentUrl $url -ForceOverwrite -WhatIfMode

            $change.Action | Should -BeExactly 'Overwrite'
            $change.Status | Should -BeExactly 'WouldStop'
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It "should need AllowDestructive for ForceOverwrite even when the environment doesn't have the solution" {
            Mock _getDataverseSolution {}

            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url -ForceOverwrite } | Should -Throw "*unless 'PowerPlatformAllowDestructive' is true*"
            Should -Invoke _invokePac -Exactly -Times 0
        }

        It "should import with ForceOverwrite and AllowDestructive, and record an 'Overwrite'" {
            $change = Import-DataverseSolution -Path $zip -EnvironmentUrl $url -ForceOverwrite -AllowDestructive -Environment @{ isProduction = $true }

            $change.Action | Should -BeExactly 'Overwrite'
            $change.Status | Should -BeExactly 'Changed'
        }
    }

    Context 'When the import fails' {
        BeforeEach {
            Mock _invokePac { throw "'pac solution import' failed with exit code 1:`nError: The import failed." }
        }

        It 'should throw the error from pac, with the components that failed' {
            Mock Get-DataverseImportJobReport {
                [pscustomobject]@{
                    ImportJobId = '00000000-0000-0000-0000-000000000021'; Progress = 40; CompletedOn = '2026-12-11T10:05:00Z'
                    Problems = @(
                        @{ Component = 'entity'; Name = 'Order'; Result = 'failure'; ErrorCode = '0x80044339'; ErrorText = 'It failed.' }
                        @{ Component = 'optionSet'; Name = 'contoso_status'; Result = 'warning'; ErrorCode = ''; ErrorText = 'A label changed.' }
                        @{ Component = 'workflow'; Name = 'Notify owner'; Result = 'failure'; ErrorCode = ''; ErrorText = 'No connection.' }
                    )
                }
            }

            $expected = @(
                "The import of the solution 'Contoso' 1.2.0.0 into $url failed. 'pac solution import' failed with exit code 1:"
                'Error: The import failed.'
                'The import job 00000000-0000-0000-0000-000000000021 stopped at 40%.'
                'These components failed:'
                "  - entity 'Order': It failed. (0x80044339)"
                "  - workflow 'Notify owner': No connection."
            ) -join [Environment]::NewLine
            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } | Should -Throw -ExpectedMessage $expected
        }

        It 'should look for an import job created since a little before the import' {
            $before = [datetime]::UtcNow

            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } | Should -Throw

            Should -Invoke Get-DataverseImportJobReport -Exactly -Times 1 -ParameterFilter {
                $EnvironmentUrl -eq $url -and $SolutionName -eq 'Contoso' -and $Since -ge $before.AddMinutes(-5).AddSeconds(-1) -and $Since -lt $before.AddMinutes(-4)
            }
        }

        It 'should say when the import job is still running' {
            Mock Get-DataverseImportJobReport { [pscustomobject]@{ ImportJobId = 'job-1'; Progress = 75; CompletedOn = $null; Problems = @() } }

            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } |
                Should -Throw '*The import job job-1 is still running, at 75%. Dataverse might still finish it.'
        }

        It 'should say when there is no import job' {
            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } |
                Should -Throw "*Dataverse has no import job for this import, so the import probably didn't start."
        }

        It 'should not report the import job of an earlier import as this one' {
            Mock Get-DataverseImportJobReport { [pscustomobject]@{ ImportJobId = 'job-before'; Progress = 40; CompletedOn = '2026-12-11T10:05:00Z'; Problems = @(@{ Component = 'entity'; Name = 'Order'; Result = 'failure'; ErrorCode = ''; ErrorText = 'Old.' }) } }

            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } |
                Should -Throw "*Dataverse has no import job for this import, so the import probably didn't start."
            Should -Invoke _getLatestImportJobId -Exactly -Times 1 -ParameterFilter { $EnvironmentUrl -eq $url -and $SolutionName -eq 'Contoso' }
        }

        It 'should warn, and still import, when it cannot read the import jobs before the import' {
            Mock _invokePac {}
            Mock _getLatestImportJobId { throw 'The Dataverse Web API returned 403.' }

            $change = Import-DataverseSolution -Path $zip -EnvironmentUrl $url

            $change.Status | Should -BeExactly 'Changed'
            Should -Invoke Write-Warning -Exactly -Times 1 -ParameterFilter { $Message -like "Couldn't read the import jobs of the solution 'Contoso' before the import*403*" }
        }

        It 'should report the import job when the solution had none before' {
            Mock _getLatestImportJobId {}
            Mock Get-DataverseImportJobReport { [pscustomobject]@{ ImportJobId = 'job-1'; Progress = 40; CompletedOn = '2026-12-11T10:05:00Z'; Problems = @() } }

            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } | Should -Throw '*The import job job-1 stopped at 40%.'
        }

        It 'should say that pac failed after the import, when the import job finished with no failed components' {
            Mock Get-DataverseImportJobReport { [pscustomobject]@{ ImportJobId = 'job-1'; Progress = 100; CompletedOn = '2026-12-11T10:05:00Z'; Problems = @(@{ Component = 'optionSet'; Name = 's'; Result = 'warning'; ErrorCode = ''; ErrorText = 'A warning.' }) } }

            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } |
                Should -Throw "*The import job job-1 finished with no failed components, so 'pac' failed after the import, such as when it published the customisations."
        }

        It 'should keep the error from pac when the import job cannot be read' {
            Mock Get-DataverseImportJobReport { throw 'No Azure sign-in.' }

            { Import-DataverseSolution -Path $zip -EnvironmentUrl $url } |
                Should -Throw "*Error: The import failed.*The import job couldn't be read, so the error has no details of the components. No Azure sign-in."
        }
    }
}
