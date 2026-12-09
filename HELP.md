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

<!-- END_GENERATED_HELP -->
