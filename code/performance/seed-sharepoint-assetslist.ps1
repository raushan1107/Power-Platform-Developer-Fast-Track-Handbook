<#
.SYNOPSIS
    Contoso Utilities · Demo D9 · create and seed the SharePoint comparison list 'AssetsList'.

.DESCRIPTION
    Creates a SharePoint list with more items than the canvas data row limit (default 650 > 500),
    so that non-delegable formulas visibly miss rows. Columns:
      Title (text), AssetNumber (text, INDEXED), Status (choice), HealthScore (number)
    Asset numbers follow the AWOM pattern AST-000001 ... AST-000650.

    Prerequisites
      - PowerShell 7+, module PnP.PowerShell 2.x:  Install-Module PnP.PowerShell -Scope CurrentUser
      - An Entra app registration for PnP interactive login (PnP requires your own client ID):
        Register-PnPEntraIDAppForInteractiveLogin -ApplicationName "PnP Contoso Demo" -Tenant contoso.onmicrosoft.com
      - Site owner rights on the target site.

.EXAMPLE
    ./seed-sharepoint-assetslist.ps1 -SiteUrl https://contoso.sharepoint.com/sites/AWOM-Demo -ClientId <pnp-app-id>
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $SiteUrl,
    [Parameter(Mandatory = $true)] [string] $ClientId,
    [string] $ListTitle = 'AssetsList',
    [int] $ItemCount = 650
)

$ErrorActionPreference = 'Stop'
Import-Module PnP.PowerShell

Connect-PnPOnline -Url $SiteUrl -Interactive -ClientId $ClientId

if (-not (Get-PnPList -Identity $ListTitle -ErrorAction SilentlyContinue)) {
    New-PnPList -Title $ListTitle -Template GenericList -OnQuickLaunch | Out-Null
    Add-PnPField -List $ListTitle -DisplayName 'AssetNumber' -InternalName 'AssetNumber' -Type Text -AddToDefaultView | Out-Null
    Add-PnPField -List $ListTitle -DisplayName 'Status' -InternalName 'Status' -Type Choice `
        -Choices 'Operational', 'Degraded', 'Out of Service', 'Retired' -AddToDefaultView | Out-Null
    Add-PnPField -List $ListTitle -DisplayName 'HealthScore' -InternalName 'HealthScore' -Type Number -AddToDefaultView | Out-Null

    # Index the columns we filter on (needed for lists above the 5,000-item view threshold, good practice anyway)
    foreach ($name in 'AssetNumber', 'Title') {
        $field = Get-PnPField -List $ListTitle -Identity $name
        $field.Indexed = $true
        $field.Update()
    }
    Invoke-PnPQuery
    Write-Host "List '$ListTitle' created with indexed AssetNumber and Title." -ForegroundColor Green
}

$types    = 'Pump', 'Transformer', 'Valve', 'Meter', 'Pipeline Segment'
$statuses = 'Operational', 'Operational', 'Operational', 'Degraded', 'Out of Service', 'Retired'
$rand     = [System.Random]::new(41520)

$batch = New-PnPBatch
for ($i = 1; $i -le $ItemCount; $i++) {
    $type = $types[($i - 1) % $types.Count]
    Add-PnPListItem -List $ListTitle -Batch $batch -Values @{
        Title       = '{0} {1:D4}' -f $type, $i
        AssetNumber = 'AST-{0:D6}' -f $i
        Status      = $statuses[$rand.Next(0, $statuses.Count)]
        HealthScore = $rand.Next(15, 100)
    }
    if ($i % 100 -eq 0) {
        Invoke-PnPBatch -Batch $batch
        $batch = New-PnPBatch
        Write-Host "  $i items..."
    }
}
Invoke-PnPBatch -Batch $batch
Write-Host "Seeded $ItemCount items. Demo tip: search for 'Valve 0598' or 'AST-000600' - both are beyond row 500." -ForegroundColor Green
