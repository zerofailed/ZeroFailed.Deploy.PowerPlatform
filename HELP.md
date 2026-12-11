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

Inside a Power Platform setting, a name that the extension doesn't know is an error, because it's probably a typing mistake. So is a top-level name that starts with `pp` but isn't one of the extension's settings, such as `ppEnviroment`. The task doesn't check the other top-level settings, such as `azureTenantId`, because other extensions read them.

### ppEnvironment

The Power Platform environment to deploy to. The tasks that create and configure environments, and that deploy to them, are still to come. So far, only the check uses these settings.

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
        auditEnabled = $false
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
| `managed`       | True/false   | `$null`    | Whether the environment is a Managed Environment. When it's not set, the deployment doesn't change it. |
| `auditEnabled`  | True/false   | `$null`    | Whether auditing is on. When it's not set, the deployment doesn't change it. |
| `isProduction`  | True/false   | `$false`   | Whether the environment is a production environment. The deployment's safeguards for production depend on it. It must be true when `type` is `Production`. |
| `adoptExisting` | True/false   | `$false`   | When true, the deployment uses an environment that already exists, and never creates it or changes its type, region or language. |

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

The `connectPowerPlatform` task doesn't run in a stage of its own. Tasks that run `pac` list it as a dependency, so a deployment that doesn't need `pac` never signs it in. No task in the extension needs it yet.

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

## Solution import

These functions import solution zip files, such as the ones that [ZeroFailed.Build.PowerPlatform](https://github.com/zerofailed/ZeroFailed.Build.PowerPlatform) packs. No task calls them yet. The `importSolutions` task will.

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

### Functions

| Name | Description |
| ---- | ----------- |
| [`Import-DataverseSolution`](docs/functions/Import-DataverseSolution.md) | Imports a solution zip file into a Dataverse environment, and reports the components that failed when the import fails. |
| [`Get-DataverseImportJobReport`](docs/functions/Get-DataverseImportJobReport.md) | Reads a solution import job from Dataverse, with the components that failed. |

<!-- END_GENERATED_HELP -->
