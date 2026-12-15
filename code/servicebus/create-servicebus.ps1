<#
.SYNOPSIS
  Creates the Service Bus namespace and queue for the Contoso AWOM Dataverse -> Maximo integration.

.DESCRIPTION
  Idempotent. Creates:
    * resource group rg-contoso-awom-dev (if missing)
    * namespace sb-contoso-awom-dev (Standard tier: needed for topics, duplicate detection, and sensible quotas)
    * queue workorder-events with demo-friendly settings (MaxDeliveryCount 3, lock 30s, TTL 7 days,
      dead-letter on expiry)
    * queue-level SAS rule "dataverse-send" (Send only) -> its connection string goes into the
      Plug-in Registration Tool when you register the Dataverse service endpoint
    * RBAC: you get "Azure Service Bus Data Owner" (for Service Bus Explorer in the portal);
      the Function App identity (if it exists) gets "Azure Service Bus Data Receiver" on the queue

  Prerequisites: Azure CLI 2.60+, az login, permission to create role assignments (Owner or
  User Access Administrator on the resource group).

.EXAMPLE
  ./create-servicebus.ps1 -Location westeurope
  ./create-servicebus.ps1 -MaxDeliveryCount 10      # production-like retry budget
#>
[CmdletBinding()]
param(
    [string] $Location         = "westeurope",
    [string] $ResourceGroup    = "rg-contoso-awom-dev",
    [string] $Namespace        = "sb-contoso-awom-dev",
    [string] $QueueName        = "workorder-events",
    [int]    $MaxDeliveryCount = 3,               # low for the demo so dead-lettering is quick to show
    [string] $LockDuration     = "PT30S",
    [string] $FunctionApp      = "func-contoso-awom-dev"
)

$ErrorActionPreference = "Stop"
function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }

Step "Resource group $ResourceGroup"
az group create --name $ResourceGroup --location $Location --tags app=AWOM env=dev | Out-Null

Step "Namespace $Namespace (Standard)"
$ns = az servicebus namespace show --resource-group $ResourceGroup --name $Namespace --query name -o tsv 2>$null
if (-not $ns) {
    az servicebus namespace create --resource-group $ResourceGroup --name $Namespace `
        --location $Location --sku Standard --min-tls-version 1.2 | Out-Null
}

Step "Queue $QueueName"
$q = az servicebus queue show --resource-group $ResourceGroup --namespace-name $Namespace --name $QueueName --query name -o tsv 2>$null
if (-not $q) {
    az servicebus queue create --resource-group $ResourceGroup --namespace-name $Namespace --name $QueueName `
        --max-delivery-count $MaxDeliveryCount `
        --lock-duration $LockDuration `
        --default-message-time-to-live P7D `
        --enable-dead-lettering-on-message-expiration true `
        --max-size 1024 | Out-Null
} else {
    az servicebus queue update --resource-group $ResourceGroup --namespace-name $Namespace --name $QueueName `
        --max-delivery-count $MaxDeliveryCount --lock-duration $LockDuration | Out-Null
}

Step "SAS rule 'dataverse-send' (Send only, scoped to the queue)"
$rule = az servicebus queue authorization-rule show --resource-group $ResourceGroup --namespace-name $Namespace `
    --queue-name $QueueName --name "dataverse-send" --query name -o tsv 2>$null
if (-not $rule) {
    az servicebus queue authorization-rule create --resource-group $ResourceGroup --namespace-name $Namespace `
        --queue-name $QueueName --name "dataverse-send" --rights Send | Out-Null
}
$sendConn = az servicebus queue authorization-rule keys list --resource-group $ResourceGroup `
    --namespace-name $Namespace --queue-name $QueueName --name "dataverse-send" --query primaryConnectionString -o tsv

Step "RBAC"
$nsId    = az servicebus namespace show --resource-group $ResourceGroup --name $Namespace --query id -o tsv
$queueId = az servicebus queue show --resource-group $ResourceGroup --namespace-name $Namespace --name $QueueName --query id -o tsv
$me      = az ad signed-in-user show --query id -o tsv
az role assignment create --assignee $me --role "Azure Service Bus Data Owner" --scope $nsId | Out-Null
Write-Host "You: Azure Service Bus Data Owner on $Namespace (needed for Service Bus Explorer with Entra auth)."

$fnPrincipal = az functionapp identity show --name $FunctionApp --resource-group $ResourceGroup --query principalId -o tsv 2>$null
if ($fnPrincipal) {
    az role assignment create --assignee-object-id $fnPrincipal --assignee-principal-type ServicePrincipal `
        --role "Azure Service Bus Data Receiver" --scope $queueId | Out-Null
    Write-Host "$FunctionApp identity: Azure Service Bus Data Receiver on $QueueName."
} else {
    Write-Host "Function App $FunctionApp not found yet. deploy.ps1 will grant its role later."
}

Step "Done"
Write-Host "Queue                    : $Namespace/$QueueName (MaxDeliveryCount $MaxDeliveryCount, lock $LockDuration)"
Write-Host "Dead-letter sub-queue    : $QueueName/`$deadletterqueue"
Write-Host "Paste into Plug-in Registration Tool -> Register New Service Endpoint:"
Write-Host "  $sendConn"
Write-Host "Treat this connection string as a secret. Rotate with:"
Write-Host "  az servicebus queue authorization-rule keys renew -g $ResourceGroup --namespace-name $Namespace --queue-name $QueueName -n dataverse-send --key PrimaryKey"
