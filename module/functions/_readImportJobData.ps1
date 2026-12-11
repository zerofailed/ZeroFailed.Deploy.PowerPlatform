# <copyright file="_readImportJobData.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _readImportJobData {
    <#
    .SYNOPSIS
        Reads the components that failed, or gave a warning, from the XML in an import job's 'data' column.
    .DESCRIPTION
        Dataverse records the result of each component of a solution import in the 'data' column of the import job, as XML. Each component is an element, such as 'entity' or 'optionSet', with a 'result' child element:

        ```xml
        <entity id="{...}" name="contoso_product" LocalizedName="Product" processed="true">
          <result result="failure" errorcode="0x80044339" errortext="..." datetime="..." />
        </entity>
        ```

        The function returns one hashtable for each 'result' element whose 'result' attribute isn't 'success', in document order, with these keys:

        - Component: the name of the component's element, such as 'entity'.
        - Name: the component's 'LocalizedName' attribute, else its 'name' or 'id' attribute, else the text of its 'UniqueName' child element, else an empty string.
        - Result: the 'result' attribute, such as 'failure' or 'warning'.
        - ErrorCode: the 'errorcode' attribute, or an empty string.
        - ErrorText: the 'errortext' attribute, or an empty string.

        The function doesn't depend on the names of the component elements, so it reads components that this help doesn't list. It returns nothing for empty data, and throws for data that isn't XML.
    .PARAMETER Data
        The 'data' column of the import job.
    .EXAMPLE
        _readImportJobData -Data $importJob['data'] | Where-Object Result -eq 'failure'

        Returns the components that failed.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowNull()]
        [string] $Data
    )

    if (!$Data.Trim()) {
        return
    }

    $xml = [xml]::new()
    try {
        $xml.LoadXml($Data)
    }
    catch [System.Xml.XmlException] {
        throw "The import job's data isn't valid XML. $($_.Exception.Message)"
    }

    foreach ($result in $xml.SelectNodes('//result[@result]')) {
        $outcome = $result.GetAttribute('result')
        if ($outcome -eq 'success') {
            continue
        }

        $component = $result.ParentNode
        $name = @(
            $component.GetAttribute('LocalizedName')
            $component.GetAttribute('name')
            $component.GetAttribute('id')
            "$($component.SelectSingleNode('UniqueName').InnerText)"
        ) | Where-Object { $_ } | Select-Object -First 1

        @{
            Component = $component.LocalName
            Name = "$name"
            Result = $outcome
            ErrorCode = $result.GetAttribute('errorcode')
            ErrorText = $result.GetAttribute('errortext')
        }
    }
}
