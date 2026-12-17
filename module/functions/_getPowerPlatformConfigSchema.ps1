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

        The tasks that read a setting add it here when they're added to the extension. So far, the schema covers 'ppEnvironment', 'ppBillingPolicy', 'ppSolutions', 'entraGroups', 'dataverseTeams', 'applicationUsers', 'rolePrivileges', 'dataTables', 'dataStorage', 'dataRestore' and 'smokeTests'.
    .EXAMPLE
        $schema = _getPowerPlatformConfigSchema
        $schema.ppEnvironment.Properties.type.AllowedValues

        Returns the environment types that the configuration accepts.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param ()

    $guid = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
    # A user that the restore finds in the target environment, because a user's ID differs in each environment
    $user = @{
        Type = 'String'
        Pattern = "$guid|[^@\s]+@[^@\s]+"
        PatternDescription = 'a user''s sign-in name, such as ''restore@contoso.com'', or the client ID of an application user''s Entra ID application, which is a GUID'
    }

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
        entraGroups = @{
            Type = 'Array'
            Items = @{
                Type = 'Object'
                Required = $true
                Properties = @{
                    # Display names aren't unique in Entra ID, so the deployment stops when it finds more than one group with the name
                    name = @{ Type = 'String'; Required = $true; MaxLength = 256 }
                    description = @{ Type = 'String'; MaxLength = 1024 }
                    # Microsoft Graph needs a mail nickname, even for a group that isn't mail-enabled. The deployment makes one from the name when it's not set.
                    mailNickname = @{
                        Type = 'String'
                        Pattern = '[A-Za-z0-9_-]{1,64}'
                        PatternDescription = '1 to 64 letters, digits, hyphens and underscores, such as ''contoso-test-makers'''
                    }
                }
            }
            Rules = @(
                {
                    param ($groups)
                    $groups | Group-Object { "$($_.name)".Trim() } | Where-Object Count -gt 1 | ForEach-Object {
                        "'entraGroups' has $($_.Count) groups named '$($_.Name)'. Each group must have a name that no other group in the list has."
                    }
                }
            )
        }
        dataverseTeams = @{
            Type = 'Array'
            Items = @{
                Type = 'Object'
                Required = $true
                Properties = @{
                    name = @{ Type = 'String'; Required = $true; MaxLength = 160 }
                    # The display name of an Entra ID security group, in 'entraGroups' or not
                    entraGroup = @{ Type = 'String'; Required = $true; MaxLength = 256 }
                    # Which of the group's users are in the team. It can't change after the team is created.
                    membershipType = @{ Type = 'String'; AllowedValues = @('Members', 'Owners', 'Guests', 'MembersAndGuests'); Default = 'Members' }
                    # When it's not set, the deployment doesn't change the team's roles
                    roles = @{ Type = 'Array'; Items = @{ Type = 'String'; Required = $true; MaxLength = 100 } }
                }
            }
            Rules = @(
                {
                    param ($teams)
                    $teams | Group-Object { "$($_.name)".Trim() } | Where-Object Count -gt 1 | ForEach-Object {
                        "'dataverseTeams' has $($_.Count) teams named '$($_.Name)'. Each team must have a name that no other team in the list has."
                    }
                }
                {
                    param ($teams)
                    $teams | Group-Object { "$("$($_.entraGroup)".Trim()) ($($_.membershipType))" } | Where-Object Count -gt 1 | ForEach-Object {
                        $first = $_.Group[0]
                        "'dataverseTeams' has $($_.Count) teams for the group '$("$($first.entraGroup)".Trim())' with the membership type '$($first.membershipType)'. A group can have only one team for each membership type."
                    }
                }
            )
        }
        applicationUsers = @{
            Type = 'Array'
            Items = @{
                Type = 'Object'
                Required = $true
                Properties = @{
                    # The client ID of the Entra ID application
                    appId = @{
                        Type = 'String'
                        Required = $true
                        Pattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
                        PatternDescription = 'the client ID of an Entra ID application, which is a GUID such as ''00000000-0000-0000-0000-000000000000'''
                    }
                    # Only for messages: Dataverse takes the user's name from the application
                    name = @{ Type = 'String' }
                    # When it's not set, the deployment doesn't change the user's roles
                    roles = @{ Type = 'Array'; Items = @{ Type = 'String'; Required = $true; MaxLength = 100 } }
                }
            }
            Rules = @(
                {
                    param ($users)
                    $users | Group-Object { "$($_.appId)".Trim() } | Where-Object Count -gt 1 | ForEach-Object {
                        "'applicationUsers' has $($_.Count) users for the application '$($_.Name)'. Each application can have only one application user."
                    }
                }
            )
        }
        rolePrivileges = @{
            Type = 'Array'
            Items = @{
                Type = 'Object'
                Required = $true
                Properties = @{
                    # The name of a security role in the root business unit
                    role = @{ Type = 'String'; Required = $true; MaxLength = 100 }
                    privileges = @{
                        Type = 'Array'
                        Required = $true
                        Items = @{
                            Type = 'Object'
                            Required = $true
                            Properties = @{
                                # Such as 'prvReadRecordAuditHistory'
                                name = @{ Type = 'String'; Required = $true }
                                # Basic is User, Local is Business Unit, Deep is Parent: Child Business Units and Global is Organization. None removes the privilege.
                                depth = @{ Type = 'String'; Required = $true; AllowedValues = @('Basic', 'Local', 'Deep', 'Global', 'None') }
                            }
                        }
                    }
                }
            }
            Rules = @(
                {
                    param ($roles)
                    $roles | Group-Object { "$($_.role)".Trim() } | Where-Object Count -gt 1 | ForEach-Object {
                        "'rolePrivileges' has $($_.Count) items for the role '$($_.Name)'. List each role once, with all its privileges."
                    }
                }
                {
                    param ($roles)
                    foreach ($role in $roles) {
                        @($role.privileges) | Where-Object { $null -ne $_ } | Group-Object { "$($_.name)".Trim() } | Where-Object Count -gt 1 | ForEach-Object {
                            "'rolePrivileges' lists the privilege '$($_.Name)' $($_.Count) times for the role '$("$($role.role)".Trim())'. List each privilege once."
                        }
                    }
                }
            )
        }
        # The tables that 'exportDataverseData' exports
        dataTables = @{
            Type = 'Array'
            Items = @{
                Type = 'Object'
                Required = $true
                # A table's logical name on its own exports all its records
                ShortForm = 'name'
                Properties = @{
                    name = @{
                        Type = 'String'
                        Required = $true
                        Pattern = '[a-z][a-z0-9_]*'
                        PatternDescription = 'a table''s logical name: lowercase letters, digits and underscores, starting with a letter, such as ''account'' or ''contoso_product'''
                    }
                    # An OData filter, such as 'statecode eq 0'. Dataverse checks it.
                    filter = @{ Type = 'String' }
                }
            }
            Rules = @(
                {
                    param ($tables)
                    $tables | Group-Object { $_.name } | Where-Object Count -gt 1 | ForEach-Object {
                        "'dataTables' lists the table '$($_.Name)' $($_.Count) times. List each table once."
                    }
                }
            )
        }
        # Where 'exportDataverseData', and the backup before a restore, upload their exports
        dataStorage = @{
            Type = 'Object'
            Properties = @{
                # Such as 'https://contosodata.blob.core.windows.net/backups'
                containerUrl = @{ Type = 'String'; Required = $true }
                # The start of each export's prefix. The default is 'ppEnvironment.domain'.
                prefix = @{ Type = 'String' }
            }
            Rules = @(
                {
                    param ($storage)
                    try {
                        # The tasks add the time of the export to the prefix
                        $null = _resolveAzureBlobLocation -ContainerUrl $storage.containerUrl -Prefix ($storage.prefix ? $storage.prefix : 'export')
                    }
                    catch {
                        "'dataStorage': $($_.Exception.Message)"
                    }
                }
            )
        }
        # How 'restoreDataverseData' gives the records to their owners
        dataRestore = @{
            Type = 'Object'
            Properties = @{
                # The user that owns the records whose owners aren't in the target environment
                defaultOwner = $user
                # Maps the ID of an owner in the data onto a user or team in the target environment, of the same kind
                ownerMap = @{
                    Type = 'Map'
                    KeySchema = @{
                        Type = 'String'
                        Pattern = $guid
                        PatternDescription = 'the ID of a user or team in the data, which is a GUID such as ''00000000-0000-0000-0000-000000000000'''
                    }
                    Items = @{
                        Type = 'Object'
                        Required = $true
                        # Text is a user
                        ShortForm = 'user'
                        Properties = @{
                            user = $user
                            team = @{ Type = 'String'; MaxLength = 160 }
                        }
                        Rules = @(
                            {
                                param ($owner)
                                if (!$owner.user -eq !$owner.team) {
                                    "Each owner in 'dataRestore.ownerMap' must be a user, or a hashtable with 'user' or 'team', but not both."
                                }
                            }
                        )
                    }
                }
                # Let the environment's custom plugins, workflows and flows run for the restored records
                runCustomLogic = @{ Type = 'Boolean'; Default = $false }
            }
        }
        # What the 'testPowerPlatformEnvironment' task checks after a deployment
        smokeTests = @{
            Type = 'Object'
            Properties = @{
                tables = @{
                    Type = 'Array'
                    Items = @{
                        Type = 'Object'
                        Required = $true
                        # A table's logical name on its own needs no records
                        ShortForm = 'name'
                        Properties = @{
                            name = @{
                                Type = 'String'
                                Required = $true
                                Pattern = '[a-z][a-z0-9_]*'
                                PatternDescription = 'a table''s logical name: lowercase letters, digits and underscores, starting with a letter, such as ''account'' or ''contoso_product'''
                            }
                            minimumRecords = @{ Type = 'Integer'; Minimum = 0; Maximum = 5000; Default = 0 }
                        }
                    }
                    Rules = @(
                        {
                            param ($tables)
                            $tables | Group-Object { $_.name } | Where-Object Count -gt 1 | ForEach-Object {
                                "'smokeTests.tables' lists the table '$($_.Name)' $($_.Count) times. List each table once."
                            }
                        }
                    )
                }
                # An app's unique name or display name: a model-driven app, or else a canvas app
                apps = @{
                    Type = 'Array'
                    Items = @{ Type = 'String'; Required = $true }
                    Rules = @(
                        {
                            param ($apps)
                            $apps | Group-Object | Where-Object Count -gt 1 | ForEach-Object {
                                "'smokeTests.apps' lists the app '$($_.Name)' $($_.Count) times. List each app once."
                            }
                        }
                    )
                }
            }
        }
    }
}
