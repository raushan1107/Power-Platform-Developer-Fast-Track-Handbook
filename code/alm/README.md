# code/alm — PAC CLI scripts, deployment settings and service principal setup

Supports **Module 07 · ALM and DevOps** and **Demo D10 · Solutions, env vars & pipelines** (also used by Demo D11).

| File | What it is |
|---|---|
| `pac-scripts.ps1` | PowerShell wrapper around PAC CLI: `Auth`, `SetVersion`, `Export`, `Unpack`, `ExportUnpack`, `Pack`, `Check`, `CreateSettings`, `Import`, `All`. Prints every `pac` command it runs. |
| `deploymentSettings.test.json` | Environment variable values and connection reference bindings for `Contoso-AWOM-Test`. |
| `deploymentSettings.prod.json` | Same for `Contoso-AWOM-Prod`. |
| `setup-spn.ps1` | Creates the Entra app registration `sp-contoso-awom-alm`, a client secret or GitHub federated credentials, application users in Dev/Test/Prod (`pac admin assign-user --application-user`), and optionally Key Vault access for Secret env vars. |

## Prerequisites

- Power Platform CLI: `dotnet tool install --global Microsoft.PowerApps.CLI.Tool` (or the Power Platform Tools VS Code extension). Check with `pac --version`.
- Azure CLI (`az`) for `setup-spn.ps1`.
- Environments `Contoso-AWOM-Dev`, `Contoso-AWOM-Test`, `Contoso-AWOM-Prod` (Prod as a Managed Environment). Update the URLs at the top of each script.
- Solution `ContosoAWOM` (publisher `contosoutilities`, prefix `cu`) in Dev with the env vars `cu_ApprovalThreshold`, `cu_AssetRiskApiHost`, `cu_MaximoBaseUrl`, `cu_ApprovalsTeamEmail`, `cu_AssetRiskApiKey` and connection references `cu_CR_Dataverse`, `cu_CR_Outlook`, `cu_CR_Approvals`, `cu_CR_Teams`, `cu_CR_AssetRiskApi`. The demos use one `ContosoAWOM` solution; production would use the segmented `ContosoAWOM_Core / _Apps / _Automation / _Integration`.

## Typical use

```powershell
# Copy this folder to <repo>/scripts so paths resolve relative to the repo root.
./scripts/pac-scripts.ps1 -Action ExportUnpack -Version 1.4.27.0      # Dev -> src/solutions/ContosoAWOM
git checkout -b feature/env-vars; git add src; git commit -m "Add env vars and connection refs"

./scripts/pac-scripts.ps1 -Action Pack                                # src -> out/ContosoAWOM_managed.zip
./scripts/pac-scripts.ps1 -Action Check                               # solution checker -> out/checker/*.sarif
./scripts/pac-scripts.ps1 -Action CreateSettings                      # skeleton -> deployment/settings/

$env:PP_CLIENT_ID='<app id>'; $env:PP_TENANT_ID='<tenant id>'; $env:PP_CLIENT_SECRET='<secret>'
./scripts/pac-scripts.ps1 -Action Import -Target Test -UseSpn         # managed import with test settings
```

## Filling in the deployment settings files

The values in the two JSON files are realistic examples. Before use, replace them with your tenant's values:

- **ConnectionId**: create each connection once in the target environment (owned by the service account), then copy its ID from Power Automate → *Connections* → select the connection (the ID is in the URL), or run `pac connection list` while authenticated to that environment.
- **ConnectorId** for the custom connector *Contoso Asset Risk API*: generated per tenant. Take it from the output of `pac solution create-settings` (the template file this script writes).
- **cu_AssetRiskApiKey**: the Key Vault *secret reference* path (`/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.KeyVault/vaults/<vault>/secrets/<name>`), never the secret value.
- All `Value` entries are strings, including numbers. An empty string leaves the env var without a current value (the default value applies).

## Security notes

- Do not commit client secrets. Prefer federated credentials (GitHub OIDC / Azure DevOps workload identity federation).
- The deployment settings files contain identifiers, not secrets, but protect them with branch policies like any production configuration.
- `System Administrator` is the pragmatic role for an import identity. If you use a least-privilege custom role, test a full import with it first.
