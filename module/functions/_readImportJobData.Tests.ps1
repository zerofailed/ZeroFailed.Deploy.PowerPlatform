# <copyright file="_readImportJobData.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')

    # A sample of the XML that Dataverse writes to an import job's 'data' column, for an import that failed.
    # The names and messages are invented.
    $failedImportData = @'
<importexportxml start="134110000000000000" stop="134110000600000000" progress="40" processed="true">
  <solutionManifests>
    <solutionManifest languagecode="1033" id="Contoso" LocalizedName="Contoso" processed="true">
      <UniqueName>Contoso</UniqueName>
      <Version>1.2.0.0</Version>
      <Managed>1</Managed>
      <result result="success" errorcode="0" errortext="" datetime="10:00:00.00" datetimeticks="134110000000000000" />
    </solutionManifest>
  </solutionManifests>
  <entities>
    <entity id="{00000000-0000-0000-0000-000000000011}" name="contoso_product" LocalizedName="Product" processed="true">
      <result result="success" errorcode="0" errortext="" datetime="10:01:00.00" datetimeticks="134110000100000000" />
    </entity>
    <entity id="{00000000-0000-0000-0000-000000000012}" name="contoso_order" LocalizedName="Order" processed="true">
      <result result="failure" errorcode="0x80044339" errortext="The attribute contoso_total can't be changed from Money to Decimal." datetime="10:02:00.00" datetimeticks="134110000200000000" />
    </entity>
  </entities>
  <optionSets>
    <optionSet id="contoso_status" processed="true">
      <result result="warning" errorcode="" errortext="An option label was replaced." datetime="10:03:00.00" datetimeticks="134110000300000000" />
    </optionSet>
  </optionSets>
  <workflows>
    <workflow name="Notify owner" processed="true">
      <result result="failure" errorcode="0x80045002" errortext="The connection reference isn't set." datetime="10:04:00.00" datetimeticks="134110000400000000" />
    </workflow>
  </workflows>
</importexportxml>
'@
}

Describe '_readImportJobData' {

    It 'should return the components that failed or gave a warning, in document order' {
        $problems = @(_readImportJobData -Data $failedImportData)

        $problems.Count | Should -Be 3
        $problems[0].Component | Should -BeExactly 'entity'
        $problems[0].Name | Should -BeExactly 'Order'
        $problems[0].Result | Should -BeExactly 'failure'
        $problems[0].ErrorCode | Should -BeExactly '0x80044339'
        $problems[0].ErrorText | Should -BeExactly "The attribute contoso_total can't be changed from Money to Decimal."
        $problems[1].Component | Should -BeExactly 'optionSet'
        $problems[1].Result | Should -BeExactly 'warning'
        $problems[1].ErrorCode | Should -BeExactly ''
        $problems[2].Component | Should -BeExactly 'workflow'
    }

    It 'should name the component by <description>' -ForEach @(
        @{ Description = 'its LocalizedName'; Element = '<entity LocalizedName="Order" name="contoso_order" id="1"><result result="failure" /></entity>'; Expected = 'Order' }
        @{ Description = 'its name, without a LocalizedName'; Element = '<workflow name="Notify owner" id="1"><result result="failure" /></workflow>'; Expected = 'Notify owner' }
        @{ Description = 'its id, without a name'; Element = '<optionSet id="contoso_status"><result result="failure" /></optionSet>'; Expected = 'contoso_status' }
        @{ Description = 'its UniqueName element, without attributes'; Element = '<solutionManifest><UniqueName>Contoso</UniqueName><result result="failure" /></solutionManifest>'; Expected = 'Contoso' }
        @{ Description = 'an empty string, without any of them'; Element = '<node><result result="failure" /></node>'; Expected = '' }
    ) {
        $problem = _readImportJobData -Data "<importexportxml>$Element</importexportxml>"

        $problem.Name | Should -BeExactly $Expected
    }

    It 'should return nothing for an import that succeeded' {
        $data = '<importexportxml><entities><entity name="a"><result result="success" /></entity></entities></importexportxml>'

        _readImportJobData -Data $data | Should -BeNullOrEmpty
    }

    It 'should return nothing for <description>' -ForEach @(
        @{ Description = 'empty data'; Data = '' }
        @{ Description = 'blank data'; Data = '  ' }
        @{ Description = 'no data'; Data = $null }
    ) {
        _readImportJobData -Data $Data | Should -BeNullOrEmpty
    }

    It 'should throw for data that is not XML' {
        { _readImportJobData -Data '<importexportxml>' } | Should -Throw "The import job's data isn't valid XML.*"
    }
}
