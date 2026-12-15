<#
.SYNOPSIS
  Loads the AWOM seed CSVs (locations, assets, inspections, work orders) into Dataverse.

.DESCRIPTION
  - Choice labels in the CSVs (e.g. "Out of Service") are resolved to their numeric values by reading
    the column metadata, so it works whether the tables were built in the maker portal or with
    New-AwomSchema.ps1.
  - Lookup navigation-property names are read from relationship metadata (they are case-sensitive).
  - Assets are UPSERTED with the alternate key cu_maximoassetid: PATCH cu_assets(cu_maximoassetid='MX-...').
    Re-running the script updates assets instead of duplicating them.
  - Inspections and work orders bind to their asset through the same alternate key:
    "<nav>@odata.bind": "/cu_assets(cu_maximoassetid='MX-100102')".
  - Locations are matched on cu_name (looked up first, created if missing).
  - Inspections and work orders have no natural key in this model; re-running skips rows whose
    cu_name (inspections) or cu_title + asset (work orders) already exist.

.PREREQUISITES
  PowerShell 7.2+, Az.Accounts, Connect-AzAccount, the schema in place and the alternate key Active.
  If plug-in Contoso.AWOM.Plugins.WorkOrderValidation (Demo D5) is registered, it runs on these creates too:
  no seed work order references a Retired asset, and cu_approvalrequired is already consistent with
  cu_estimatedcost > 5000.

.EXAMPLE
  ./Import-AwomSeedData.ps1 -EnvironmentUrl https://contoso-awom-dev.crm.dynamics.com
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^https://')] [string] $EnvironmentUrl,
    [string] $DataFolder = $PSScriptRoot
)

$ErrorActionPreference = 'Stop'
$EnvironmentUrl = $EnvironmentUrl.TrimEnd('/')
$Api = "$EnvironmentUrl/api/data/v9.2"

$t = (Get-AzAccessToken -ResourceUrl $EnvironmentUrl).Token
if ($t -is [System.Security.SecureString]) { $t = [System.Net.NetworkCredential]::new('', $t).Password }
$script:Token = $t

function Invoke-Dv([string]$Method = 'GET', [string]$Path, [object]$Body, [hashtable]$Extra = @{}) {
    $h = @{
        Authorization = "Bearer $script:Token"; 'OData-MaxVersion' = '4.0'; 'OData-Version' = '4.0'
        Accept = 'application/json'; 'Content-Type' = 'application/json; charset=utf-8'
    }
    foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }
    $p = @{ Method = $Method; Uri = "$Api/$Path"; Headers = $h }
    if ($null -ne $Body) { $p.Body = [System.Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 10)) }
    Invoke-RestMethod @p
}
function Get-Q([string]$s) { $s.Replace("'", "''") }   # escape single quotes in OData literals

# ---------------------------------------------------------------- metadata lookups
function Get-ChoiceMap([string]$Table, [string]$Column) {
    $r = Invoke-Dv -Path ("EntityDefinitions(LogicalName='$Table')/Attributes(LogicalName='$Column')/" +
        "Microsoft.Dynamics.CRM.PicklistAttributeMetadata?`$select=LogicalName&`$expand=OptionSet(`$select=Options),GlobalOptionSet(`$select=Options)")
    $opts = if ($r.OptionSet) { $r.OptionSet.Options } else { $r.GlobalOptionSet.Options }
    $map = @{}
    foreach ($o in $opts) { $map[$o.Label.UserLocalizedLabel.Label] = [int]$o.Value }
    $map
}
function Get-NavProp([string]$Child, [string]$Lookup) {
    $rels = (Invoke-Dv -Path "EntityDefinitions(LogicalName='$Child')/ManyToOneRelationships?`$select=ReferencingAttribute,ReferencingEntityNavigationPropertyName").value
    ($rels | Where-Object ReferencingAttribute -eq $Lookup | Select-Object -First 1).ReferencingEntityNavigationPropertyName
}
function Get-Choice($map, $label, $what) {
    if ([string]::IsNullOrWhiteSpace($label)) { return $null }
    if (-not $map.ContainsKey($label)) { throw "Unknown $what label '$label'. Known: $($map.Keys -join ', ')" }
    $map[$label]
}

$regionMap   = Get-ChoiceMap 'cu_location'  'cu_region'
$typeMap     = Get-ChoiceMap 'cu_asset'     'cu_assettype'
$aStatusMap  = Get-ChoiceMap 'cu_asset'     'cu_status'
$critMap     = Get-ChoiceMap 'cu_asset'     'cu_criticality'
$resultMap   = Get-ChoiceMap 'cu_inspection' 'cu_result'
$prioMap     = Get-ChoiceMap 'cu_workorder' 'cu_priority'
$woStatusMap = Get-ChoiceMap 'cu_workorder' 'cu_status'

$navAssetLocation = Get-NavProp 'cu_asset'      'cu_locationid'
$navInspAsset     = Get-NavProp 'cu_inspection' 'cu_assetid'
$navWoAsset       = Get-NavProp 'cu_workorder'  'cu_assetid'
Write-Host "Navigation properties: $navAssetLocation, $navInspAsset, $navWoAsset" -ForegroundColor DarkGray

# ---------------------------------------------------------------- 1. locations
Write-Host 'Locations' -ForegroundColor Cyan
$locIds = @{}
foreach ($r in Import-Csv (Join-Path $DataFolder 'locations.csv')) {
    $existing = (Invoke-Dv -Path "cu_locations?`$select=cu_locationid&`$filter=cu_name eq '$(Get-Q $r.cu_name)'").value
    $body = @{
        cu_name      = $r.cu_name
        cu_region    = Get-Choice $regionMap $r.cu_region 'region'
        cu_latitude  = [double]$r.cu_latitude
        cu_longitude = [double]$r.cu_longitude
    }
    if ($existing) {
        Invoke-Dv -Method PATCH -Path "cu_locations($($existing[0].cu_locationid))" -Body $body | Out-Null
        $locIds[$r.cu_name] = $existing[0].cu_locationid
        Write-Host "  ~ $($r.cu_name)"
    } else {
        $created = Invoke-Dv -Method POST -Path 'cu_locations?$select=cu_locationid' -Body $body -Extra @{ Prefer = 'return=representation' }
        $locIds[$r.cu_name] = $created.cu_locationid
        Write-Host "  + $($r.cu_name)" -ForegroundColor Green
    }
}

# ---------------------------------------------------------------- 2. assets (UPSERT by alternate key)
Write-Host 'Assets (upsert on cu_maximoassetid)' -ForegroundColor Cyan
foreach ($r in Import-Csv (Join-Path $DataFolder 'assets.csv')) {
    if (-not $locIds.ContainsKey($r.location_name)) { throw "Asset $($r.cu_maximoassetid): unknown location '$($r.location_name)'" }
    $body = [ordered]@{
        cu_name        = $r.cu_name
        cu_assettype   = Get-Choice $typeMap $r.cu_assettype 'asset type'
        cu_status      = Get-Choice $aStatusMap $r.cu_status 'asset status'
        cu_criticality = Get-Choice $critMap $r.cu_criticality 'criticality'
        cu_installdate = $r.cu_installdate
        cu_healthscore = [int]$r.cu_healthscore
        "$navAssetLocation@odata.bind" = "/cu_locations($($locIds[$r.location_name]))"
    }
    if ($r.cu_lastinspectiondate) { $body.cu_lastinspectiondate = $r.cu_lastinspectiondate }
    # PATCH with an alternate key = upsert: creates the row if the key is new, updates it otherwise.
    Invoke-Dv -Method PATCH -Path "cu_assets(cu_maximoassetid='$(Get-Q $r.cu_maximoassetid)')" -Body $body | Out-Null
    Write-Host "  ^ $($r.cu_maximoassetid) $($r.cu_name)"
}

# ---------------------------------------------------------------- 3. inspections
Write-Host 'Inspections' -ForegroundColor Cyan
foreach ($r in Import-Csv (Join-Path $DataFolder 'inspections.csv')) {
    $exists = (Invoke-Dv -Path "cu_inspections?`$select=cu_inspectionid&`$filter=cu_name eq '$(Get-Q $r.cu_name)'").value
    if ($exists) { Write-Host "  = $($r.cu_name)" -ForegroundColor DarkGray; continue }
    $body = @{
        cu_name           = $r.cu_name
        cu_inspectiondate = $r.cu_inspectiondate
        cu_result         = Get-Choice $resultMap $r.cu_result 'result'
        cu_reading        = [decimal]$r.cu_reading
        cu_notes          = $r.cu_notes
        "$navInspAsset@odata.bind" = "/cu_assets(cu_maximoassetid='$(Get-Q $r.asset_maximoassetid)')"
    }
    Invoke-Dv -Method POST -Path 'cu_inspections' -Body $body | Out-Null
    Write-Host "  + $($r.cu_name)" -ForegroundColor Green
}

# ---------------------------------------------------------------- 4. work orders
Write-Host 'Work orders' -ForegroundColor Cyan
foreach ($r in Import-Csv (Join-Path $DataFolder 'workorders.csv')) {
    $assetRow = Invoke-Dv -Path "cu_assets(cu_maximoassetid='$(Get-Q $r.asset_maximoassetid)')?`$select=cu_assetid"
    $exists = (Invoke-Dv -Path ("cu_workorders?`$select=cu_workorderid&`$filter=cu_title eq '$(Get-Q $r.cu_title)'" +
        " and _cu_assetid_value eq $($assetRow.cu_assetid)")).value
    if ($exists) { Write-Host "  = $($r.cu_title)" -ForegroundColor DarkGray; continue }
    $body = [ordered]@{
        cu_title            = $r.cu_title
        cu_priority         = Get-Choice $prioMap $r.cu_priority 'priority'
        cu_status           = Get-Choice $woStatusMap $r.cu_status 'WO status'
        cu_estimatedcost    = [decimal]$r.cu_estimatedcost
        cu_approvalrequired = [System.Convert]::ToBoolean($r.cu_approvalrequired)
        cu_duedate          = $r.cu_duedate
        cu_description      = $r.cu_description
        "$navWoAsset@odata.bind" = "/cu_assets(cu_maximoassetid='$(Get-Q $r.asset_maximoassetid)')"
    }
    if ($r.cu_completedon) { $body.cu_completedon = $r.cu_completedon }
    if ($r.cu_maximowonum) { $body.cu_maximowonum = $r.cu_maximowonum }
    Invoke-Dv -Method POST -Path 'cu_workorders' -Body $body | Out-Null
    Write-Host "  + $($r.cu_title)" -ForegroundColor Green
}
Write-Host 'Seed data loaded.' -ForegroundColor Cyan
