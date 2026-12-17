# ZeroFailed.Deploy.PowerPlatform

[![Build Status](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/actions/workflows/build.yml/badge.svg)](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/actions/workflows/build.yml)
[![License](https://img.shields.io/github/license/zerofailed/ZeroFailed.Deploy.PowerPlatform.svg)](https://github.com/zerofailed/ZeroFailed.Deploy.PowerPlatform/blob/main/LICENSE)

A [ZeroFailed](https://github.com/zerofailed/ZeroFailed) extension that provides deployment features for Microsoft Power Platform environments and Dataverse solutions.

> **Status:** under development. So far, the extension checks the Power Platform settings in each environment's configuration, can sign the Power Platform CLI in, and has the what-if mode and the production safeguards that later tasks will use. It creates the Power Platform environment, or checks that its settings match the configuration, and links it to a pay-as-you-go billing policy. It turns Managed Environments on or off, and sets the audit settings. It creates Entra ID security groups, and the Dataverse group teams that give them security roles. It creates application users with their security roles, and sets the privileges of security roles. It exports the data of the tables in each environment's configuration to a folder or Azure Blob Storage, and restores an export after it backs up the same tables, keeping each record's ID. It imports the solutions that ZeroFailed.Build.PowerPlatform packed, with each environment's values for their environment variables and connection references. It reports the components that failed when an import fails. After a deployment, it checks that the expected tables and apps exist, and that the tables' records can be read. No version has been released.

## Overview

| Component Type | Included | Notes |
| -------------- | -------- | ----- |
| Tasks          | yes      | |
| Functions      | yes      | |
| Processes      | no       | Designed to be compatible with the default process provided by the [ZeroFailed.Deploy.Common](https://github.com/zerofailed/ZeroFailed.Deploy.Common) extension |

For more information about the different component types, please refer to the [ZeroFailed documentation](https://github.com/zerofailed/ZeroFailed/blob/main/README.md#extensions).

The planned feature groups are listed below. Each one will be documented on the [HELP page](./HELP.md) as it is added.

- **Environments:**
  - ensure a pay-as-you-go billing policy and the environments linked to it;
  - Managed Environment features;
  - auditing settings;
  - environment copies.
- **Security:**
  - ensure Entra security groups;
  - Dataverse teams linked to those groups;
  - application users;
  - security role privileges.
- **Solution deployment:**
  - import solutions, unmanaged or managed, with deployment settings;
  - publish customisations;
  - smoke tests.
- **Backup and restore:**
  - environment backups;
  - table data export and restore, preserving record IDs.

Every task can be re-run safely. Destructive operations support a what-if mode, and take a backup first.

The extension depends on [ZeroFailed.Deploy.Azure](https://github.com/zerofailed/ZeroFailed.Deploy.Azure), which brings in [ZeroFailed.Deploy.Common](https://github.com/zerofailed/ZeroFailed.Deploy.Common). Use it together with [ZeroFailed.Build.PowerPlatform](https://github.com/zerofailed/ZeroFailed.Build.PowerPlatform), which builds the solution artefacts this extension deploys.

## Pre-requisites

Using the features in this extension requires:

- PowerShell 7.4 or later
- The [Power Platform CLI](https://learn.microsoft.com/power-platform/developer/cli/introduction) (`pac`). If it isn't installed, the deployment installs it as a .NET global tool, which needs the .NET SDK.
- The `Az.Accounts` PowerShell module

## Building this extension

```pwsh
./build.ps1
```

This runs the build and the Pester tests, using [ZeroFailed.Build.PowerShell](https://github.com/zerofailed/ZeroFailed.Build.PowerShell).
