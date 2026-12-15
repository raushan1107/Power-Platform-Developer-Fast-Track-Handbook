# code/performance — delegation, query and monitoring assets

Supports **Module 06 · Designing for Scale, Performance, and Monitoring** and **Demo D9 · Delegation & limits**.

| File | What it is | How to use |
|---|---|---|
| `delegation-patterns.fx` | Power Fx BAD vs GOOD pairs (D9-1 … D9-9): `Len` on a column, `Search` on SharePoint vs Dataverse, date parts, collection caching, `in` membership, N+1 lookups, views as filters, shaped reference data, aggregates | Copy a formula into the property named in its header (e.g. `galAssets.Items`) in AWOM Field Inspector. Watch for the delegation warning (yellow triangle / blue underline). |
| `query-examples.http` | Dataverse Web API requests: good vs bad `$select`/`$filter`, alternate-key retrieve and upsert, `$count`, FetchXML | VS Code + REST Client extension. Set `@org` and `@token` (`az account get-access-token --resource <org-url>`). |
| `appinsights-queries.kql` | KQL query pack: discovery, canvas `Trace()` timings and errors, 429 throttling, plug-in durations, failed flow runs, alert query, Function failures, end-to-end correlation, slow model-driven forms | Azure portal → Application Insights → Logs. Run the discovery query first; `customDimensions` keys vary by source. |
| `seed-sharepoint-assetslist.ps1` | PnP.PowerShell script that creates the SharePoint comparison list **AssetsList** (indexed `AssetNumber`/`Title`) and seeds 650 items `AST-000001`…`AST-000650` | `./seed-sharepoint-assetslist.ps1 -SiteUrl <site> -ClientId <pnp-app-id>` before Demo D9. |
| `ServiceProtectionRetryHandler.cs` | .NET `DelegatingHandler` that honours `Retry-After` on HTTP 429 from the Dataverse Web API | Register with `AddHttpClient(...).AddHttpMessageHandler<ServiceProtectionRetryHandler>()` in the Azure Function (`func-contoso-awom-dev`). Not needed when using `ServiceClient`, which retries itself. |

## Prerequisites

- `Contoso-AWOM-Dev` environment with the AWOM tables (`cu_asset`, `cu_workorder`, `cu_inspection`, `cu_location`) and seed data from Demo D2.
- For the SharePoint comparison in D9: a SharePoint list **AssetsList** with columns `Title`, `AssetNumber` (text, indexed), `Status` (choice), `HealthScore` (number) and at least 600 items (more than the default data row limit of 500).
- For KQL: an Application Insights resource (for example `appi-contoso-awom-dev`) connected to the canvas app (App → Application Insights connection string) and, optionally, the Dataverse / Power Automate data export (PPAC → Analytics → Data export → App Insights; requires Managed Environment at time of writing).
- For the C# handler: .NET 8, `System.Net.Http` (in-box).

## Limits referenced (at time of writing — verify on Microsoft Learn)

- Canvas data row limit: default 500, maximum 2,000.
- Dataverse service protection (per user, per web server, 5-minute sliding window): 6,000 requests; 20 minutes combined execution time; 52 concurrent requests. Exceeding returns HTTP 429 with `Retry-After`.
- Plug-in / custom API execution timeout: 2 minutes.
- Flow: run duration 30 days; outbound synchronous request timeout 120 seconds; Apply to each concurrency default 1, max 50.
