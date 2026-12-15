# Contoso AWOM · Azure Function App (`func-contoso-awom-dev`)

A complete .NET isolated-worker Function App used by demos **D6** (custom connector) and **D8** (Service Bus).

| Function | Trigger | Route / source | Used by |
|---|---|---|---|
| `GetAssetRisk` | HTTP GET (function key) | `/api/assets/{assetId}/risk` | Custom connector **Contoso Asset Risk API** |
| `CreateMaximoWorkOrder` | HTTP POST (function key) | `/api/maximo/workorders` | `ProcessWorkOrderEvent`, flow **INT \| Push WO to Maximo** |
| `GetMaximoWorkOrder` | HTTP GET (function key) | `/api/maximo/workorders/{wonum}` | Checking results in the demo |
| `ProcessWorkOrderEvent` | Service Bus queue | `workorder-events` | Dataverse service endpoint (step on `cu_workorder` Update of `cu_status`) |

## Files

| File | Purpose |
|---|---|
| `Contoso.AWOM.Functions.csproj` | net8.0, Functions worker 2.x, ASP.NET Core integration, Service Bus extension |
| `Program.cs` | Host builder, App Insights, DI, named `HttpClient`s, `DefaultAzureCredential` |
| `Models.cs` | Request/response records, `cu_status` choice values (415,200,000 +) |
| `AssetRiskFunctions.cs` / `AssetRiskCalculator.cs` | Deterministic simulated risk model |
| `MaximoWorkOrderFunctions.cs` | Simulated Maximo: idempotent create, `[FAIL]` in title returns 503 |
| `ServiceBusProcessor.cs` | `ProcessWorkOrderEvent`: parse, route, call Maximo, complete / dead-letter / retry |
| `RemoteExecutionContextParser.cs` | Reads the Dataverse JSON `RemoteExecutionContext` without Microsoft.Xrm.Sdk |
| `MaximoClient.cs` | Outbound call + transient vs non-transient classification |
| `DataverseWriteBack.cs` | Writes `cu_maximowonum` back via Dataverse Web API with managed identity (optional) |
| `host.json` | Logging, `api` route prefix, Service Bus concurrency |
| `local.settings.sample.json` | Copy to `local.settings.json` for local runs (never commit the real one) |
| `deploy.ps1` / `deploy.sh` | az CLI deployment (idempotent) + `func azure functionapp publish` |

## Prerequisites

- .NET 8 SDK (or later), Azure Functions Core Tools v4, Azure CLI 2.60+, an Azure subscription where you can create resources and role assignments.
- For local Service Bus testing: Azurite (`npm i -g azurite`) and your own account granted **Azure Service Bus Data Receiver** on the queue.

> .NET 8 LTS reached end of support in November 2026. The course uses `net8.0` to match the case study.
> For new production work set `<TargetFramework>net10.0</TargetFramework>` and deploy with `-RuntimeVersion 10.0`. No code changes are needed.

## Run locally

```powershell
cd handbook/code/azure-function
Copy-Item local.settings.sample.json local.settings.json
azurite --silent &      # or start Azurite from VS Code
func start
# in another terminal
curl http://localhost:7071/api/assets/MX-100102/risk
```

Function keys are not enforced by the local host, so no header is needed locally.

## Deploy to Azure

```powershell
az login
az account set --subscription "<your subscription>"
# Service Bus first (creates the queue the trigger listens to)
../servicebus/create-servicebus.ps1 -Location westeurope
./deploy.ps1 -Location westeurope -DataverseUrl https://<org>.crm.dynamics.com
```

The script prints the connector key, the value for env var `cu_AssetRiskApiHost`, and the Key Vault secret reference for `cu_AssetRiskApiKey`.

## Authentication options (dev → production)

1. **Function keys (dev, this sample).** `AuthorizationLevel.Function`; callers send `x-functions-key`. One named key per caller so you can rotate independently. A key is a shared secret: it identifies a caller, not a user.
2. **App Service Authentication ("Easy Auth") with Microsoft Entra ID (production).** Set the functions to `AuthorizationLevel.Anonymous`, enable Authentication on the Function App with the Microsoft identity provider, require authentication, and set the allowed audience to the API app registration (`api://contoso-awom-risk-api`). The custom connector switches to OAuth 2.0 (Microsoft Entra ID). Read the caller from the `X-MS-CLIENT-PRINCIPAL` header if you need it.
3. **API Management in front.** APIM validates the JWT (`validate-jwt`), applies `rate-limit-by-key`, and calls the Function with its own managed identity (`authentication-managed-identity`). Use this when several consumers share the API.

## Managed identity for the Dataverse write-back

1. `deploy.ps1` enables the system-assigned identity.
2. Power Platform admin center → **Environments** → *Contoso-AWOM-Dev* → **Settings** → **Users + permissions** → **Application users** → **New app user** → select the Function App's managed identity (enterprise application), business unit *Contoso Utilities*, security role with Read/Write on Work Order.
3. Set app setting `DataverseUrl`.

## Testing the dead-letter paths (demo D8)

- **Whole Maximo down → retry → dead-letter → resubmit:** set app setting `SimulateMaximoOutage=true`
  (`az functionapp config appsettings set -g rg-contoso-awom-dev -n func-contoso-awom-dev --settings SimulateMaximoOutage=true`),
  approve a work order, and watch the message being redelivered until the queue's `MaxDeliveryCount` (3 in the demo queue);
  it then moves to the dead-letter queue with reason `MaxDeliveryCountExceeded`. Set the setting back to `false` and
  re-send the message from Service Bus Explorer: it now succeeds.
- **One bad record:** a work order whose title contains `[FAIL]` always gets a 503, so it dead-letters even when Maximo is "up".
- **Poison → dead-letter now:** send any non-JSON text to the queue from Service Bus Explorer. The function dead-letters it at once with reason `InvalidMessage`.

Note: changing an app setting restarts the app, which also clears the simulated Maximo's in-memory store.
