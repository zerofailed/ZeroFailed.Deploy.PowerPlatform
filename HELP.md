ZeroFailed.Deploy.PowerPlatform - Reference Sheet

<!-- START_GENERATED_HELP -->

## Setting properties

You can set each property in the tables below in the deployment script. Each one also has an environment variable, in the "ENV Override" column.

For a property whose default is `$true` or `$false`, the environment variable takes `true`, `1`, `yes` or `on` for true. It takes `false`, `0`, `no` or `off` for false. Case doesn't matter. An empty value gives the default. Any other value stops the deployment with an error that names the variable.

In the deployment script, set these properties to `$true` or `$false`. PowerShell treats any text that isn't empty as true, so a value such as `'false'` would count as true.

## Environment configuration

Each environment has its own configuration, which [ZeroFailed.Deploy.Common](https://github.com/zerofailed/ZeroFailed.Deploy.Common) reads into `$DeploymentConfig` in the `readConfiguration` task. By default, the configuration for an environment called `test` is `config/common.ps1` with `config/test.ps1` on top. Each file returns a hashtable.

The two files are merged one level deep. If `config/test.ps1` sets `ppEnvironment`, it replaces the whole of `ppEnvironment` from `config/common.ps1`. So put each Power Platform setting in one file or the other, not in both.

The `validatePowerPlatformConfig` task checks the settings that this extension reads, before anything signs in. It reports the problems in one error, with the path of each setting, such as `ppEnvironment.type`. Checks that compare settings, such as "`isProduction` must be true when `type` is `Production`", run once each setting has a valid value. So after you fix a value, the next run can find another problem. It also replaces `$DeploymentConfig` with a copy in which those settings are in their normal form:

- Spaces and line breaks at either end of text are removed.
- Text from an environment variable, such as `'true'` or `'0'`, becomes `$true` or `$false`.
- Digits as text become a whole number.
- Settings that the configuration leaves out have their default value, or `$null`.

Inside a Power Platform setting, a name that the extension doesn't know is an error, because it's probably a typing mistake. So is a top-level name that isn't one of the extension's settings, when it starts with `pp`, `entraGroup`, `dataverseTeam`, `applicationUser` or `rolePrivilege`, such as `ppEnviroment`, or differs from a setting's name only by an `s` at the end, such as `dataTable`. The task doesn't check the other top-level settings, such as `azureTenantId`, because other extensions read them.

### ppEnvironment

The Power Platform environment to deploy to. The `ensurePowerPlatformEnvironment` task creates it, or checks it, from these settings. The tasks that work in the environment find it from `domain`, or use `url`. The safeguards use `isProduction` and `adoptExisting`. The tasks in [Managed Environments and auditing](#managed-environments-and-auditing) apply `managed` and the audit settings.

```powershell
# config/test.ps1
@{
    ppEnvironment = @{
        displayName = 'Contoso Test'
        domain = 'contoso-test'
        type = 'Sandbox'
        region = 'unitedkingdom'
        language = 1033
        currency = 'GBP'
        managed = $true
        auditEnabled = $false
        url = 'https://contoso-test.crm11.dynamics.com'
    }
}
```

| Name            | Type         | Default    | Description |
| --------------- | ------------ | ---------- | ----------- |
| `displayName`   | Text         |            | The name of the environment, as people see it. Required unless `adoptExisting` is true. |
| `domain`        | Text         |            | Required. The first part of the environment's URL, such as `contoso-test` in `https://contoso-test.crm11.dynamics.com`. From 1 to 63 lowercase letters, digits and hyphens, with no hyphen at the start or end. |
| `type`          | Text         |            | Required. `Sandbox`, `Production`, `Developer` or `Trial`. |
| `region`        | Text         |            | The region of the environment, in lowercase letters, such as `unitedstates`, `europe` or `unitedkingdom`. Required unless `adoptExisting` is true. |
| `language`      | Whole number |            | The base language, as a language code (LCID), such as `1033` for English (United States). Required unless `adoptExisting` is true. |
| `currency`      | Text         |            | The base currency, as a three-letter code in capitals, such as `USD`, `EUR` or `GBP`. Required unless `adoptExisting` is true. |
| `managed`       | True/false   | `$null`    | Whether the environment is a Managed Environment. When it's not set, the deployment doesn't change it. Turning it off needs `PowerPlatformAllowDestructive`. |
| `auditEnabled`  | True/false   | `$null`    | Whether auditing is on. When it's not set, the deployment doesn't change it. |
| `auditRetentionDays` | Whole number | `$null` | How many days Dataverse keeps audit logs, from 1 to 365000, or -1 to keep them forever. When it's not set, the deployment doesn't change it. A new period applies only to new logs. |
| `auditUserAccess` | True/false | `$null`   | Whether Dataverse logs each time a user accesses the environment. It can't be true when `auditEnabled` is false. When it's not set, the deployment doesn't change it. |
| `url`           | Text         |            | The https URL of the environment, with no path, such as `https://contoso-test.crm11.dynamics.com`. It must start with `https://<domain>.`. When it's not set, the deployment looks the URL up from `domain`. When it's set, the deployment never creates the environment. |
| `isProduction`  | True/false   | `$false`   | Whether the environment is a production environment. The deployment's safeguards for production depend on it. It must be true when `type` is `Production`. |
| `adoptExisting` | True/false   | `$false`   | When true, the deployment uses an environment that already exists, and never creates it or changes its type, region or language. |

### ppBillingPolicy

The pay-as-you-go billing policy that pays for the environment in `ppEnvironment`. The `ensurePowerPlatformBillingPolicy` task creates it, or checks it, and links the environment to it. When the configuration has no `ppBillingPolicy`, the deployment doesn't change the environment's billing.

```powershell
# config/common.ps1
@{
    azureSubscriptionId = '00000000-0000-0000-0000-000000000000'
    ppBillingPolicy = @{
        name = 'Contoso pay-as-you-go'
        location = 'unitedkingdom'
        resourceGroup = 'contoso-billing'
    }
}
```

| Name             | Type | Default | Description |
| ---------------- | ---- | ------- | ----------- |
| `name`           | Text |         | Required. The name of the billing policy. The deployment finds the policy by its name, ignoring case. |
| `location`       | Text |         | Required. The region of the policy, in lowercase letters, such as `unitedstates`, `europe` or `unitedkingdom`. |
| `subscriptionId` | Text |         | The ID of the Azure subscription that pays for the environments. When it's not set, the deployment uses `azureSubscriptionId` from the configuration. |
| `resourceGroup`  | Text |         | Required. The Azure resource group in which Azure keeps the policy's Power Platform account resource. The resource group must exist. |

Several environments can share one billing policy. Put `ppBillingPolicy` in `config/common.ps1` to use one policy for every environment. Run the first deployment, which creates the policy, on its own. Two deployments that start at the same time can each create a policy with the name. Every later run then stops, because it can't tell which policy to use.

### ppSolutions

The solutions that the `importSolutions` task imports, in the order of the list. Put a solution before the solutions that depend on it. Each `name` is the name of a solution in the build. It's also the name of the solution's folder in the build's artefacts.

```powershell
# config/test.ps1
@{
    ppSolutions = @(
        @{ name = 'ContosoCore' }
        @{ name = 'ContosoApp'; packageType = 'Managed' }
    )
}
```

| Name               | Type       | Default  | Description |
| ------------------ | ---------- | -------- | ----------- |
| `name`             | Text       |          | Required. The name of the solution in the build. |
| `packageType`      | Text       |          | `Managed` or `Unmanaged`. Needed when the build packed both. When it's not set, the task imports the only zip file that the build packed. |
| `upgrade`          | True/false | `$true`  | Upgrade a managed solution in one step, which deletes the components that the new version doesn't have. It applies only when the zip file and the installed solution are managed, and the installed version is earlier. |
| `skipLowerVersion` | True/false | `$true`  | Don't import when the environment already has the same version, or a later one. |
| `activatePlugins`  | True/false | `$true`  | Activate the plug-ins and workflows in the solution. |
| `publishChanges`   | True/false | `$null`  | Publish the customisations after the import. When it's not set, the task publishes the customisations of an unmanaged solution only. The import publishes a managed solution's customisations. |
| `forceOverwrite`   | True/false | `$false` | Overwrite unmanaged customisations. This can't be undone, so it needs `PowerPlatformAllowDestructive`. |

### entraGroups

The Entra ID security groups that the `ensureEntraSecurityGroups` task creates, or checks. The deployment finds each group by its display name. It doesn't manage who is in a group.

```powershell
# config/test.ps1
@{
    entraGroups = @(
        @{ name = 'Contoso test makers'; description = 'People who customise the test environment' }
        @{ name = 'Contoso test data stewards' }
    )
}
```

| Name           | Type | Default | Description |
| -------------- | ---- | ------- | ----------- |
| `name`         | Text |         | Required. The group's display name, up to 256 characters. No other group in the list can have it. |
| `description`  | Text | `$null` | The group's description, up to 1024 characters. When it's not set, the deployment doesn't change it. |
| `mailNickname` | Text | `$null` | The mail nickname that Microsoft Graph needs to create a group, even one that isn't mail-enabled. From 1 to 64 letters, digits, hyphens and underscores. When it's not set, the deployment uses the name's letters, digits, hyphens and underscores. |

### dataverseTeams

The Dataverse group teams that the `ensureDataverseTeams` task creates, or checks. A group team gives the members of an Entra ID security group access to the environment, through the team's security roles.

```powershell
# config/test.ps1
@{
    dataverseTeams = @(
        @{ name = 'Makers'; entraGroup = 'Contoso test makers'; roles = @('Environment Maker', 'Basic User') }
        @{ name = 'Data stewards'; entraGroup = 'Contoso test data stewards'; roles = @('Contoso Data Steward') }
    )
}
```

| Name             | Type          | Default   | Description |
| ---------------- | ------------- | --------- | ----------- |
| `name`           | Text          |           | Required. The team's name, up to 160 characters. No other team in the list can have it. |
| `entraGroup`     | Text          |           | Required. The display name of the team's Entra ID security group. It can be a group in `entraGroups`, or a group that exists already. |
| `membershipType` | Text          | `Members` | Which of the group's users are in the team: `Members`, `Owners`, `Guests` or `MembersAndGuests`. It can't change after the team is created. A group can have one team for each membership type. |
| `roles`          | List of text  | `$null`   | The names of the team's security roles. The team gets exactly these roles. Removing a role needs `PowerPlatformAllowDestructive`. When it's not set, the deployment doesn't change the team's roles. |

### applicationUsers

The Dataverse application users that the `ensureApplicationUsers` task creates, or checks. An application user lets a service principal or a managed identity, such as a pipeline or a service, sign in to the environment. The application must have a service principal in the environment's tenant.

```powershell
# config/test.ps1
@{
    applicationUsers = @(
        @{ appId = '00000000-0000-0000-0000-000000000000'; name = 'Contoso pipeline'; roles = @('System Customizer') }
    )
}
```

| Name    | Type         | Default | Description |
| ------- | ------------ | ------- | ----------- |
| `appId` | Text         |         | Required. The client ID of the Entra ID application, which is a GUID. No other user in the list can have it. |
| `name`  | Text         | `$null` | A name for the deployment's messages. Dataverse takes the user's name from the application. |
| `roles` | List of text | `$null` | The names of the user's security roles. The user gets exactly these roles. Removing a role needs `PowerPlatformAllowDestructive`. When it's not set, the deployment doesn't change the user's roles. |

### rolePrivileges

The privileges that the `ensureRolePrivileges` task gives to security roles, or takes away. Use it for privileges that a solution can't set, such as a privilege of a role that Dataverse supplies. The deployment changes only the privileges in the list, and leaves the role's other privileges alone.

```powershell
# config/common.ps1
@{
    rolePrivileges = @(
        @{
            role = 'Contoso Auditor'
            privileges = @(
                @{ name = 'prvReadRecordAuditHistory'; depth = 'Global' }
                @{ name = 'prvDeleteAccount'; depth = 'None' }
            )
        }
    )
}
```

| Name         | Type    | Default | Description |
| ------------ | ------- | ------- | ----------- |
| `role`       | Text    |         | Required. The name of the security role, up to 100 characters. No other item in the list can have it. |
| `privileges` | List    |         | Required. The privileges, each with `name` and `depth`. A role can list each privilege once. |

Each privilege has these settings:

| Name    | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `name`  | Text |         | Required. The privilege's name, such as `prvReadRecordAuditHistory` (view audit history) or `prvReadAccount` (read accounts). |
| `depth` | Text |         | Required. Which records the privilege applies to: `Basic`, `Local`, `Deep`, `Global` or `None`. `None` removes the privilege from the role. |

The Power Platform admin center has other names for the depths:

| Depth    | Name in the admin center       |
| -------- | ------------------------------ |
| `Basic`  | User                           |
| `Local`  | Business Unit                  |
| `Deep`   | Parent: Child Business Units   |
| `Global` | Organization                   |

### dataTables

The tables that the `exportDataverseData` task exports. Each item is a table's logical name, which exports every record, or a hashtable with `name` and `filter`. See [Table data](#table-data).

```powershell
# config/common.ps1
@{
    dataTables = @(
        'account'
        @{ name = 'contoso_product'; filter = 'statecode eq 0' }
    )
}
```

| Name     | Type | Default | Description |
| -------- | ---- | ------- | ----------- |
| `name`   | Text |         | Required. The table's logical name, such as `account` or `contoso_product`. The list can have each table once. |
| `filter` | Text | `$null` | An OData filter that selects the records to export, such as `statecode eq 0`. When it's not set, the export has every record. |

### dataStorage

The Azure Blob Storage container that the `exportDataverseData` task uploads its exports to. The `restoreDataverseData` task uploads its backup there too, and restores from there by default. Without this setting, the exports stay in a folder.

```powershell
# config/prod.ps1
@{
    dataStorage = @{ containerUrl = 'https://contosodata.blob.core.windows.net/backups' }
}
```

| Name           | Type | Default | Description |
| -------------- | ---- | ------- | ----------- |
| `containerUrl` | Text |         | Required. The container's https URL, with no query string, such as `https://contosodata.blob.core.windows.net/backups`. Use the account's `.blob.` URL, even when it has a hierarchical namespace. |
| `prefix`       | Text | `$null` | The start of each export's prefix. Each export goes under `<prefix>/<time>`. When it's not set, the prefix is `ppEnvironment.domain`. |

### dataRestore

How the `restoreDataverseData` task gives the restored records to their owners, and whether the environment's custom logic runs. The IDs of users and teams differ in each environment, so these settings use names. A user is its sign-in name, or the client ID of an application user, and a team is its name. The task finds each ID in the target environment.

```powershell
# config/test.ps1
@{
    dataRestore = @{
        defaultOwner = 'restore@contoso.com'
        ownerMap = @{
            '00000000-0000-0000-0000-000000000001' = 'alex@contoso.com'
            '00000000-0000-0000-0000-000000000002' = @{ team = 'Contoso makers' }
        }
    }
}
```

| Name             | Type      | Default  | Description |
| ---------------- | --------- | -------- | ----------- |
| `defaultOwner`   | Text      | `$null`  | The user that owns the records whose owners aren't in the target environment: a sign-in name, or an application user's client ID. Without it, the restore stops when an owner is missing, and lists the missing owners. |
| `ownerMap`       | Hashtable | `$null`  | Maps the ID of an owner in the data onto an owner in the target environment of the same kind. Give a user as for `defaultOwner`, or as `@{ user = '...' }`. A team is `@{ team = '<name>' }`. Map the teams that own records, because a team that `ensureDataverseTeams` creates gets a new ID in each environment. |
| `runCustomLogic` | Boolean   | `$false` | When true, the environment's custom plugins, workflows and Power Automate flows run for the restored records. |

### smokeTests

The tables and apps that the `testPowerPlatformEnvironment` task checks after a deployment. See [Smoke tests](#smoke-tests).

```powershell
# config/common.ps1
@{
    smokeTests = @{
        tables = @(
            'contoso_product'
            @{ name = 'contoso_category'; minimumRecords = 1 }
        )
        apps = @('contoso_Products')
    }
}
```

| Name     | Type         | Default | Description |
| -------- | ------------ | ------- | ----------- |
| `tables` | List         | `$null` | The tables to check. Each item is a table's logical name, or a hashtable with `name` and `minimumRecords`. The list can have each table once. |
| `apps`   | List of text | `$null` | The apps to check, each by its unique name or its display name, such as `Contoso Products`. A model-driven app's unique name is like `contoso_Products`, and a canvas app's is like `contoso_products_1a2b3`. The list can have each app once. |

Each table has these settings:

| Name             | Type         | Default | Description |
| ---------------- | ------------ | ------- | ----------- |
| `name`           | Text         |         | Required. The table's logical name, such as `contoso_product`. |
| `minimumRecords` | Whole number | `0`     | The fewest records that the table must have, from 0 to 5000. With 0, a table with no records passes. |

### Properties

| Name                              | Default Value | ENV Override                        | Description |
| --------------------------------- | ------------- | ----------------------------------- | ----------- |
| `SkipValidatePowerPlatformConfig` | $false        | `ZF_DEPLOY_PP_SKIP_VALIDATE_CONFIG` | When true, the `validatePowerPlatformConfig` task doesn't check the Power Platform settings in the environment's configuration. |

### Tasks

| Name                          | Description |
| ----------------------------- | ----------- |
| `validatePowerPlatformConfig` | Checks the Power Platform settings in the environment's configuration. It runs in the `Init` stage, after `readConfiguration` and before `connectAzure` signs in. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Confirm-PowerPlatformDeploymentConfig`](docs/functions/Confirm-PowerPlatformDeploymentConfig.md) | Checks the Power Platform settings in a deployment configuration, and returns the configuration with those settings in their normal form. |

## What-if mode and safeguards

This group sets how careful the deployment is with the Power Platform environment. The tasks that change Power Platform follow these settings. No such task exists yet, so for now the group only reports which safeguards apply.

- **What-if mode.** With `PowerPlatformWhatIf` set to true, the deployment makes no changes to Power Platform. It lists the changes that a real run would make. The Sample's `deploy.ps1` turns it on with a `-PowerPlatformWhatIf` switch, because InvokeBuild reserves the name `-WhatIf`.
- **Operations that can't be undone.** Copying one environment over another, for example, needs `PowerPlatformAllowDestructive` set to true. Without it, the deployment stops before the operation. In what-if mode, it writes a warning instead and carries on, so that the what-if run lists the changes after it too. The list at the end says which changes would stop a real run.
- **Production.** When `ppEnvironment.isProduction` is true, or `ppEnvironment.type` is `Production`, the deployment never overwrites the environment, even with `PowerPlatformAllowDestructive`. A what-if run stops there too.
- **Adopted environments.** When `ppEnvironment.adoptExisting` is true, the deployment never creates the environment or changes its type, region or language. It lists each difference from the configuration as a change that it left unchanged.

At the end of each run, the deployment lists the changes. Each one is a change it made, a change that a real run would make, or a difference it left unchanged. It writes the list even when the run fails, so you can see what changed before the failure. For example:

```text
Power Platform changes: 1 made, 1 that a real run would make, 1 left unchanged.
  Created environment 'contoso-test' (Sandbox, unitedkingdom)
  What if: would update team 'Makers' (add role 'Basic User')
  Left unchanged: would update environment 'contoso-test' (region 'europe' to 'unitedkingdom')
```

### Properties

| Name                            | Default Value | ENV Override                     | Description |
| ------------------------------- | ------------- | -------------------------------- | ----------- |
| `PowerPlatformWhatIf`           | $false        | `ZF_DEPLOY_PP_WHAT_IF`           | When true, the deployment lists the changes that it would make to Power Platform, and makes none. Either the environment variable or a `-PowerPlatformWhatIf` switch on the deployment script turns it on. |
| `PowerPlatformAllowDestructive` | $false        | `ZF_DEPLOY_PP_ALLOW_DESTRUCTIVE` | When true, the deployment can run operations that can't be undone. It never overwrites a production environment. |

### Tasks

| Name                      | Description |
| ------------------------- | ----------- |
| `initPowerPlatformSafety` | Says which safeguards apply to the run, and lists the changes at the end of the run. Runs in the `Init` stage, after `validatePowerPlatformConfig`. |

## Power Platform CLI

This group makes sure that the [Power Platform CLI](https://learn.microsoft.com/power-platform/developer/cli/introduction) (`pac`) is available to the deployment.

If `pac` isn't on the PATH, the `ensurePacCli` task installs it as a .NET global tool (`Microsoft.PowerApps.CLI.Tool`). This needs the .NET SDK on the agent. It doesn't update a `pac` that is already installed, but fails the deployment if that version is older than `PacCliMinimumVersion`.

The task doesn't run in a stage of its own. `connectPowerPlatform` lists it as a dependency, so a deployment that doesn't use `pac` doesn't install it.

### Properties

| Name                   | Default Value | ENV Override                           | Description |
| ---------------------- | ------------- | -------------------------------------- | ----------- |
| `SkipEnsurePacCli`     | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_PAC_CLI`     | When true, the `ensurePacCli` task doesn't check for, or install, the Power Platform CLI. |
| `PacCliMinimumVersion` | "2.16.1"      | `ZF_DEPLOY_PP_PAC_CLI_MINIMUM_VERSION` | The oldest version of the Power Platform CLI that the deployment accepts. The deployment fails if the installed version is older. |
| `PacCliVersion`        | ""            | `ZF_DEPLOY_PP_PAC_CLI_VERSION`         | The version of the Power Platform CLI to install when it isn't already installed. When empty, the latest version is installed. |

### Tasks

| Name           | Description |
| -------------- | ----------- |
| `ensurePacCli` | Checks that the Power Platform CLI is installed and at the minimum version, and installs it when it's missing. Runs only as a dependency of `connectPowerPlatform`. |

## Signing in

The deployment signs in twice, because it uses two kinds of tool:

- The `connectAzure` task, from [ZeroFailed.Deploy.Azure](https://github.com/zerofailed/ZeroFailed.Deploy.Azure), signs Azure PowerShell in. The tasks that call the Dataverse Web API get their access tokens from that sign-in.
- The `connectPowerPlatform` task signs the Power Platform CLI in, for the tasks that run `pac`.

The `connectPowerPlatform` task doesn't run in a stage of its own. Tasks that run `pac` list it as a dependency, so a deployment that doesn't need `pac` never signs it in. The `ensurePowerPlatformEnvironment` and `importSolutions` tasks need it.

The task signs in with a named `pac` authentication profile, `zf-deploy` by default. `PowerPlatformAuthMode` sets how it signs in:

| Mode                   | Signs in as     | Use it                                       | Needs |
| ---------------------- | --------------- | -------------------------------------------- | ----- |
| `Auto`                 | Depends on where the deployment runs | Anywhere: see below     | |
| `DeviceCode`           | A person        | On a local computer, including a dev container without a browser | |
| `Interactive`          | A person        | On a local computer with a browser           | |
| `GitHubFederated`      | An application  | In GitHub Actions, with OIDC federated credentials | A tenant ID, `PowerPlatformClientId` |
| `AzureDevOpsFederated` | An application  | In Azure Pipelines, with workload identity federation | A tenant ID, `PowerPlatformClientId` |
| `ManagedIdentity`      | An application  | On an Azure resource with a managed identity | `PowerPlatformClientId` for a user-assigned identity |
| `Existing`             | Whoever signed in | When you signed `pac` in before the deployment | |

`DeviceCode`, `Interactive` and the federated modes sign in to the tenant in `PowerPlatformTenantId`. When that is empty, the task uses `azureTenantId` from the environment's configuration, which `connectAzure` also uses. So you normally set the tenant once, in the configuration. Two modes don't use a tenant ID:

- `ManagedIdentity` signs in to the tenant that the identity belongs to.
- `Existing` uses the active profile as it is, and doesn't check its tenant. Make sure that you signed `pac` in to the same tenant as the configuration.

`Auto` chooses the mode from where the deployment runs:

- In GitHub Actions, it chooses `GitHubFederated`.
- In Azure Pipelines, it chooses `AzureDevOpsFederated`.
- In another CI system, the deployment fails. A sign-in that needs a person can't work there, so set the mode instead. `Auto` recognises a CI system when `CI` is `true` or `1`. It also recognises the variables of Jenkins, TeamCity, Buildkite and AWS CodeBuild. Other CI systems must set the mode. Otherwise, the deployment waits for a device code sign-in.
- On a local computer, it chooses `DeviceCode`.

The federated modes need a way to request an OIDC token, however they're chosen. The task checks for it before it calls `pac`:

- In GitHub Actions, give the job the permission `id-token: write`. This sets `ACTIONS_ID_TOKEN_REQUEST_URL` and `ACTIONS_ID_TOKEN_REQUEST_TOKEN`.
- In Azure Pipelines, set `PAC_ADO_ID_TOKEN_REQUEST_URL` and `PAC_ADO_ID_TOKEN_REQUEST_TOKEN` in the pipeline step, from a service connection that uses workload identity federation.

Each time it runs, the task deletes the profile and signs in again. The profile then always has the configured tenant and identity. If the sign-in fails, the profile is gone, and `pac` makes another of your profiles active. On a local computer, that means a new device code each time. To sign in once and reuse the sign-in, run `pac auth create` yourself, and set `PowerPlatformAuthMode` to `Existing`. The task then checks that `pac` has a profile, and uses the active one.

`pac` keeps its profiles, and the choice of active profile, for each operating system user. If two deployments run at the same time as one user, each can replace the other's sign-in. So can a build and a deployment. This can happen on a self-hosted agent. Run them as different users, or one at a time. The build and the deployment use different profile names by default, but `pac` has only one active profile.

### Properties

| Name                           | Default Value | ENV Override                     | Description |
| ------------------------------ | ------------- | -------------------------------- | ----------- |
| `PowerPlatformAuthMode`        | "Auto"        | `ZF_DEPLOY_PP_AUTH_MODE`         | How the `connectPowerPlatform` task signs `pac` in. See the table above. |
| `PowerPlatformTenantId`        | ""            | `ZF_DEPLOY_PP_TENANT_ID`         | The ID of the Microsoft Entra tenant to sign in to. When empty, the task uses `azureTenantId` from the environment's configuration. |
| `PowerPlatformClientId`        | ""            | `ZF_DEPLOY_PP_CLIENT_ID`         | The application (client) ID of the service principal, or of a user-assigned managed identity. `DeviceCode` and `Interactive` don't use it. |
| `PowerPlatformAuthProfileName` | "zf-deploy"   | `ZF_DEPLOY_PP_AUTH_PROFILE_NAME` | The name of the `pac` authentication profile that the task creates. From 1 to 30 characters. |

### Tasks

| Name                   | Description |
| ---------------------- | ----------- |
| `connectPowerPlatform` | Signs `pac` in with the configured mode, after `ensurePacCli` and `readConfiguration`. Runs only as a dependency of a task that runs `pac`. |

## Environments

The `ensurePowerPlatformEnvironment` task makes sure that the environment in [`ppEnvironment`](#ppenvironment) exists, with the settings in the configuration. It runs in the `Provision` stage. When the configuration has no `ppEnvironment`, it does nothing, and doesn't sign in. It signs in with `connectAzure` and `connectPowerPlatform`, and calls `Assert-PowerPlatformEnvironment`. It adds what the function finds or creates to the list of changes at the end of the run.

The `checkPowerPlatformEnvironment` task checks the `ppEnvironment` settings and `PowerPlatformEnvironmentTimeoutMinutes` in the `Init` stage, before `connectAzure` signs in. So a mistake stops the deployment before it changes anything. It does these checks even when `SkipValidatePowerPlatformConfig` is true. It checks the timeout unless `SkipEnsurePowerPlatformEnvironment` is true. It doesn't run when all the tasks that use it are skipped: `ensurePowerPlatformEnvironment`, `ensurePowerPlatformManagedEnvironment` and `ensureDataverseAuditSettings`.

The function finds the environment by its domain, through the [Power Platform API](https://learn.microsoft.com/rest/api/power-platform/). The domain is the first part of the environment's URL, such as `contoso-test` in `https://contoso-test.crm11.dynamics.com`. The API lists only the environments that the deployment's identity can see.

When the environment doesn't exist, the function creates it with `pac admin create`, and waits for it. Then it waits up to 10 minutes for the Power Platform API to list the new environment. It checks the new environment's settings too. It never creates an environment when `adoptExisting` is true, or when the configuration gives `url`. In both cases, the environment should already exist, so the deployment's identity probably can't see it.

If another environment already uses the domain, `pac` adds a number to the domain, such as `contoso-test1`. The function then stops with an error that names the new environment. Before it creates an environment, it also looks for such a numbered environment with the configured display name and type. If it finds one, it stops, so that a second run doesn't create another copy.

When the environment exists, the function compares the settings that the configuration gives:

| Setting | Where the function reads it | When it differs |
| ------- | --------------------------- | --------------- |
| `type` | The Power Platform API | Error. With `adoptExisting`, a change in the list that the deployment left as it is. |
| `region` | The Power Platform API. The region matches the environment's geography (`geo`) or its Azure region (`azureRegion`). | Error. With `adoptExisting`, a change in the list that the deployment left as it is. |
| `language` | The environment's `organization` record, through the Dataverse Web API | Error. With `adoptExisting`, a change in the list that the deployment left as it is. |
| `currency` | The environment's base currency, through the Dataverse Web API | Error. With `adoptExisting`, a change in the list that the deployment left as it is. |
| `displayName` | The Power Platform API | A change in the list that the deployment left as it is. The Power Platform API can't rename an environment. |
| `url` | The Power Platform API | Error, even with `adoptExisting`. |

The deployment can't change the type, region, language or currency of an environment. So an error lists every difference. Correct the configuration, or set `adoptExisting` to true to use the environment as it is. In what-if mode, the function writes a warning instead. It lists each difference as a change that a real run would stop at.

### Finding the environment

The tasks that work in the environment, such as `importSolutions`, need its URL. They get it from the `resolvePowerPlatformEnvironment` task, which runs as their dependency:

1. When `ensurePowerPlatformEnvironment` has run, it uses that task's result.
2. When `ppEnvironment.url` is set, it uses the URL.
3. Otherwise, it looks the environment up by `ppEnvironment.domain`, through the Power Platform API. If the deployment's identity can't see an environment with the domain, the deployment stops.

So when a deployment skips the `Provision` stage, or sets `SkipEnsurePowerPlatformEnvironment`, the environment must already exist. In what-if mode, when the environment doesn't exist yet, `ensurePowerPlatformEnvironment` lists the environment that it would create. The later tasks then list what they would do in the new environment, without reading it.

### Properties

| Name                                     | Default Value |
| ---------------------------------------- | ----------- |
| `SkipEnsurePowerPlatformEnvironment`     | $false |
| `PowerPlatformEnvironmentTimeoutMinutes` | 60 |

### Tasks

| Name                                | Description |
| ----------------------------------- | ----------- |
| `ensurePowerPlatformEnvironment`    | Makes sure that the environment in `ppEnvironment` exists, with the settings in the configuration, and creates it if it doesn't. Runs in the `Provision` stage. |
| `checkPowerPlatformEnvironment`     | Checks the `ppEnvironment` settings and `PowerPlatformEnvironmentTimeoutMinutes`, for the tasks that work on the environment. Runs in the `Init` stage, before `connectAzure` signs in, unless all those tasks are skipped. |
| `runEnsurePowerPlatformEnvironment` | Signs in with `connectAzure` and `connectPowerPlatform`, and calls `Assert-PowerPlatformEnvironment`. Runs as part of `ensurePowerPlatformEnvironment`, and only when the configuration has `ppEnvironment`. |
| `resolvePowerPlatformEnvironment`   | Finds the URL of the environment, for the tasks that work in it. Runs only as a dependency of those tasks. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Assert-PowerPlatformEnvironment`](docs/functions/Assert-PowerPlatformEnvironment.md) | Makes sure that a Power Platform environment exists, with the type, region, language and currency in the configuration. |

## Managed Environments and auditing

Two tasks apply the settings in [`ppEnvironment`](#ppenvironment) that the deployment can change in an environment that exists. Each one runs in the `Provision` stage, after `ensurePowerPlatformEnvironment`. Each one does nothing when the configuration doesn't set its settings. Both apply the settings even when `adoptExisting` is true, because the configuration sets them on purpose.

The `ensurePowerPlatformManagedEnvironment` task calls `Assert-PowerPlatformManagedEnvironment`. The function reads the environment's protection level through the Power Platform API. `Standard` means that the environment is a Managed Environment, and `Basic` means that it isn't. When the level differs from `managed`, the function sets it with `pac admin set-governance-config`. Turning Managed Environments off needs `PowerPlatformAllowDestructive`, because the environment loses the governance features that it uses. Check that no Managed Environment features are in use first. Only a Power Platform administrator or a Dynamics 365 administrator can change the setting.

The `ensureDataverseAuditSettings` task calls `Assert-DataverseAuditSettings`. The function compares `auditEnabled`, `auditRetentionDays` and `auditUserAccess` with the environment's `organization` record, through the Dataverse Web API. It updates every setting that differs in one request. When the configuration turns user access logging on but doesn't set `auditEnabled`, auditing must already be on in the environment. Otherwise the task stops. The identity needs the System Administrator or System Customizer role in the environment.

| Setting | Organization column |
| ------- | ------------------- |
| `auditEnabled` | `isauditenabled` |
| `auditRetentionDays` | `auditretentionperiodv2` |
| `auditUserAccess` | `isuseraccessauditenabled` |

In a production environment, a change that reduces auditing needs `PowerPlatformAllowDestructive`, because the environment keeps less of its audit trail from then on. These changes reduce auditing: turning auditing off, turning user access logging off, and a shorter retention period. In other environments, every change is an ordinary change.

In what-if mode, neither task changes anything. When the environment would be created, the tasks list the settings that they would apply, without reading anything.

### Properties

| Name                                        | Default Value | ENV Override                                   | Description |
| ------------------------------------------- | ------------- | ---------------------------------------------- | ----------- |
| `SkipEnsurePowerPlatformManagedEnvironment` | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_MANAGED_ENVIRONMENT` | When true, the `ensurePowerPlatformManagedEnvironment` task doesn't turn Managed Environments on or off. |
| `SkipEnsureDataverseAuditSettings`          | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_AUDIT_SETTINGS`      | When true, the `ensureDataverseAuditSettings` task doesn't change the environment's audit settings. |

### Tasks

| Name                                       | Description |
| ------------------------------------------ | ----------- |
| `ensurePowerPlatformManagedEnvironment`    | Makes sure that the environment is, or isn't, a Managed Environment, as `managed` says. Runs in the `Provision` stage. |
| `runEnsurePowerPlatformManagedEnvironment` | Signs in with `connectAzure` and `connectPowerPlatform`, and calls `Assert-PowerPlatformManagedEnvironment`. Runs as part of `ensurePowerPlatformManagedEnvironment`, and only when the configuration sets `managed`. |
| `ensureDataverseAuditSettings`             | Makes sure that the environment's audit settings match the configuration. Runs in the `Provision` stage. |
| `runEnsureDataverseAuditSettings`          | Signs in with `connectAzure`, and calls `Assert-DataverseAuditSettings`. Runs as part of `ensureDataverseAuditSettings`, and only when the configuration sets an audit setting. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Assert-PowerPlatformManagedEnvironment`](docs/functions/Assert-PowerPlatformManagedEnvironment.md) | Makes sure that an environment is, or isn't, a Managed Environment. |
| [`Assert-DataverseAuditSettings`](docs/functions/Assert-DataverseAuditSettings.md) | Makes sure that a Dataverse environment's audit settings match the configuration. |

## Billing policy

The `ensurePowerPlatformBillingPolicy` task makes sure that the pay-as-you-go billing policy in [`ppBillingPolicy`](#ppbillingpolicy) exists and is enabled. Then it links the environment in `ppEnvironment` to the policy, so that the policy's Azure subscription pays for the environment. It runs in the `Provision` stage. When the configuration has no `ppBillingPolicy`, it does nothing, and doesn't sign in.

The task depends on `ensurePowerPlatformEnvironment`, so the environment exists before the task links it. It finds the environment as [Finding the environment](#finding-the-environment) describes. In the `Init` stage, before `connectAzure` signs in, the `checkPowerPlatformBillingPolicy` task checks the `ppBillingPolicy` settings. It also checks that the environment is a production or sandbox environment, because only these can use pay-as-you-go billing.

`Assert-PowerPlatformBillingPolicy` finds the policy by its name, through the [Power Platform API](https://learn.microsoft.com/rest/api/power-platform/licensing/billing-policy). When there's no policy with the name, it creates one. Azure then has a Power Platform account resource, with the policy's name, in the resource group. Before it creates or enables a policy, the function checks that no other policy has the environment. So it doesn't change a policy that it can't use. When the policy exists, the function compares it with the configuration:

| Setting | When it differs |
| ------- | --------------- |
| `location`, `subscriptionId`, `resourceGroup` | Error. The Power Platform API can't change these after it creates a policy. |
| Status | A disabled policy is enabled. |

`Assert-PowerPlatformBillingPolicyLink` then adds the environment to the policy, if the policy doesn't have it. When another policy has the environment, the function stops with an error. Moving the environment would change which Azure subscription pays for it. Remove the environment from the other policy yourself, or use that policy in the configuration. The deployment never removes an environment from a policy.

In what-if mode, the functions don't change anything. They write a warning for each error, and list it as a change that a real run would stop at.

The deployment's identity needs these permissions:

- In Power Platform, a role that can create billing policies and link environments to them, such as Power Platform administrator.
- In Azure, permission to create resources in the resource group, and to register resource providers in the subscription. Microsoft's setup guide says that an owner or contributor of the subscription usually has these permissions.

### Properties

| Name                                   | Default Value | ENV Override                              | Description |
| -------------------------------------- | ------------- | ----------------------------------------- | ----------- |
| `SkipEnsurePowerPlatformBillingPolicy` | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_BILLING_POLICY` | When true, the `ensurePowerPlatformBillingPolicy` task doesn't check or create the billing policy, or link the environment to it. |

### Tasks

| Name                                  | Description |
| ------------------------------------- | ----------- |
| `ensurePowerPlatformBillingPolicy`    | Makes sure that the billing policy in `ppBillingPolicy` exists and is enabled, and that the environment is linked to it. Runs in the `Provision` stage. |
| `checkPowerPlatformBillingPolicy`     | Checks the `ppBillingPolicy` settings. Runs in the `Init` stage, before `connectAzure` signs in. |
| `runEnsurePowerPlatformBillingPolicy` | Signs in with `connectAzure`, and calls `Assert-PowerPlatformBillingPolicy` and `Assert-PowerPlatformBillingPolicyLink`. Runs as part of `ensurePowerPlatformBillingPolicy`, and only when the configuration has `ppBillingPolicy`. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Assert-PowerPlatformBillingPolicy`](docs/functions/Assert-PowerPlatformBillingPolicy.md) | Makes sure that a pay-as-you-go billing policy exists, with the location, Azure subscription and resource group in the configuration, and that it's enabled. |
| [`Assert-PowerPlatformBillingPolicyLink`](docs/functions/Assert-PowerPlatformBillingPolicyLink.md) | Makes sure that an environment is linked to a pay-as-you-go billing policy. |

## Solution import

The `importSolutions` task imports the solutions in [`ppSolutions`](#ppsolutions), in the order of the list. It reads them from the folder in which [ZeroFailed.Build.PowerPlatform](https://github.com/zerofailed/ZeroFailed.Build.PowerPlatform) packed them. It imports in the `Deploy` stage. When the configuration has no `ppSolutions` list, it does nothing, and doesn't sign `pac` in.

The build packs each solution into its own folder, with the zip files and a `manifest.json` that lists them. Give the deployment the build's `_packages/powerplatform` folder, for example by downloading the build's artefact into the same place. In the `Init` stage, before `connectAzure` signs in, the `findSolutionsToImport` task checks `PowerPlatformImportTimeoutMinutes`, `ppEnvironment.domain`, `ppEnvironment.url` when it's set, and the list. It also finds the zip file of each solution. It checks that the zip file holds the solution, version and package type in the manifest. So a missing zip file or a mistake in the settings stops the deployment before it changes anything. It does these checks even when `SkipValidatePowerPlatformConfig` is true.

The task imports each solution with `Import-DataverseSolution`, and adds the change to the list at the end of the run. It stops at the first import that fails. In what-if mode it imports nothing, and lists the imports that it would run. It still signs `pac` in, so a what-if run checks the sign-in too. The task finds the environment's URL as [Finding the environment](#finding-the-environment) describes. When a what-if run would create the environment, the task lists each import into the new environment.

### Deployment settings

A solution's environment variables and connection references need different values in each environment. The build writes a deployment settings template next to each solution's zip files. The template lists the solution's environment variables and connection references, with empty values. Give the deployment the values for each environment in a JSON file, `deploymentSettings/<EnvironmentName>.json`, next to the deployment script:

```json
{
  "Contoso": {
    "environmentVariables": {
      "contoso_ApiUrl": "https://api.example.com"
    },
    "connectionReferences": {
      "contoso_dataverse": "<connection ID>"
    }
  }
}
```

Each property is the name of a solution in `ppSolutions`. In `environmentVariables`, give each environment variable's schema name and value. In `connectionReferences`, give each connection reference's logical name and the ID of the connection to use. Each value must be text, and not blank. The task ignores case in all these names, and in the file name, even on Linux.

In the `Init` stage, `findSolutionsToImport` reads the file, and fills in each solution's template with `Merge-DeploymentSettings`. It writes the result to a temporary folder, and the import passes it to `pac`. Only the current user can read the folder. When the CI job has its own temporary folder, the task uses it. The task removes the folder when the run ends. These problems stop the deployment:

- a name that the solution's template doesn't list, such as a typing mistake
- a solution that `ppSolutions` doesn't list
- a value for a solution that has no template
- a value that isn't text, or is blank

An item without a value only gives a warning. The import leaves the item as it is in the environment. So the item keeps its current value, or its default value. When there's no file for the environment, every item is without a value. Don't put secrets in the file. A secret environment variable takes a reference to an Azure Key Vault secret, not the secret itself.

### How an import works

`Import-DataverseSolution` imports a zip file with `pac solution import --async`, so it needs the `pac` sign-in from `connectPowerPlatform`. It also reads the installed version of the solution through the Dataverse Web API, so it needs the Azure sign-in from `connectAzure`. It follows the [safeguards](#what-if-mode-and-safeguards). In what-if mode it doesn't import, and an import with `-ForceOverwrite` needs `PowerPlatformAllowDestructive`.

An upgrade (`-Upgrade`) of a managed solution deletes the components that the new version doesn't have, with their data. This is the usual way to deploy a managed solution, so the safeguards treat it as an ordinary change. The list of changes says when an import is an upgrade.

When an import fails, the error has more than the short message from `pac`. The function reads the import job that Dataverse kept for the import, and the error lists the components that failed, such as:

```text
The import of the solution 'Contoso' 1.2.0.0 into https://contoso-test.crm.dynamics.com failed. 'pac solution import' failed with exit code 1:
Error: The import failed.
The import job 00000000-0000-0000-0000-000000000021 stopped at 40%.
These components failed:
  - entity 'Order': The attribute contoso_total can't be changed from Money to Decimal. (0x80044339)
```

`Get-DataverseImportJobReport` reads an import job on its own, for example to look at an import that someone ran by hand.

### Properties

| Name                                 | Default Value             | ENV Override                           | Description |
| ------------------------------------ | ------------------------- | -------------------------------------- | ----------- |
| `SkipImportSolutions`                | $false                    | `ZF_DEPLOY_PP_SKIP_IMPORT_SOLUTIONS`   | When true, the `importSolutions` task doesn't import the solutions in `ppSolutions`. |
| `PowerPlatformSolutionArtifactsPath` | "_packages/powerplatform" | `ZF_DEPLOY_PP_SOLUTION_ARTIFACTS_PATH` | The folder with the solutions that the build packed, with a folder for each solution. A relative path is relative to the deployment script's folder. |
| `PowerPlatformImportTimeoutMinutes`  | 60                        | `ZF_DEPLOY_PP_IMPORT_TIMEOUT_MINUTES`  | The longest time to wait for each solution's import to finish, in minutes, from 1 to 1440. |
| `PowerPlatformDeploymentSettingsPath` | "deploymentSettings"     | `ZF_DEPLOY_PP_DEPLOYMENT_SETTINGS_PATH` | The folder with the deployment settings files, one for each environment, called `<EnvironmentName>.json`. A relative path is relative to the deployment script's folder. |

### Tasks

| Name                    | Description |
| ----------------------- | ----------- |
| `importSolutions`       | Imports the solutions in `ppSolutions`, in the order of the list. Runs in the `Deploy` stage. |
| `findSolutionsToImport` | Checks the `ppSolutions` settings, finds and checks the zip file of each solution, and fills in each solution's deployment settings. Runs in the `Init` stage, before `connectAzure` signs in. |
| `runSolutionImports`    | Signs in with `connectAzure` and `connectPowerPlatform`, finds the environment with `resolvePowerPlatformEnvironment`, and imports the solutions. Runs as part of `importSolutions`, and only when there are solutions to import. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Import-DataverseSolution`](docs/functions/Import-DataverseSolution.md) | Imports a solution zip file into a Dataverse environment, and reports the components that failed when the import fails. |
| [`Get-DataverseImportJobReport`](docs/functions/Get-DataverseImportJobReport.md) | Reads a solution import job from Dataverse, with the components that failed. |
| [`Merge-DeploymentSettings`](docs/functions/Merge-DeploymentSettings.md) | Fills in a solution's deployment settings template with the values for one environment. |

## Security groups and teams

Two tasks give people access to the environment through Entra ID security groups. The `ensureEntraSecurityGroups` task makes sure that the groups in [`entraGroups`](#entragroups) exist. It runs in the `Provision` stage. The `ensureDataverseTeams` task makes sure that the group teams in [`dataverseTeams`](#dataverseteams) exist, with their security roles. It runs in the `Deploy` stage, after `importSolutions`, because a team's roles may come from a solution. When the configuration has no groups or no teams, the task does nothing, and doesn't sign in. In the `Init` stage, before `connectAzure` signs in, the `checkPowerPlatformSecurity` task checks the settings.

`Assert-EntraSecurityGroup` finds each group by its display name, through Microsoft Graph. Display names aren't unique in Entra ID, so the deployment stops when more than one group has the name. It also stops when the group isn't a security group. When there's no group with the name, the function creates a security group that isn't mail-enabled, with the deployment's identity as its owner. When the description differs, it updates it. The deployment never deletes a group, and doesn't add or remove its members.

When the deployment's identity can't create groups, set `EntraGroupsLookupOnly` to true. The deployment then only finds the groups. A missing group stops the run, and a different description is reported and left as it is.

`Assert-DataverseGroupTeam` finds each team by its group and membership type, through the Dataverse Web API. It creates a missing team in the root business unit, and renames a team whose name differs. Then it gives the team the roles in the configuration, from the team's business unit. It removes the roles that the configuration doesn't list, but only with `PowerPlatformAllowDestructive`, because that takes access away. The deployment checks every change before it makes any, so a removal that it can't make stops the run before it changes the team. A role that doesn't exist stops the run too.

A team's group doesn't have to be in `entraGroups`. When it isn't, or `ensureEntraSecurityGroups` is skipped, the task looks the group up by its display name.

In what-if mode, the functions don't change anything. A role that doesn't exist gives a warning, because a solution that the run would import may add it.

The deployment's identity needs these permissions:

- In Microsoft Graph, permission to read groups, such as `Group.Read.All`. To create groups, it needs `Group.Create` as well. The deployment makes its identity an owner of each group that it creates, so it can update those groups with only `Group.Create`. To update the description of a group that it didn't create, it must own the group, or have `Group.ReadWrite.All`.
- In the environment, the System Administrator security role.

### Properties

| Name                            | Default Value | ENV Override                            | Description |
| ------------------------------- | ------------- | --------------------------------------- | ----------- |
| `SkipEnsureEntraSecurityGroups` | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_ENTRA_GROUPS` | When true, the `ensureEntraSecurityGroups` task doesn't check or create the groups in `entraGroups`. |
| `EntraGroupsLookupOnly`         | $false        | `ZF_DEPLOY_PP_ENTRA_GROUPS_LOOKUP_ONLY` | When true, the deployment only finds the groups in `entraGroups`, and never creates or changes them. A missing group stops the run. |
| `SkipEnsureDataverseTeams`      | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_TEAMS`        | When true, the `ensureDataverseTeams` task doesn't check or create the teams in `dataverseTeams`. |

### Tasks

| Name                           | Description |
| ------------------------------ | ----------- |
| `ensureEntraSecurityGroups`    | Makes sure that the security groups in `entraGroups` exist. Runs in the `Provision` stage. |
| `ensureDataverseTeams`         | Makes sure that the group teams in `dataverseTeams` exist, with their security roles. Runs in the `Deploy` stage, after `importSolutions`. |
| `checkPowerPlatformSecurity`   | Checks the `entraGroups`, `dataverseTeams`, `applicationUsers` and `rolePrivileges` settings. Runs in the `Init` stage, before `connectAzure` signs in, unless all four tasks are skipped. |
| `runEnsureEntraSecurityGroups` | Signs in with `connectAzure`, and calls `Assert-EntraSecurityGroup` for each group. Runs as part of `ensureEntraSecurityGroups`, and only when the configuration has groups. |
| `runEnsureDataverseTeams`      | Signs in with `connectAzure`, and calls `Assert-DataverseGroupTeam` for each team. Runs as part of `ensureDataverseTeams`, and only when the configuration has teams. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Assert-EntraSecurityGroup`](docs/functions/Assert-EntraSecurityGroup.md) | Makes sure that an Entra ID security group exists, with the description in the configuration. |
| [`Assert-DataverseGroupTeam`](docs/functions/Assert-DataverseGroupTeam.md) | Makes sure that a Dataverse group team exists for an Entra ID security group, with the name and security roles in the configuration. |

## Application users and role privileges

Two more tasks run in the `Deploy` stage, after `importSolutions`, because a role or a privilege may come from a solution. The `ensureApplicationUsers` task makes sure that the application users in [`applicationUsers`](#applicationusers) exist, with their security roles. The `ensureRolePrivileges` task gives the security roles in [`rolePrivileges`](#roleprivileges) the privileges in the configuration. When the configuration has no application users or no roles, the task does nothing, and doesn't sign in. The `checkPowerPlatformSecurity` task checks these settings too.

`Assert-DataverseApplicationUser` finds each application user by the application's client ID, through the Dataverse Web API. It creates a missing user in the root business unit, and enables a disabled user. Then it gives the user the roles in the configuration, in the same way as a team's roles. Removing a role that the configuration doesn't list needs `PowerPlatformAllowDestructive`. The deployment never deletes or disables an application user.

> **Warning:** don't list the deployment's own application in `applicationUsers` without the System Administrator role. With `PowerPlatformAllowDestructive`, the deployment would remove the role from its own user, and the rest of the run, and later runs, would fail.

`Assert-DataverseRolePrivilege` finds each role by its name in the root business unit. Dataverse copies the role's privileges to the role's copy in each child business unit. For each privilege in the configuration, the function compares the depth with the role's current depth:

- A privilege that the role doesn't have is added.
- A higher depth is set.
- A lower depth is set only with `PowerPlatformAllowDestructive`, because it takes access away. The function removes the privilege, then adds it at the new depth.
- The depth `None` removes the privilege, also only with `PowerPlatformAllowDestructive`.

After it makes its changes, the function reads the role's privileges again, and stops the run when a depth isn't the one that it set. A depth that the privilege can't have stops the run, and the error lists the depths that it can have. A role or a privilege that doesn't exist stops the run too. In what-if mode, it gives a warning instead, because a solution that the run would import may add it.

The deployment checks every change before it makes any, so a change that it can't make stops the run before it changes the user or the role. The deployment's identity needs the System Administrator security role in the environment.

### Properties

| Name                         | Default Value | ENV Override                                 | Description |
| ---------------------------- | ------------- | -------------------------------------------- | ----------- |
| `SkipEnsureApplicationUsers` | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_APPLICATION_USERS` | When true, the `ensureApplicationUsers` task doesn't check or create the application users in `applicationUsers`. |
| `SkipEnsureRolePrivileges`   | $false        | `ZF_DEPLOY_PP_SKIP_ENSURE_ROLE_PRIVILEGES`   | When true, the `ensureRolePrivileges` task doesn't check or change the privileges of the roles in `rolePrivileges`. |

### Tasks

| Name                        | Description |
| --------------------------- | ----------- |
| `ensureApplicationUsers`    | Makes sure that the application users in `applicationUsers` exist, are enabled, and have their security roles. Runs in the `Deploy` stage, after `importSolutions`. |
| `ensureRolePrivileges`      | Makes sure that the roles in `rolePrivileges` have the privileges in the configuration. Runs in the `Deploy` stage, after `importSolutions`. |
| `runEnsureApplicationUsers` | Signs in with `connectAzure`, and calls `Assert-DataverseApplicationUser` for each application user. Runs as part of `ensureApplicationUsers`, and only when the configuration has application users. |
| `runEnsureRolePrivileges`   | Signs in with `connectAzure`, and calls `Assert-DataverseRolePrivilege` for each role. Runs as part of `ensureRolePrivileges`, and only when the configuration has roles. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Assert-DataverseApplicationUser`](docs/functions/Assert-DataverseApplicationUser.md) | Makes sure that a Dataverse application user exists for an Entra ID application, is enabled, and has the security roles in the configuration. |
| [`Assert-DataverseRolePrivilege`](docs/functions/Assert-DataverseRolePrivilege.md) | Makes sure that a Dataverse security role has the privileges in the configuration, at the depths in the configuration. |

## Table data

The extension exports and restores the data of a list of Dataverse tables. It keeps each record's ID, so that systems that refer to records by ID still work. Two tasks do the work, and neither runs in a stage. Run each one on its own, when you need it:

```powershell
./deploy.ps1 -Tasks exportDataverseData

$env:ZF_DEPLOY_PP_ALLOW_DESTRUCTIVE = 'true'
$env:ZF_DEPLOY_PP_DATA_RESTORE_PREFIX = 'contoso-prod/20261216T120000Z'
./deploy.ps1 -Tasks restoreDataverseData
```

### Running an export

The `exportDataverseData` task exports the tables in [`dataTables`](#datatables) from the environment to a new folder, `<PowerPlatformDataPath>/<domain>/<time>`, such as `_data/contoso-prod/20261216T120000Z`. When the configuration has [`dataStorage`](#datastorage), the task uploads the export to the prefix `<prefix>/<time>` in the container. It then says which prefix to give the restore. The export changes nothing in Power Platform, so in what-if mode it still exports to the folder. It doesn't upload the export, but says where it would.

> **Warning:** an export holds the environment's data. Keep `PowerPlatformDataPath` out of source control, for example by adding `_data/` to `.gitignore`.

### Running a restore

The `restoreDataverseData` task restores one export into the environment. Set `PowerPlatformDataRestorePath` to the export's folder, or `PowerPlatformDataRestorePrefix` to its prefix in Azure Blob Storage. The prefix is in the container of `dataStorage`, unless `PowerPlatformDataRestoreContainerUrl` names another, such as the container of another environment's exports.

The restore overwrites records, so it needs `PowerPlatformAllowDestructive` in every environment, including production. The task works in these steps:

1. Before `connectAzure` signs in, it checks the settings and the safeguards.
2. It downloads the export, when it's in Blob Storage, to `<PowerPlatformDataPath>/<domain>/<time>-download`, and reads it.
3. It finds the users in [`dataRestore`](#datarestore) in the environment.
4. It backs up every record of each table in the export, from the environment, to `<PowerPlatformDataPath>/<domain>/<time>-before-restore`. With `dataStorage`, it uploads the backup to `<prefix>/<time>-before-restore`. It backs up whole tables, because the restore can overwrite any record that has the same ID as a record in the export. When the backup fails, the restore doesn't start.
5. It restores the export with `Import-DataverseTableData`, as described in [Restoring the data](#restoring-the-data).

A problem in steps 1 to 4 stops the task before it changes anything in the environment. In what-if mode, the task skips the backup, and lists the changes that the restore would make.

### Exporting the data

`Export-DataverseTableData` exports a list of tables to a folder, which must be empty or not exist. Each table is a logical name, or a hashtable with `name` and an OData `filter`, such as `"statecode eq 0"`, that selects the records to export. The export reads every column, through the Dataverse Web API. It also exports each many-to-many relationship between two of the tables, with only the associations between exported records.

The folder holds these files, as indented UTF-8 JSON:

| File | Contents |
| ---- | -------- |
| `manifest.json` | The format version (1), the time of the export, and the tables and relationships, with their filters and counts. |
| `tables/<table>.json` | The table's records, sorted by ID, as the Web API returns them. Each lookup has the annotation `Microsoft.Dynamics.CRM.lookuplogicalname`, which names the table that it refers to. |
| `manyToMany/<relationship>.json` | The relationship's associations, each with the IDs of its two records. |

The export writes the manifest last, so a folder without one holds an export that didn't finish. The manifest doesn't record the environment, because an export can end up in source control, such as seed data. Two exports of the same data give the same table files, so source control shows only the records that changed.

`Read-DataverseTableData` reads a folder back, and checks it against the manifest. Its result is the `-Data` of `Import-DataverseTableData`.

### Keeping exports in Azure Blob Storage

`Copy-DataverseTableDataToBlob` uploads an export folder to blobs under a prefix in a container, such as `contoso-prod/20261216T120000Z`, with the same paths as in the folder. `Copy-DataverseTableDataFromBlob` downloads one to an empty folder, for `Read-DataverseTableData`.

- **Sign-in:** both functions use the Azure sign-in from `connectAzure`, and never account keys or SAS tokens. The deployment's identity needs a data role on the storage account or the container: `Storage Blob Data Contributor` to upload, or `Storage Blob Data Reader` to download. Owner and Contributor aren't enough, because they only manage the account.
- **ADLS Gen2:** the functions use the Blob Storage REST API, which also works on accounts with a hierarchical namespace. Use the account's `.blob.` URL, not its `.dfs.` URL.
- **Size:** an upload sends each table's file in one request, so the file can be up to 5,000 MiB, and each request can take up to an hour.
- **Safety:** an upload checks the folder first, and refuses a prefix that already has blobs or is inside another export. Both functions copy the manifest last, so an export without a manifest is a copy that didn't finish.

### Load order

A record can only refer to a record that exists. So a table loads after the tables that its lookups refer to. `Get-DataverseTableLoadOrder` reads the tables' metadata from the target environment through the Dataverse Web API, and sorts them. Tables that could load in either order keep the order of the list.

When the lookups form a cycle, such as two tables with lookups to each other, no order works. The restore then loads the records in two passes. The first pass creates every record, without some of the lookups. The second pass sets those lookups, once every record exists. The function chooses the lookups that wait for the second pass:

- A lookup from a table to itself always waits.
- In a cycle, it chooses a table on the cycle. It prefers the table that needs the fewest lookups to wait, then the one that the most other tables wait for, then the first in the list.
- A lookup that Dataverse requires (`SystemRequired`), or can't update, can't wait. When only such lookups could break a cycle, the function stops with an error that names the tables on the cycle.
- A lookup that Dataverse can only set on a record that exists always waits, and doesn't affect the order.

Lookups to tables that aren't in the list don't affect the order. The records that they refer to must exist in the target environment.

The function also lists the many-to-many relationships between the tables, and the file and image columns, which the restore won't copy.

### Restoring the data

`Import-DataverseTableData` restores the records of a list of tables. It creates each record that doesn't exist, and overwrites each one that does, with an upsert. It leaves alone the records in the environment that aren't in the data. Overwriting records can't be undone, so a restore needs `PowerPlatformAllowDestructive` in every environment.

It works in these steps:

1. It checks the data and the owners, and reads which records exist. It also checks that each record that a lookup or a many-to-many relationship refers to is in the data or in the environment. A problem stops the restore before it writes anything.
2. It activates each inactive record that the data makes active, because Dataverse doesn't allow changes to some inactive records.
3. The first pass creates or updates the records, table by table, in the load order, without the lookups that wait for the second pass.
4. The second pass sets those lookups.
5. It sets the state (`statecode` and `statuscode`) of each other record that isn't a new active record, because Dataverse creates records active. It skips the records that already have their state.
6. It adds the many-to-many relationships in the data that the environment doesn't have. It never removes one.

Each step sends its requests in batches of 100. Dataverse saves each batch completely or not at all. When a batch fails, the restore stops, and the batches before it stay saved. The error says which batches Dataverse saved.

Other details:

- **Owners:** each record of a user-owned table gets the owner in the data. The owner needs its `Microsoft.Dynamics.CRM.lookuplogicalname` annotation, which says whether it's a user or a team. An owner map can change an owner's ID, such as for a user whose ID differs in the target. The restore stops when a mapped owner doesn't exist. The default owner replaces an owner that isn't an enabled user, or a team that can own records, in the environment. Without a default owner, the restore stops, and lists the missing owners.
- **Created on:** a new record keeps its original creation date, through `overriddencreatedon`. Dataverse can't change the date of a record that exists.
- **Custom logic:** by default, the restore bypasses the environment's custom plugins and workflows, and doesn't start Power Automate flows. So it doesn't send emails or change other records. Bypassing custom logic needs the `prvBypassCustomBusinessLogic` privilege, which the System Administrator role has. Use `-RunCustomLogic`, or `dataRestore.runCustomLogic`, to let them run.
- **File and image columns:** the restore doesn't copy them yet, and gives a warning for each table that has them.
- **Closed records:** some tables, such as cases and opportunities, close their records with their own messages, so Dataverse doesn't let the restore set their states. Dataverse also doesn't allow changes to some records once they're closed. A restore of these tables can fail.

### Properties

| Name                                   | Default Value | ENV Override                              | Description |
| -------------------------------------- | ------------- | ----------------------------------------- | ----------- |
| `PowerPlatformDataPath`                | `_data`       | `ZF_DEPLOY_PP_DATA_PATH`                  | The folder that the exports, the backups and the downloads go to, each in a subfolder `<domain>/<time>`. A relative path is relative to the deployment script's folder. |
| `PowerPlatformDataRestorePath`         |               | `ZF_DEPLOY_PP_DATA_RESTORE_PATH`          | The folder of the export that `restoreDataverseData` restores. A relative path is relative to the deployment script's folder. |
| `PowerPlatformDataRestorePrefix`       |               | `ZF_DEPLOY_PP_DATA_RESTORE_PREFIX`        | The prefix in Azure Blob Storage of the export that `restoreDataverseData` restores, such as `contoso-prod/20261216T120000Z`. |
| `PowerPlatformDataRestoreContainerUrl` |               | `ZF_DEPLOY_PP_DATA_RESTORE_CONTAINER_URL` | The container of the export in `PowerPlatformDataRestorePrefix`. It applies only with that property. The default is `dataStorage.containerUrl`. |

### Tasks

| Name                        | Description |
| --------------------------- | ----------- |
| `exportDataverseData`       | Exports the tables in `dataTables` to a folder, and uploads the export when the configuration has `dataStorage`. Runs only when you ask for it. |
| `restoreDataverseData`      | Backs up the tables in an export from the environment, and then restores the export. Needs `PowerPlatformAllowDestructive`. Runs only when you ask for it. |
| `checkDataverseDataExport`  | Checks the settings of `exportDataverseData`, before `connectAzure` signs in. Runs as part of `exportDataverseData`. |
| `checkDataverseDataRestore` | Checks the settings of `restoreDataverseData`, and the safeguards, before `connectAzure` signs in. Runs as part of `restoreDataverseData`. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Copy-DataverseTableDataFromBlob`](docs/functions/Copy-DataverseTableDataFromBlob.md) | Downloads a data export from Azure Blob Storage to a folder. |
| [`Copy-DataverseTableDataToBlob`](docs/functions/Copy-DataverseTableDataToBlob.md) | Uploads a data export from a folder to Azure Blob Storage. |
| [`Export-DataverseTableData`](docs/functions/Export-DataverseTableData.md) | Exports the records of some Dataverse tables, and the many-to-many relationships between them, to JSON files in a folder. |
| [`Get-DataverseTableLoadOrder`](docs/functions/Get-DataverseTableLoadOrder.md) | Works out the order in which to restore the data of some Dataverse tables, and which lookups to set in a second pass, from the lookups between the tables. |
| [`Import-DataverseTableData`](docs/functions/Import-DataverseTableData.md) | Restores the records of some Dataverse tables, with their IDs, lookups, owners, states and many-to-many relationships. |
| [`Read-DataverseTableData`](docs/functions/Read-DataverseTableData.md) | Reads the files of a data export from a folder, ready for Import-DataverseTableData. |

## Smoke tests

The `testPowerPlatformEnvironment` task checks, after a deployment, that the environment works at all. It runs in the `Test` stage, and checks the tables and apps in [`smokeTests`](#smoketests) through the Dataverse Web API. It only reads. It makes every check, and then fails the deployment if a check failed. When the configuration has no tables or apps, it does nothing, and doesn't sign in. In the `Init` stage, before `connectAzure` signs in, the `checkPowerPlatformSmokeTests` task checks the setting.

`Invoke-DataverseSmokeTest` makes these checks:

- Each table exists, and the test can read up to 5 of its records. A table with `minimumRecords` must have at least that many records, and the test reads up to that many. It reads only each record's ID, so that a large minimum stays quick.
- Each app exists: a model-driven app, or else a canvas app, with that unique name or display name. When two apps have the same display name, either one passes the check, so use the unique name to check a particular app.

An error from Dataverse, such as a missing privilege, fails the check, and the message says why. The deployment's identity needs permission to read each table and app, which the System Administrator role gives.

The task doesn't depend on `importSolutions`, so you can run the `Test` stage on its own against an environment that an earlier run deployed. In what-if mode, a failed check gives a warning, because the run didn't import the solutions. When a what-if run would create the environment, the task doesn't run the checks.

### Properties

| Name                          | Default Value | ENV Override                    | Description |
| ----------------------------- | ------------- | ------------------------------- | ----------- |
| `SkipPowerPlatformSmokeTests` | $false        | `ZF_DEPLOY_PP_SKIP_SMOKE_TESTS` | When true, the `testPowerPlatformEnvironment` task doesn't run the smoke tests. |

### Tasks

| Name                           | Description |
| ------------------------------ | ----------- |
| `testPowerPlatformEnvironment` | Checks that the tables and apps in `smokeTests` exist, and that each table's records can be read. Runs in the `Test` stage. |
| `checkPowerPlatformSmokeTests` | Checks the `smokeTests` setting. Runs in the `Init` stage, before `connectAzure` signs in. |
| `runPowerPlatformSmokeTests`   | Signs in with `connectAzure`, and calls `Invoke-DataverseSmokeTest`. Runs as part of `testPowerPlatformEnvironment`, and only when the setting lists tables or apps. |

### Functions

| Name | Description |
| ---- | ----------- |
| [`Invoke-DataverseSmokeTest`](docs/functions/Invoke-DataverseSmokeTest.md) | Checks that the tables and apps of a deployment exist in a Dataverse environment, and that each table's records can be read. |

<!-- END_GENERATED_HELP -->
