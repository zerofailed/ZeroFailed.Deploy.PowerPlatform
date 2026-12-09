# <copyright file="_getPowerPlatformConfigSchema.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

function _getPowerPlatformConfigSchema {
    <#
    .SYNOPSIS
        Returns the schema of the settings that this extension reads from each environment's configuration.
    .DESCRIPTION
        Returns a hashtable with one schema for each top-level setting that this extension owns. '_testConfigValue' describes the format of a schema.

        The configuration can hold other top-level settings, such as 'azureTenantId', which other extensions read. The schema doesn't cover them.

        The tasks that read a setting add it here when they're added to the extension. So far, the schema covers 'ppEnvironment'.
    .EXAMPLE
        $schema = _getPowerPlatformConfigSchema
        $schema.ppEnvironment.Properties.type.AllowedValues

        Returns the environment types that the configuration accepts.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param ()

    @{
        ppEnvironment = @{
            Type = 'Object'
            Properties = @{
                displayName = @{ Type = 'String' }
                domain = @{
                    Type = 'String'
                    Required = $true
                    Pattern = '[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?'
                    PatternDescription = '1 to 63 lowercase letters, digits and hyphens, with no hyphen at the start or end, such as ''contoso-dev'''
                }
                # The types from 'pac admin create', without the types for Microsoft Teams and for trials of paid subscriptions
                type = @{ Type = 'String'; Required = $true; AllowedValues = @('Sandbox', 'Production', 'Developer', 'Trial') }
                region = @{
                    Type = 'String'
                    Pattern = '[a-z]+'
                    PatternDescription = 'a region name in lowercase letters, such as ''unitedstates'', ''europe'' or ''unitedkingdom'''
                }
                # A language code (LCID), such as 1033 for English (United States)
                language = @{ Type = 'Integer'; Minimum = 1 }
                currency = @{
                    Type = 'String'
                    Pattern = '[A-Z]{3}'
                    PatternDescription = 'a three-letter currency code in capitals, such as ''USD'', ''EUR'' or ''GBP'''
                }
                managed = @{ Type = 'Boolean' }
                auditEnabled = @{ Type = 'Boolean' }
                isProduction = @{ Type = 'Boolean'; Default = $false }
                adoptExisting = @{ Type = 'Boolean'; Default = $false }
            }
            Rules = @(
                {
                    param ($environment)
                    if ($environment.type -eq 'Production' -and !$environment.isProduction) {
                        "'ppEnvironment.isProduction' must be true, because 'ppEnvironment.type' is 'Production'. The deployment's production safeguards depend on it."
                    }
                }
                {
                    param ($environment)
                    if (!$environment.adoptExisting) {
                        foreach ($name in 'displayName', 'region', 'language', 'currency') {
                            if ($null -eq $environment[$name]) {
                                "'ppEnvironment.$name' is required, because the deployment creates the environment if it doesn't exist. Set it, or set 'ppEnvironment.adoptExisting' to true to use an environment that already exists."
                            }
                        }
                    }
                }
            )
        }
    }
}
