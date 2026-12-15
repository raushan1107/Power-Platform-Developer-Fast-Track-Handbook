#!/usr/bin/env bash
# Deploys the Contoso AWOM Function App (func-contoso-awom-dev). Bash twin of deploy.ps1.
# Prerequisites: Azure CLI 2.60+ (az login), Azure Functions Core Tools v4, .NET 8 SDK (or later).
# Usage: LOCATION=westeurope DATAVERSE_URL=https://<org>.crm.dynamics.com ./deploy.sh
set -euo pipefail

LOCATION="${LOCATION:-westeurope}"
RG="${RG:-rg-contoso-awom-dev}"
APP="${APP:-func-contoso-awom-dev}"
STORAGE="${STORAGE:-stcontosoawomdev}"
SBNS="${SBNS:-sb-contoso-awom-dev}"
QUEUE="${QUEUE:-workorder-events}"
KV="${KV:-kv-contoso-awom-dev}"
DATAVERSE_URL="${DATAVERSE_URL:-}"
RUNTIME_VERSION="${RUNTIME_VERSION:-8.0}"   # use 10.0 for new production work
SKIP_KEYVAULT="${SKIP_KEYVAULT:-false}"

step() { printf '\n==> %s\n' "$1"; }

step "Resource group $RG"
az group create --name "$RG" --location "$LOCATION" --tags app=AWOM env=dev -o none

step "Storage account $STORAGE"
az storage account create --name "$STORAGE" --resource-group "$RG" --location "$LOCATION" \
  --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 --allow-blob-public-access false -o none

step "Function App $APP (Flex Consumption)"
if ! az functionapp show --name "$APP" --resource-group "$RG" -o none 2>/dev/null; then
  # Fallback if Flex is unavailable: --consumption-plan-location "$LOCATION" --functions-version 4 --os-type Windows
  az functionapp create --name "$APP" --resource-group "$RG" --storage-account "$STORAGE" \
    --flexconsumption-location "$LOCATION" --runtime dotnet-isolated --runtime-version "$RUNTIME_VERSION" -o none
fi

step "Managed identity"
PRINCIPAL_ID=$(az functionapp identity assign --name "$APP" --resource-group "$RG" --query principalId -o tsv)

step "Function keys"
CONNECTOR_KEY=$(az functionapp keys set --name "$APP" --resource-group "$RG" --key-type functionKeys \
  --key-name powerplatform-connector --query value -o tsv)
MAXIMO_KEY=$(az functionapp keys set --name "$APP" --resource-group "$RG" --key-type functionKeys \
  --key-name servicebus-processor --query value -o tsv)

step "App settings"
HOST=$(az functionapp show --name "$APP" --resource-group "$RG" --query defaultHostName -o tsv)
az functionapp config appsettings set --name "$APP" --resource-group "$RG" -o none --settings \
  "ServiceBusConnection__fullyQualifiedNamespace=${SBNS}.servicebus.windows.net" \
  "WorkOrderQueueName=${QUEUE}" \
  "MaximoBaseUrl=https://${HOST}/api" \
  "MaximoApiKey=${MAXIMO_KEY}" \
  "DataverseUrl=${DATAVERSE_URL}" \
  "RiskModelVersion=sim-1.0" \
  "SimulateMaximoOutage=false"

step "Service Bus Data Receiver role on the queue"
if QUEUE_ID=$(az servicebus queue show --resource-group "$RG" --namespace-name "$SBNS" --name "$QUEUE" --query id -o tsv 2>/dev/null); then
  az role assignment create --assignee-object-id "$PRINCIPAL_ID" --assignee-principal-type ServicePrincipal \
    --role "Azure Service Bus Data Receiver" --scope "$QUEUE_ID" -o none
else
  echo "WARNING: queue not found. Run ../servicebus/create-servicebus.ps1 then re-run." >&2
fi

if [ "$SKIP_KEYVAULT" != "true" ]; then
  step "Key Vault $KV"
  if ! az keyvault show --name "$KV" --resource-group "$RG" -o none 2>/dev/null; then
    az keyvault create --name "$KV" --resource-group "$RG" --location "$LOCATION" --enable-rbac-authorization true -o none
  fi
  KV_ID=$(az keyvault show --name "$KV" --query id -o tsv)
  ME=$(az ad signed-in-user show --query id -o tsv)
  az role assignment create --assignee "$ME" --role "Key Vault Secrets Officer" --scope "$KV_ID" -o none
  DV_SP=$(az ad sp show --id 00000007-0000-0000-c000-000000000000 --query id -o tsv)
  az role assignment create --assignee-object-id "$DV_SP" --assignee-principal-type ServicePrincipal \
    --role "Key Vault Secrets User" --scope "$KV_ID" -o none
  az provider register --namespace Microsoft.PowerPlatform -o none
  echo "Waiting 30s for RBAC propagation..."; sleep 30
  az keyvault secret set --vault-name "$KV" --name AssetRiskApiKey --value "$CONNECTOR_KEY" -o none
  SUB=$(az account show --query id -o tsv)
  echo "Env var cu_AssetRiskApiKey (Secret) value:"
  echo "  /subscriptions/${SUB}/resourceGroups/${RG}/providers/Microsoft.KeyVault/vaults/${KV}/secrets/AssetRiskApiKey"
fi

step "Build and publish"
func azure functionapp publish "$APP" --dotnet-isolated

step "Done"
echo "Risk API      : https://${HOST}/api/assets/{assetId}/risk"
echo "Connector key : ${CONNECTOR_KEY}"
echo "Env var cu_AssetRiskApiHost = https://${HOST}"
echo "Smoke test    : curl -H \"x-functions-key: ${CONNECTOR_KEY}\" https://${HOST}/api/assets/MX-100102/risk"
