# code/azure-devops — Power Platform Build Tools pipelines

Supports **Module 07 · ALM and DevOps** and **Demo D11** (Azure DevOps tab).
Uses Microsoft Power Platform Build Tools for Azure DevOps, v2 tasks:
`PowerPlatformToolInstaller@2`, `PowerPlatformWhoAmi@2`, `PowerPlatformSetSolutionVersion@2`, `PowerPlatformPublishCustomizations@2`,
`PowerPlatformExportSolution@2`, `PowerPlatformUnpackSolution@2`, `PowerPlatformPackSolution@2`, `PowerPlatformChecker@2`, `PowerPlatformImportSolution@2`.

| File | Trigger | What it does |
|---|---|---|
| `azure-pipelines-export.yml` | Manual | Optionally sets the version in Dev, publishes customisations, exports unmanaged + managed `ContosoAWOM`, unpacks (`Both`), commits to `export/ContosoAWOM-<BuildId>`, opens a PR with `az repos pr create`. |
| `azure-pipelines-release.yml` | Push to `main`, PRs to `main` | **Build**: stamps `major.minor.<BuildId>.0`, packs managed, runs solution checker (fails on any High issue), publishes artefact `drop`. **DeployTest** (environment `awom-test`) and **DeployProd** (environment `awom-prod`, approvals) import the same artefact with the matching deployment settings file. PRs run Build only. |

## One-time setup

1. Install **Power Platform Build Tools** from the Visual Studio Marketplace into the organisation.
2. Run `../alm/setup-spn.ps1` to create `sp-contoso-awom-alm` and application users in Dev, Test, Prod.
3. **Service connections** (Project settings → Service connections → New → *Power Platform*): `sc-powerplatform-awom-dev`, `sc-powerplatform-awom-test`, `sc-powerplatform-awom-prod`, each with the environment URL, tenant ID, application ID and either a client secret or workload identity federation.
4. **Environments** (Pipelines → Environments): `awom-test`, `awom-prod`. On `awom-prod` → *Approvals and checks* → add *Approvals* (Elena / CAB group) and optionally *Business hours* and *Branch control* (`refs/heads/main`).
5. **Repository permissions** for the export pipeline: the `<Project> Build Service` identity needs *Contribute*, *Create branch* and *Contribute to pull requests*.
6. **Branch policy** on `main`: require a PR and add *Build validation* with `azure-pipelines-release.yml`.
7. Place the YAML files in `pipelines/` in the repo and copy `deploymentSettings.*.json` from `../alm` to `deployment/settings/`.

## Notes

- The checker rule set `0ad12346-e108-40b8-a956-9a8f95ea18c9` is the *Solution Checker* rule set. Use the AppSource certification rule set only for ISV submissions.
- `StageAndUpgrade: true` imports as an upgrade in one step, so components deleted in Dev are removed downstream.
- Windows agents are used for maximum task compatibility; v2 tasks also run on Linux agents for most operations.
