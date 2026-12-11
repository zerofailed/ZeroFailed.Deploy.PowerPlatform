# <copyright file="Get-DataverseImportJobReport.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_readImportJobData.ps1

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, [switch] $All) }

    $url = 'https://contoso-test.crm.dynamics.com'
    $jobId = '00000000-0000-0000-0000-000000000021'
    $data = '<importexportxml><entities><entity LocalizedName="Order"><result result="failure" errorcode="0x80044339" errortext="It failed." /></entity></entities></importexportxml>'

    function New-Job {
        param ($CompletedOn = '2026-12-11T10:05:00Z')
        @{ importjobid = $jobId; solutionname = 'Contoso'; progress = 40.0; startedon = '2026-12-11T10:00:00Z'; completedon = $CompletedOn; createdon = '2026-12-11T10:00:00Z'; data = $data }
    }
}

Describe 'Get-DataverseImportJobReport' {

    Context 'By solution' {
        It 'should read the most recent import job of the solution' {
            Mock _invokeDataverseWebApi { New-Job }

            $report = Get-DataverseImportJobReport -EnvironmentUrl $url -SolutionName Contoso

            $report.ImportJobId | Should -Be $jobId
            $report.SolutionName | Should -BeExactly 'Contoso'
            $report.Progress | Should -Be 40
            $report.StartedOn | Should -BeExactly '2026-12-11T10:00:00Z'
            $report.CompletedOn | Should -BeExactly '2026-12-11T10:05:00Z'
            $report.Problems.Count | Should -Be 1
            $report.Problems[0].Name | Should -BeExactly 'Order'
            Should -Invoke _invokeDataverseWebApi -Exactly -Times 1 -ParameterFilter {
                $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
                $Path -eq "importjobs?`$select=importjobid,solutionname,progress,startedon,completedon,createdon,data&`$filter=solutionname%20eq%20%27Contoso%27&`$orderby=createdon desc&`$top=1"
            }
        }

        It 'should only look at the jobs created since a time, in UTC' {
            Mock _invokeDataverseWebApi { New-Job }
            $since = [datetime]::new(2026, 12, 11, 9, 55, 0, [DateTimeKind]::Utc)

            Get-DataverseImportJobReport -EnvironmentUrl $url -SolutionName Contoso -Since $since | Out-Null

            Should -Invoke _invokeDataverseWebApi -Exactly -Times 1 -ParameterFilter {
                $Path -like "*`$filter=solutionname%20eq%20%27Contoso%27%20and%20createdon%20ge%202026-12-11T09%3A55%3A00Z&*"
            }
        }

        It 'should double a quote in the solution name' {
            Mock _invokeDataverseWebApi {}

            Get-DataverseImportJobReport -EnvironmentUrl $url -SolutionName "O'Brien" | Out-Null

            Should -Invoke _invokeDataverseWebApi -Exactly -Times 1 -ParameterFilter { $Path -like '*%27O%27%27Brien%27*' }
        }

        It 'should return $null when the solution has no import job' {
            Mock _invokeDataverseWebApi {}

            Get-DataverseImportJobReport -EnvironmentUrl $url -SolutionName Contoso | Should -BeNullOrEmpty
        }

        It 'should give a job that is still running a CompletedOn of $null, and no problems for empty data' {
            Mock _invokeDataverseWebApi { $job = New-Job -CompletedOn $null; $job.data = ''; $job }

            $report = Get-DataverseImportJobReport -EnvironmentUrl $url -SolutionName Contoso

            $report.CompletedOn | Should -BeNullOrEmpty
            , $report.Problems | Should -BeOfType [object[]]
            $report.Problems.Count | Should -Be 0
        }
    }

    Context 'By ID' {
        It 'should read the import job with that ID' {
            Mock _invokeDataverseWebApi { New-Job }

            $report = Get-DataverseImportJobReport -EnvironmentUrl $url -ImportJobId $jobId

            $report.ImportJobId | Should -Be $jobId
            Should -Invoke _invokeDataverseWebApi -Exactly -Times 1 -ParameterFilter {
                $Path -eq "importjobs($jobId)?`$select=importjobid,solutionname,progress,startedon,completedon,createdon,data" -and !$All
            }
        }

        It 'should return $null when the import job does not exist' {
            Mock _invokeDataverseWebApi { throw "The Dataverse Web API returned 404 for GET $url/api/data/v9.2/importjobs($jobId). importjob With Id = $jobId Does Not Exist (code 0x80040217)" }

            Get-DataverseImportJobReport -EnvironmentUrl $url -ImportJobId $jobId | Should -BeNullOrEmpty
        }

        It 'should throw any other error' {
            Mock _invokeDataverseWebApi { throw "The Dataverse Web API returned 403 for GET $url/api/data/v9.2/importjobs($jobId). Principal user is missing prvReadImportJob privilege (code 0x80040220)" }

            { Get-DataverseImportJobReport -EnvironmentUrl $url -ImportJobId $jobId } | Should -Throw '*returned 403*prvReadImportJob*'
        }
    }
}
