# Service Bus · Dataverse → `workorder-events` → Function → Maximo

Assets for demo **D8**.

| File | Purpose |
|---|---|
| `create-servicebus.ps1` | az CLI: namespace `sb-contoso-awom-dev` (Standard), queue `workorder-events`, Send-only SAS rule `dataverse-send`, RBAC. Prints the connection string for the Plug-in Registration Tool. |
| `sample-message.json` | A realistic `RemoteExecutionContext` body (JSON format) for an Update of `cu_workorder` where `cu_status` goes Submitted → Approved, with Pre/Post images. Paste it into Service Bus Explorer **Send messages** to test the Function without Dataverse. |

## Order of work

1. `./create-servicebus.ps1 -Location westeurope` (copy the printed connection string).
2. Deploy the Function App: `../azure-function/deploy.ps1` (grants its identity *Azure Service Bus Data Receiver*).
3. Plug-in Registration Tool (`pac tool prt`) → connect to *Contoso-AWOM-Dev* → **Register** → **Register New Service Endpoint** → paste the connection string →
   Designation Type **Queue**, Message Format **JSON**, User Information Sent **UserId** → Save.
4. Right-click the endpoint → **Register New Step**: Message **Update**, Primary Entity **cu_workorder**,
   Filtering Attributes **cu_status**, Stage **PostOperation**, Execution Mode **Asynchronous**,
   Delete AsyncOperation if StatusCode = Successful **ticked**.
5. Right-click the step → **Register New Image**: Post Image, name `PostImage`, columns
   `cu_wonumber, cu_title, cu_description, cu_status, cu_priority, cu_estimatedcost, cu_assetid, cu_maximowonum`.
   Optionally a Pre Image `PreImage` with `cu_status`.

## Settings explained

| Setting | Demo value | Why |
|---|---|---|
| Tier | Standard | Topics, duplicate detection, auto-forwarding. Premium for VNet/private endpoints and predictable throughput. |
| MaxDeliveryCount | 3 | Low so the dead-letter path appears in minutes. Production: 5–10 plus exponential back-off in code. |
| Lock duration | 30 s | Longer than one Maximo call; the Functions host also renews the lock while processing. |
| Default TTL | 7 days | Covers a long Maximo outage. Expired messages are dead-lettered, not lost. |
| SAS rule | Send only, queue scope | Least privilege: Dataverse can only *send* to this one queue. |

## Messages to know

- **Dead-letter queue path:** `workorder-events/$deadletterqueue`.
- **Reasons you will see:** `MaxDeliveryCountExceeded` (set by Service Bus after retries), `TTLExpiredException` (expired),
  `InvalidMessage` / `MaximoRejected` (set by `ProcessWorkOrderEvent`).
- **Resubmit:** in Service Bus Explorer select the dead-lettered message → **Re-send selected messages** (fix the cause first).
