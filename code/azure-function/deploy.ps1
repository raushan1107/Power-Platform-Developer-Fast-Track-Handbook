<#
.SYNOPSIS
  Deploys the Contoso AWOM Function App (func-contoso-awom-dev) and its supporting resources.

.DESCRIPTION
  Creates (idempotently): resource group, storage account, Function App on the Flex Consumption
  plan (.NET isolated), Application Insights, system-assigned managed identity, app settings,
  two host-level function keys, and (optionally) Key Vault kv-contoso-awom-dev with the connector key.
  Then publishes the code with Azure Functions Core Tools.

  Prerequisites: Azure CLI 2.60+ (az login done), Azure Functions Core Tools v4, .NET 8 SDK (or later).
  Run from this folder:  ./deploy.ps1 -Location westeurope
  Run create-servicebus.ps1 (code/servicebus) first if you want the Service Bus trigger to start cleanly.

.NOTES
  Storage account and Key Vault names must be globally unique. Override them if the defaults are taken.
#>
[CmdletBinding()]
param(
    [string] $Location        = "westeurope",
    [string] $ResourceGroup   = "rg-contoso-awom-dev",
    [string] $FunctionApp     = "func-contoso-awom-dev",
    [string] $StorageAccount  = "stcontosoawomdev",
    [string] $ServiceBusNs    = "sb-contoso-awom-dev",
    [string] $QueueName       = "workorder-events",
    [string] $KeyVault        = "kv-contoso-awom-dev",
    [string] $DataverseUrl    = "",            # e.g. https://contoso-awom-dev.crm.dynamics.com (optional write-back)
    [string] $RuntimeVersion  = "8.0",         # use 10.0 for new production work (.NET 8 support ended Nov 2026)
    [switch] $SkipKeyVault
)

$ErrorActionPreference = "Stop"
function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }

Step "Resource group $ResourceGroup"
az group create --name $ResourceGroup --location $Location --tags app=AWOM env=dev | Out-Null

Step "Storage account $StorageAccount"
az storage account create --name $StorageAccount --resource-group $ResourceGroup --location $Location `
    --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 --allow-blob-public-access false | Out-Null

Step "Function App $FunctionApp (Flex Consumption, dotnet-isolated $RuntimeVersion)"
$exists = az functionapp show --name $FunctionApp --resource-group $ResourceGroup --query name -o tsv 2>$null
if (-not $exists) {
    # Flex Consumption is the recommended serverless plan. If it is not available in your region use:
    #   --consumption-plan-location $Location --functions-version 4 --os-type Windows
    az functionapp create --name $FunctionApp --resource-group $ResourceGroup `
        --storage-account $StorageAccount --flexconsumption-location $Location `
        --runtime dotnet-isolated --runtime-version $RuntimeVersion | Out-Null
}

Step "System-assigned managed identity"
$principalId = az functionapp identity assign --name $FunctionApp --resource-group $ResourceGroup --query principalId -o tsv

Step "Host-level function keys (one per caller, so each can be rotated on its own)"
$connectorKey = az functionapp keys set --name $FunctionApp --resource-group $ResourceGroup `
    --key-type functionKeys --key-name "powerplatform-connector" --query value -o tsv
$maximoKey = az functionapp keys set --name $FunctionApp --resource-group $ResourceGroup `
    --key-type functionKeys --key-name "servicebus-processor" --query value -o tsv

Step "App settings"
$hostName = az functionapp show --name $FunctionApp --resource-group $ResourceGroup --query defaultHostName -o tsv
az functionapp config appsettings set --name $FunctionApp --resource-group $ResourceGroup --settings `
    "ServiceBusConnection__fullyQualifiedNamespace=$ServiceBusNs.servicebus.windows.net" `
    "WorkOrderQueueName=$QueueName" `
    "MaximoBaseUrl=https://$hostName/api" `
    "MaximoApiKey=$maximoKey" `
    "DataverseUrl=$DataverseUrl" `
    "RiskModelVersion=sim-1.0" `
    "SimulateMaximoOutage=false" | Out-Null

Step "Grant the Function identity 'Azure Service Bus Data Receiver' on the queue (if it exists)"
$queueId = az servicebus queue show --resource-group $ResourceGroup --namespace-name $ServiceBusNs `
    --name $QueueName --query id -o tsv 2>$null
if ($queueId) {
    az role assignment create --assignee-object-id $principalId --assignee-principal-type ServicePrincipal `
        --role "Azure Service Bus Data Receiver" --scope $queueId | Out-Null
} else {
    Write-Warning "Queue not found. Run ../servicebus/create-servicebus.ps1, then re-run this script."
}

if (-not $SkipKeyVault) {
    Step "Key Vault $KeyVault (RBAC) with secret AssetRiskApiKey"
    $kvExists = az keyvault show --name $KeyVault --resource-group $ResourceGroup --query name -o tsv 2>$null
    if (-not $kvExists) {
        az keyvault create --name $KeyVault --resource-group $ResourceGroup --location $Location `
            --enable-rbac-authorization true | Out-Null
    }
    $kvId = az keyvault show --name $KeyVault --query id -o tsv
    $me   = az ad signed-in-user show --query id -o tsv
    az role assignment create --assignee $me --role "Key Vault Secrets Officer" --scope $kvId | Out-Null

    # Dataverse reads env-var secrets through its first-party app (app ID 00000007-0000-0000-c000-000000000000).
    $dataverseSp = az ad sp show --id "00000007-0000-0000-c000-000000000000" --query id -o tsv
    az role assignment create --assignee-object-id $dataverseSp --assignee-principal-type ServicePrincipal `
        --role "Key Vault Secrets User" --scope $kvId | Out-Null

    # Env-var secrets also need the Microsoft.PowerPlatform resource provider on the subscription.
    az provider register --namespace Microsoft.PowerPlatform | Out-Null

    Write-Host "Waiting 30s for RBAC propagation..."
    Start-Sleep -Seconds 30
    az keyvault secret set --vault-name $KeyVault --name "AssetRiskApiKey" --value $connectorKey | Out-Null
    $secretId = "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$ResourceGroup/providers/Microsoft.KeyVault/vaults/$KeyVault/secrets/AssetRiskApiKey"
    Write-Host "Env var cu_AssetRiskApiKey (type Secret) value:`n  $secretId"
}

Step "Build and publish"
func azure functionapp publish $FunctionApp --dotnet-isolated

Step "Done"
Write-Host "Risk API      : https://$hostName/api/assets/{assetId}/risk"
Write-Host "Connector key : $connectorKey   (header x-functions-key)"
Write-Host "Env var cu_AssetRiskApiHost = https://$hostName"
Write-Host "Smoke test    : curl -H `"x-functions-key: $connectorKey`" https://$hostName/api/assets/MX-100102/risk"
