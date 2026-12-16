# <copyright file="_findDataverseRecords.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # Make other functions available for mocking
    function _invokeDataverseWebApi { param ($EnvironmentUrl, $Method, $Path, $Body, [switch] $All) }

    $url = 'https://contoso-test.crm11.dynamics.com'
    function New-Id { param ([int] $Number) '00000000-0000-0000-0000-{0:d12}' -f $Number }
}

Describe '_findDataverseRecords' {

    It 'should look the IDs up with the In function, and return the records that exist by their IDs in lowercase' {
        Mock _invokeDataverseWebApi { , @(@{ zfs_productid = (New-Id 1).ToUpperInvariant() }) }

        $found = _findDataverseRecords -EnvironmentUrl $url -EntitySetName 'zfs_products' -PrimaryIdAttribute 'zfs_productid' -Ids (New-Id 1), (New-Id 2), (New-Id 1).ToUpperInvariant()

        $found | Should -BeOfType [hashtable]
        $found.Contains((New-Id 1)) | Should -BeTrue
        $found[(New-Id 1)].zfs_productid | Should -Be (New-Id 1).ToUpperInvariant()
        $found.Count | Should -Be 1
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter {
            $EnvironmentUrl -eq $url -and $Method -eq 'GET' -and $All -and
            $Path -eq "zfs_products?`$select=zfs_productid&`$filter=Microsoft.Dynamics.CRM.In(PropertyName=@p1,PropertyValues=@p2)&@p1='zfs_productid'&@p2=['$(New-Id 1)','$(New-Id 2)']"
        }
    }

    It 'should send 50 IDs in each request' {
        Mock _invokeDataverseWebApi { , @() }

        $null = _findDataverseRecords -EnvironmentUrl $url -EntitySetName 'zfs_products' -PrimaryIdAttribute 'zfs_productid' -Ids (1..101 | ForEach-Object { New-Id $_ })

        Should -Invoke _invokeDataverseWebApi -Times 3
        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like "*@p2=``['$(New-Id 101)'``]" }
    }

    It 'should read the other columns' {
        Mock _invokeDataverseWebApi { , @() }

        $null = _findDataverseRecords -EnvironmentUrl $url -EntitySetName 'zfs_products' -PrimaryIdAttribute 'zfs_productid' -Ids (New-Id 1) -Select 'statecode', 'statuscode'

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like 'zfs_products`?$select=zfs_productid,statecode,statuscode&*' }
    }

    It 'should add another condition' {
        Mock _invokeDataverseWebApi { , @() }

        $null = _findDataverseRecords -EnvironmentUrl $url -EntitySetName 'systemusers' -PrimaryIdAttribute 'systemuserid' -Ids (New-Id 1) -Filter 'isdisabled eq false'

        Should -Invoke _invokeDataverseWebApi -Times 1 -ParameterFilter { $Path -like '*PropertyValues=@p2) and isdisabled eq false&@p1=*' }
    }

    It 'should not call the Web API without IDs' {
        Mock _invokeDataverseWebApi {}

        $found = _findDataverseRecords -EnvironmentUrl $url -EntitySetName 'zfs_products' -PrimaryIdAttribute 'zfs_productid' -Ids @()

        $found.Count | Should -Be 0
        Should -Invoke _invokeDataverseWebApi -Times 0
    }
}
