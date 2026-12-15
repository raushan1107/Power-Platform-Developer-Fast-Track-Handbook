# code/data — AWOM data model and seed data

Used by **Demo D2 · Dataverse model & environments** (and by every later demo that needs rows).

| File | What it is |
|---|---|
| `locations.csv` | 8 sites across the four regions (North, South, East, West). Key used by the import: `cu_name`. |
| `assets.csv` | 25 assets. Natural key `cu_maximoassetid` (`MX-100101` … `MX-100125`), the alternate key on `cu_asset`. `location_name` must match a `cu_name` in `locations.csv`. `cu_assetnumber` is **not** in the file: the autonumber (`AST-{SEQNUM:6}`) assigns it. |
| `inspections.csv` | 30 inspections (Sep–Dec 2026). `asset_maximoassetid` points to the asset. Major Issue / Fail results line up with work orders. |
| `workorders.csv` | 15 work orders in every status. `cu_wonumber` is assigned by autonumber (`WO-{SEQNUM:6}`). `cu_approvalrequired` = true when `cu_estimatedcost` > 5000 (the default of `cu_ApprovalThreshold`). No work order references a Retired asset. |
| `New-AwomSchema.ps1` | Optional. Creates publisher `contosoutilities` (prefix `cu`, choice prefix 41520), solution `ContosoAWOM`, global choice `cu_region`, the five tables, columns, relationships (Restrict / Restrict / Parental) and the alternate key through the Dataverse Web API metadata endpoints. Safe to re-run. |
| `Import-AwomSeedData.ps1` | Loads the CSVs. Upserts assets with `PATCH cu_assets(cu_maximoassetid='…')`; binds inspections and work orders to assets through the same alternate key. Resolves choice labels and navigation-property names from metadata. |

## Prerequisites

* PowerShell 7.2 or later.
* `Install-Module Az.Accounts -Scope CurrentUser` then `Connect-AzAccount` in the tenant that holds the environment.
* System Customizer (schema) or a role with create rights on the `cu_` tables (data). In a developer environment you are System Administrator.

## How to use

```powershell
Connect-AzAccount
$env = 'https://contoso-awom-dev.crm.dynamics.com'   # Environment URL from PPAC > Environments > Contoso-AWOM-Dev
./New-AwomSchema.ps1      -EnvironmentUrl $env     # skip if you built the tables in the maker portal
./Import-AwomSeedData.ps1 -EnvironmentUrl $env
```

Load seed data **before** you turn on the cloud flow `WO | Approval on Submit` (Demo D4), or three
"Submitted" work orders will start approvals. If the plug-in from Demo D5 is registered it simply validates
the rows (they are consistent with its rules).

## Display names the Power Fx in `code/powerfx` relies on

| Table (logical) | Display / plural | Columns (logical → display) |
|---|---|---|
| `cu_location` | Location / Locations | cu_name → Name, cu_region → Region (global choice), cu_latitude → Latitude, cu_longitude → Longitude |
| `cu_asset` | Asset / Assets | cu_assetnumber → Asset Number, cu_name → Name, cu_assettype → Asset Type, cu_status → **Asset Status**, cu_criticality → Criticality, cu_installdate → Install Date, cu_locationid → Location, cu_lastinspectiondate → Last Inspection Date, cu_healthscore → Health Score, cu_maximoassetid → Maximo Asset ID |
| `cu_workorder` | Work Order / Work Orders | cu_wonumber → WO Number (primary name), cu_title → Title, cu_assetid → Asset, cu_priority → Priority, cu_status → **WO Status**, cu_estimatedcost → Estimated Cost, cu_approvalrequired → Approval Required, cu_duedate → Due Date, cu_completedon → Completed On, cu_maximowonum → Maximo WO Number, cu_description → Description |
| `cu_inspection` | Inspection / Inspections | cu_name → Name, cu_assetid → Asset, cu_inspectiondate → Inspection Date, cu_result → Result, cu_reading → Reading, cu_notes → Notes, cu_photo → Photo |
| `cu_integrationlog` | Integration Log / Integration Logs | cu_name, cu_source, cu_correlationid → Correlation ID, cu_severity → Severity, cu_message → Message, cu_payload → Payload |

`cu_status` is shown as **Asset Status** and **WO Status** on purpose: every Dataverse table already has a
system column called *Status* (`statecode`). Two columns with the same display name force Power Fx to use
the disambiguated form `'Status (cu_status)'`, which is easy to get wrong.

## Alternative tools

* Maker portal: Tables → *table* → Import → Import data (Power Query dataflow). Dataflow lookups resolve only through an alternate key on the target table. The asset lookup on inspections and work orders can use the Maximo Asset ID key; the location lookup on assets has no key in this model, which is one reason the demo uses the script.
* Configuration Migration Tool (`pac tool cmt`) for repeatable, schema-driven reference-data moves between environments (covered in Module 07).
