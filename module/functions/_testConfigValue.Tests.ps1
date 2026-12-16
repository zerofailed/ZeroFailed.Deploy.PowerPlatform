# <copyright file="_testConfigValue.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
    . $PSScriptRoot/_describeConfigValue.ps1
    . $PSScriptRoot/_isConfigNumber.ps1

    function Test-Value {
        param ($Value, [hashtable] $Schema, [string] $Path = 'setting')
        $script:errors = [System.Collections.Generic.List[string]]::new()
        $script:result = _testConfigValue -Value $Value -Schema $Schema -Path $Path -Errors $script:errors
    }
}

Describe '_testConfigValue' {

    Context 'Missing values' {
        It 'should treat <Description> as missing' -ForEach @(
            @{ Description = '$null'; Value = $null }
            @{ Description = 'an empty string'; Value = '' }
            @{ Description = 'a string of spaces'; Value = '   ' }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'String'; Required = $true }

            $errors | Should -Be @("'setting' is required.")
            $result | Should -BeNullOrEmpty
        }

        It 'should return the default for a missing value that is not required' {
            Test-Value -Value $null -Schema @{ Type = 'Boolean'; Default = $false }

            $errors | Should -BeNullOrEmpty
            $result | Should -BeFalse
            $result | Should -BeOfType [bool]
        }

        It 'should return a list default as a list, even with <Count> items' -ForEach @(
            @{ Count = 0; Default = @() }
            @{ Count = 1; Default = @('a') }
        ) {
            Test-Value -Value $null -Schema @{ Type = 'Array'; Items = @{ Type = 'String' }; Default = $Default }

            $errors | Should -BeNullOrEmpty
            , $result | Should -BeOfType [object[]]
            $result | Should -HaveCount $Count
        }

        It 'should return $null for a missing value with no default' {
            Test-Value -Value '' -Schema @{ Type = 'String' }

            $errors | Should -BeNullOrEmpty
            $result | Should -BeNullOrEmpty
        }
    }

    Context 'Strings' {
        It 'should return a valid string as it is' {
            Test-Value -Value 'contoso' -Schema @{ Type = 'String' }

            $errors | Should -BeNullOrEmpty
            $result | Should -BeExactly 'contoso'
        }

        It 'should remove spaces and line breaks from either end, before checking the pattern' {
            Test-Value -Value " contoso-dev`n" -Schema @{ Type = 'String'; Pattern = '[a-z-]+'; PatternDescription = 'letters' }

            $errors | Should -BeNullOrEmpty
            $result | Should -BeExactly 'contoso-dev'
        }

        It 'should remove spaces from either end of an allowed value' {
            Test-Value -Value "Sandbox`n" -Schema @{ Type = 'String'; AllowedValues = @('Sandbox') }

            $errors | Should -BeNullOrEmpty
            $result | Should -BeExactly 'Sandbox'
        }

        It 'should reject a value that is not text' {
            Test-Value -Value 42 -Schema @{ Type = 'String' }

            $errors | Should -Be @("'setting' must be text, but it's the number 42.")
        }

        It 'should return the allowed value with the spelling from the schema' {
            Test-Value -Value 'sandbox' -Schema @{ Type = 'String'; AllowedValues = @('Sandbox', 'Production') }

            $errors | Should -BeNullOrEmpty
            $result | Should -BeExactly 'Sandbox'
        }

        It 'should reject a value that is not allowed, and list the allowed values' {
            Test-Value -Value 'Teams' -Schema @{ Type = 'String'; AllowedValues = @('Sandbox', 'Production') }

            $errors | Should -Be @("'setting' is 'Teams'. It must be one of: Sandbox, Production.")
        }

        It 'should reject a value that does not match the whole pattern, with case' -ForEach @(
            @{ Value = 'Contoso' }
            @{ Value = 'contoso!' }
            @{ Value = 'x contoso' }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'String'; Pattern = '[a-z]+'; PatternDescription = 'lowercase letters' }

            $errors | Should -Be @("'setting' is '$Value'. It must be lowercase letters.")
        }

        It 'should accept a value that matches the pattern' {
            Test-Value -Value 'contoso' -Schema @{ Type = 'String'; Pattern = '[a-z]+|[0-9]+'; PatternDescription = 'letters' }

            $errors | Should -BeNullOrEmpty
            $result | Should -Be 'contoso'
        }

        It 'should apply the pattern to the whole value when it has alternatives' {
            Test-Value -Value 'abc123' -Schema @{ Type = 'String'; Pattern = '[a-z]+|[0-9]+'; PatternDescription = 'letters or digits' }

            $errors | Should -Be @("'setting' is 'abc123'. It must be letters or digits.")
        }

        It 'should reject a value that is too long' {
            Test-Value -Value 'abcdef' -Schema @{ Type = 'String'; MaxLength = 5 }

            $errors | Should -Be @("'setting' has 6 characters. It can have at most 5.")
        }
    }

    Context 'Integers' {
        It 'should accept <Description>' -ForEach @(
            @{ Description = 'an int'; Value = 1033 }
            @{ Description = 'a long'; Value = [long] 1033 }
            @{ Description = 'digits as text'; Value = '1033' }
            @{ Description = 'digits with spaces'; Value = ' 1033 ' }
            @{ Description = 'a whole double'; Value = 1033.0 }
            @{ Description = 'a whole decimal'; Value = [decimal] 1033 }
            @{ Description = 'an unsigned int'; Value = [uint32] 1033 }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'Integer' }

            $errors | Should -BeNullOrEmpty
            $result | Should -Be 1033
            $result | Should -BeOfType [int]
        }

        It 'should reject <Description>' -ForEach @(
            @{ Description = 'text that is not a number'; Value = 'English'; Expected = "the text 'English'" }
            @{ Description = 'a decimal number'; Value = 10.5; Expected = 'the number 10.5' }
            @{ Description = 'decimal digits as text'; Value = '10.5'; Expected = "the text '10.5'" }
            @{ Description = 'a Boolean'; Value = $true; Expected = '$true' }
            @{ Description = 'a character'; Value = [char] 'a'; Expected = 'a value of type Char' }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'Integer' }

            $errors | Should -Be @("'setting' must be a whole number, but it's $Expected.")
        }

        It 'should reject a number outside the range' -ForEach @(
            @{ Value = 0 }
            @{ Value = 11 }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'Integer'; Minimum = 1; Maximum = 10 }

            $errors | Should -Be @("'setting' is $Value. It must be from 1 to 10.")
        }

        It 'should reject a number too big for an int' {
            Test-Value -Value '3000000000' -Schema @{ Type = 'Integer'; Minimum = 1 }

            $errors | Should -Be @("'setting' is 3000000000. It must be from 1 to $([int]::MaxValue).")
        }
    }

    Context 'Booleans' {
        It 'should convert <Value> to <Expected>' -ForEach @(
            @{ Value = $true; Expected = $true }
            @{ Value = $false; Expected = $false }
            @{ Value = 'true'; Expected = $true }
            @{ Value = 'False'; Expected = $false }
            @{ Value = ' YES '; Expected = $true }
            @{ Value = 'off'; Expected = $false }
            @{ Value = '1'; Expected = $true }
            @{ Value = '0'; Expected = $false }
            @{ Value = 1; Expected = $true }
            @{ Value = 0; Expected = $false }
            @{ Value = 1.0; Expected = $true }
            @{ Value = [byte] 0; Expected = $false }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'Boolean' }

            $errors | Should -BeNullOrEmpty
            $result | Should -Be $Expected
            $result | Should -BeOfType [bool]
        }

        It 'should reject <Description>' -ForEach @(
            @{ Description = 'other text'; Value = 'maybe'; Expected = "the text 'maybe'" }
            @{ Description = 'a number other than 0 or 1'; Value = 2; Expected = 'the number 2' }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'Boolean' }

            $errors | Should -Be @("'setting' is $Expected. It must be true or false, 1 or 0, yes or no, or on or off.")
        }
    }

    Context 'Objects' {
        BeforeAll {
            $schema = @{
                Type = 'Object'
                Properties = @{
                    name = @{ Type = 'String'; Required = $true }
                    enabled = @{ Type = 'Boolean'; Default = $false }
                }
            }
        }

        It 'should return a hashtable with the spelling from the schema, and defaults for missing settings' {
            Test-Value -Value @{ NAME = 'a' } -Schema $schema -Path 'thing'

            $errors | Should -BeNullOrEmpty
            $result | Should -BeOfType [hashtable]
            $result.ContainsKey('enabled') | Should -BeTrue
            @($result.Keys | Sort-Object) | Should -BeExactly @('enabled', 'name')
            $result.name | Should -Be 'a'
            $result.enabled | Should -BeFalse
        }

        It 'should accept an ordered hashtable' {
            Test-Value -Value ([ordered]@{ name = 'a'; enabled = 'yes' }) -Schema $schema -Path 'thing'

            $errors | Should -BeNullOrEmpty
            $result.enabled | Should -BeTrue
        }

        It 'should reject a value that is not a hashtable' {
            Test-Value -Value 'a' -Schema $schema -Path 'thing'

            $errors | Should -Be @("'thing' must be a hashtable, such as @{ ... }, but it's the text 'a'.")
        }

        It 'should read text as the setting that ShortForm names' {
            $short = $schema.Clone()
            $short.ShortForm = 'name'

            Test-Value -Value ' account ' -Schema $short -Path 'thing'

            $errors | Should -BeNullOrEmpty
            $result.name | Should -BeExactly 'account'
            $result.enabled | Should -BeFalse
        }

        It 'should say that text is allowed when a value with a ShortForm is the wrong type' {
            $short = $schema.Clone()
            $short.ShortForm = 'name'

            Test-Value -Value 3 -Schema $short -Path 'thing'

            $errors | Should -Be @("'thing' must be text or a hashtable, such as @{ name = ... }, but it's the number 3.")
        }

        It 'should check every setting of an object that has a setting named keys' {
            Test-Value -Value @{ keys = 1; name = 'a' } -Schema $schema -Path 'thing'

            $errors | Should -Be @("'thing.keys' isn't a known setting. The known settings are: enabled, name.")
            $result.name | Should -Be 'a'
        }

        It 'should report an unknown setting, and list the known settings' {
            Test-Value -Value @{ name = 'a'; enabeld = $true } -Schema $schema -Path 'thing'

            $errors | Should -Be @("'thing.enabeld' isn't a known setting. The known settings are: enabled, name.")
        }

        It 'should report every problem, with the path of each setting' {
            Test-Value -Value @{ enabled = 'maybe'; other = 1 } -Schema $schema -Path 'thing'

            $errors | Should -HaveCount 3
            $errors | Should -Contain "'thing.other' isn't a known setting. The known settings are: enabled, name."
            $errors | Should -Contain "'thing.enabled' is the text 'maybe'. It must be true or false, 1 or 0, yes or no, or on or off."
            $errors | Should -Contain "'thing.name' is required."
        }

        It 'should run the rules on the normal form of the object' {
            $ruleSchema = $schema.Clone()
            $ruleSchema.Rules = @(
                { param ($thing) if ($thing.enabled -is [bool] -and $thing.enabled) { "'thing.enabled' is $($thing.enabled)." } }
                { param ($thing) }
            )

            Test-Value -Value @{ name = 'a'; enabled = 'on' } -Schema $ruleSchema -Path 'thing'

            $errors | Should -Be @("'thing.enabled' is True.")
        }

        It 'should add every message that a rule returns' {
            $ruleSchema = $schema.Clone()
            $ruleSchema.Rules = @({ param ($thing) 'first'; 'second' })

            Test-Value -Value @{ name = 'a' } -Schema $ruleSchema -Path 'thing'

            $errors | Should -Be @('first', 'second')
        }

        It 'should not run the rules when a setting has an error' {
            $ruleSchema = $schema.Clone()
            $ruleSchema.Rules = @({ param ($thing) 'rule ran' })

            Test-Value -Value @{ enabled = $true } -Schema $ruleSchema -Path 'thing'

            $errors | Should -Be @("'thing.name' is required.")
        }

        It 'should run the rules when the only problem is an unknown name' {
            $ruleSchema = $schema.Clone()
            $ruleSchema.Rules = @({ param ($thing) 'rule ran' })

            Test-Value -Value @{ name = 'a'; nmae = 'b' } -Schema $ruleSchema -Path 'thing'

            $errors | Should -Be @("'thing.nmae' isn't a known setting. The known settings are: enabled, name.", 'rule ran')
        }

        It 'should not count errors from before the object when it decides whether to run the rules' {
            $ruleSchema = $schema.Clone()
            $ruleSchema.Rules = @({ param ($thing) 'rule ran' })
            $errors = [System.Collections.Generic.List[string]]::new()
            $errors.Add('an earlier error')

            $null = _testConfigValue -Value @{ name = 'a' } -Schema $ruleSchema -Path 'thing' -Errors $errors

            $errors | Should -Be @('an earlier error', 'rule ran')
        }
    }

    Context 'Arrays' {
        It 'should run the rules on the normal form of the list' {
            $listSchema = @{ Type = 'Array'; Items = @{ Type = 'Integer' }; Rules = @({ param ($list) "the list has $($list.Count) items, and the first is $($list[0].GetType().Name)" }) }

            Test-Value -Value @('1') -Schema $listSchema -Path 'list'

            $errors | Should -Be @('the list has 1 items, and the first is Int32')
        }

        It 'should not run the rules when an item has an error' {
            $listSchema = @{ Type = 'Array'; Items = @{ Type = 'Integer' }; Rules = @({ param ($list) 'rule ran' }) }

            Test-Value -Value @('1', 'x') -Schema $listSchema -Path 'list'

            $errors | Should -Be @("'list[1]' must be a whole number, but it's the text 'x'.")
        }

        It 'should check each item, and give its index in the path' {
            Test-Value -Value @('1', 'x', 3) -Schema @{ Type = 'Array'; Items = @{ Type = 'Integer' } } -Path 'list'

            $errors | Should -Be @("'list[1]' must be a whole number, but it's the text 'x'.")
            $result | Should -HaveCount 3
            $result[0] | Should -Be 1
            $result[2] | Should -Be 3
        }

        It 'should keep a list of one item as a list' {
            Test-Value -Value @('a') -Schema @{ Type = 'Array'; Items = @{ Type = 'String' } } -Path 'list'

            $errors | Should -BeNullOrEmpty
            , $result | Should -BeOfType [object[]]
            $result | Should -HaveCount 1
        }

        It 'should keep an empty list as a list' {
            Test-Value -Value @() -Schema @{ Type = 'Array'; Items = @{ Type = 'String' } } -Path 'list'

            $errors | Should -BeNullOrEmpty
            , $result | Should -BeOfType [object[]]
            $result | Should -HaveCount 0
        }

        It 'should reject <Description>' -ForEach @(
            @{ Description = 'text'; Value = 'a'; Expected = "the text 'a'" }
            @{ Description = 'a hashtable'; Value = @{ a = 1 }; Expected = 'a hashtable' }
            @{ Description = 'a number'; Value = 5; Expected = 'the number 5' }
        ) {
            Test-Value -Value $Value -Schema @{ Type = 'Array'; Items = @{ Type = 'String' } } -Path 'list'

            $errors | Should -Be @("'list' must be a list, such as @( ... ), but it's $Expected.")
        }
    }

    Context 'Maps' {
        BeforeAll {
            $schema = @{
                Type = 'Map'
                KeySchema = @{ Type = 'String'; Pattern = '[a-z]+'; PatternDescription = 'lowercase letters' }
                Items = @{ Type = 'Integer'; Required = $true }
            }
        }

        It 'should return a hashtable with each key trimmed and each value in its normal form' {
            Test-Value -Value ([ordered]@{ ' a ' = '1'; b = 2 }) -Schema $schema -Path 'map'

            $errors | Should -BeNullOrEmpty
            $result | Should -BeOfType [hashtable]
            @($result.Keys | Sort-Object) | Should -BeExactly @('a', 'b')
            $result.a | Should -Be 1
            $result.a | Should -BeOfType [int]
        }

        It 'should accept an empty map' {
            Test-Value -Value @{} -Schema $schema -Path 'map'

            $errors | Should -BeNullOrEmpty
            $result.Count | Should -Be 0
        }

        It 'should check each key and each value, and report every problem' {
            Test-Value -Value @{ A = 'x'; b = 'x'; c = $null; ' ' = 'x' } -Schema $schema -Path 'map'

            $errors | Should -HaveCount 4
            $errors | Should -Contain "'map' has the key 'A'. Each key must be lowercase letters."
            $errors | Should -Contain "'map' has an empty key."
            $errors | Should -Contain "'map['b']' must be a whole number, but it's the text 'x'."
            $errors | Should -Contain "'map['c']' is required."
        }

        It 'should check every key of a map that has a key named keys' {
            Test-Value -Value @{ keys = 1; B = 2 } -Schema $schema -Path 'map'

            $errors | Should -Be @("'map' has the key 'B'. Each key must be lowercase letters.")
            $result.keys | Should -Be 1
        }

        It 'should reject a key that is the same as another once trimmed' {
            Test-Value -Value ([ordered]@{ 'a' = 1; 'a ' = 2 }) -Schema $schema -Path 'map'

            $errors | Should -Be @("'map' has the key 'a' more than once.")
        }

        It 'should reject a value that is not a hashtable' {
            Test-Value -Value @(1) -Schema $schema -Path 'map'

            $errors | Should -Be @("'map' must be a hashtable, such as @{ ... }, but it's a list.")
        }

        It 'should throw for a Map schema without <Missing>' -ForEach @(
            @{ Missing = 'Items'; Schema = @{ Type = 'Map'; KeySchema = @{ Type = 'String' } } }
            @{ Missing = 'a KeySchema'; Schema = @{ Type = 'Map'; Items = @{ Type = 'String' } } }
            @{ Missing = 'a String KeySchema'; Schema = @{ Type = 'Map'; KeySchema = @{ Type = 'Integer' }; Items = @{ Type = 'String' } } }
        ) {
            { Test-Value -Value @{ a = 'b' } -Schema $Schema -Path 'map' } | Should -Throw "The schema for 'map' has the type 'Map', but no Items, or a KeySchema that isn't a String."
        }
    }

    It 'should throw for an Array schema with no Items' {
        { Test-Value -Value @('a') -Schema @{ Type = 'Array' } -Path 'list' } | Should -Throw "The schema for 'list' has the type 'Array', but no Items."
    }

    It 'should apply a MaxLength of 0' {
        Test-Value -Value 'a' -Schema @{ Type = 'String'; MaxLength = 0 }

        $errors | Should -Be @("'setting' has 1 characters. It can have at most 0.")
    }

    It 'should throw for a schema with an unknown type' {
        { Test-Value -Value 'a' -Schema @{ Type = 'Date' } } | Should -Throw "The schema for 'setting' has the type 'Date'. It must be String, Integer, Boolean, Object, Array or Map."
    }
}
