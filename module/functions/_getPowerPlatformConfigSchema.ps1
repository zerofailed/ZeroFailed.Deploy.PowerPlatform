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

        The tasks that read a setting add it here when they're added to the extension. So far, the schema covers 'ppEnvironment', 'ppBillingPolicy' and 'ppSolutions'.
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
                # Days to keep audit logs, from 1 to 365000, or -1 to keep them forever, as in the organization's 'auditretentionperiodv2'
                auditRetentionDays = @{ Type = 'Integer'; Minimum = -1; Maximum = 365000 }
                auditUserAccess = @{ Type = 'Boolean' }
                url = @{
                    Type = 'String'
                    Pattern = 'https://[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+/?'
                    PatternDescription = 'the https URL of the environment, with no path, such as ''https://contoso-test.crm11.dynamics.com'''
                }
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
                    if ($environment.url -and $environment.domain -and $environment.url -notlike "https://$($environment.domain).*") {
                        "'ppEnvironment.url' must start with 'https://$($environment.domain).', because 'ppEnvironment.domain' is '$($environment.domain)'."
                    }
                }
                {
                    param ($environment)
                    if ($environment.auditRetentionDays -eq 0) {
                        "'ppEnvironment.auditRetentionDays' can't be 0. Give a number of days from 1 to 365000, or -1 to keep the audit logs forever."
                    }
                }
                {
                    param ($environment)
                    if ($environment.auditUserAccess -eq $true -and $environment.auditEnabled -eq $false) {
                        "'ppEnvironment.auditUserAccess' can't be true when 'ppEnvironment.auditEnabled' is false, because Dataverse logs user access only when auditing is on."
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
        ppBillingPolicy = @{
            Type = 'Object'
            Properties = @{
                # The Power Platform API finds a billing policy only by its ID, so the deployment uses the name to find it
                name = @{ Type = 'String'; Required = $true }
                location = @{
                    Type = 'String'
                    Required = $true
                    Pattern = '[a-z]+'
                    PatternDescription = 'a region name in lowercase letters, such as ''unitedstates'', ''europe'' or ''unitedkingdom'''
                }
                # When it's not set, the deployment uses 'azureSubscriptionId' from the configuration
                subscriptionId = @{
                    Type = 'String'
                    Pattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
                    PatternDescription = 'an Azure subscription ID, such as ''00000000-0000-0000-0000-000000000000'''
                }
                resourceGroup = @{
                    Type = 'String'
                    Required = $true
                    Pattern = '[-\w._()]{0,89}[-\w_()]'
                    PatternDescription = 'an Azure resource group name: 1 to 90 letters, digits, underscores, hyphens, full stops and brackets, not ending with a full stop'
                }
            }
        }
        ppSolutions = @{
            Type = 'Array'
            Items = @{
                Type = 'Object'
                Required = $true
                Properties = @{
                    name = @{ Type = 'String'; Required = $true }
                    packageType = @{ Type = 'String'; AllowedValues = @('Managed', 'Unmanaged') }
                    upgrade = @{ Type = 'Boolean'; Default = $true }
                    skipLowerVersion = @{ Type = 'Boolean'; Default = $true }
                    activatePlugins = @{ Type = 'Boolean'; Default = $true }
                    publishChanges = @{ Type = 'Boolean' }
                    forceOverwrite = @{ Type = 'Boolean'; Default = $false }
                }
            }
        }
    }
}
