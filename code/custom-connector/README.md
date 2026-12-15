# Contoso Asset Risk API · custom connector

The connector definition used in demo **D6**. It fronts the Azure Function App `func-contoso-awom-dev`
(see `../azure-function`).

| File | Purpose |
|---|---|
| `apiDefinition.swagger.json` | OpenAPI **2.0** definition (custom connectors require 2.0). Operations `GetAssetRisk`, `CreateMaximoWorkOrder`, `GetMaximoWorkOrder`. API key security on header `x-functions-key`. |
| `apiProperties.json` | Connection parameter (`api_key`, secure string), brand colour, and the **Set host URL** policy (`dynamichosturl`) that reads env var `cu_AssetRiskApiHost`. If your tenant rejects the env-var expression in a policy, delete the policy and keep the `host` value in the OpenAPI file; then update the host per environment in the pipeline (see Module 05 §05.4). |
| `script.csx` | Optional custom code (C# script): adds a correlation ID and a `riskColour` field. |
| `settings.json` | Settings file for `paconn` (fill `environment` and, after the first create, `connectorId`). |

Add your own 1:1 PNG as `icon.png` (any 230×230 icon) or drop `--icon` from the commands.

## Prerequisites

- Function App deployed (`../azure-function/deploy.ps1`) and its connector key.
- Solution **ContosoAWOM** (publisher prefix `cu`) in environment *Contoso-AWOM-Dev*, containing env var
  `cu_AssetRiskApiHost` (Text) = `https://func-contoso-awom-dev.azurewebsites.net`.
- Power Platform CLI (`pac`) — or Python 3 + `pip install paconn` for the older tool.

## Option A · Power Platform CLI (recommended, solution-aware)

```powershell
pac auth create --name awom-dev --environment "https://<org>.crm.dynamics.com"
pac connector create `
  --api-definition-file .\apiDefinition.swagger.json `
  --api-properties-file .\apiProperties.json `
  --script-file .\script.csx `
  --solution-unique-name ContosoAWOM
# later changes
pac connector list
pac connector update --connector-id <id> --api-definition-file .\apiDefinition.swagger.json --api-properties-file .\apiProperties.json
# pull the current definition down (e.g. after editing in the portal)
pac connector download --connector-id <id> --outputDirectory .\downloaded
```

## Option B · paconn (legacy CLI, still used for certification submissions)

```powershell
pip install paconn
paconn login                       # device-code sign-in
paconn validate --api-def apiDefinition.swagger.json
paconn create --api-prop apiProperties.json --api-def apiDefinition.swagger.json --script script.csx
paconn update --settings settings.json
```

`paconn create` does not put the connector in a solution. Add it afterwards: **Solutions** → *ContosoAWOM* →
**Add existing** → **Automation** → **Custom connector**.

## Option C · Maker portal (what demo D6 shows)

make.powerapps.com → **Solutions** → *ContosoAWOM* → **New** → **Automation** → **Custom connector** →
**Import an OpenAPI file** → select `apiDefinition.swagger.json`.

## After creation

1. **Test** tab → **New connection** → paste the function key → operation `GetAssetRisk`, assetId `MX-100102` → **Test operation** → 200.
2. Create connection reference `cu_CR_AssetRiskApi` in the solution for flows.
3. Add the connector to the DLP policy *Contoso Baseline* (Business group). Custom connectors are classified by host URL pattern or individually.

## Production: Microsoft Entra ID OAuth 2.0

Replace `securityDefinitions` with:

```json
"securityDefinitions": {
  "oauth2_auth": {
    "type": "oauth2",
    "flow": "accessCode",
    "authorizationUrl": "https://login.microsoftonline.com/common/oauth2/authorize",
    "tokenUrl": "https://login.windows.net/common/oauth2/authorize",
    "scopes": {}
  }
}
```

and in `apiProperties.json` set the connection parameter to `oauthSetting` with `identityProvider: "aad"`,
your client ID, resource URI `api://contoso-awom-risk-api`, and the client secret supplied at create time
(`pac connector create ... ` then set the secret in the **Security** tab, or reference a secret env var).
The easiest way to get a correct block is to configure OAuth once in the portal and run `pac connector download`.
