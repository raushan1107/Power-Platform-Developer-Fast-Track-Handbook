<#
.SYNOPSIS
  Creates the Contoso AWOM publisher, solution, global choice, tables, columns, relationships and
  alternate key in a Dataverse environment through the Dataverse Web API (metadata endpoints).

.DESCRIPTION
  Script alternative to the maker-portal steps in Demo D2. It is idempotent at the "skip if exists"
  level: every object is checked before it is created, so you can re-run it after a partial failure.

  Objects created (all inside solution ContosoAWOM, publisher prefix cu, choice value prefix 41520):
    Global choice  cu_region (North, South, East, West)
    cu_location        User/Team owned   cu_name, cu_region, cu_latitude, cu_longitude
    cu_asset           User/Team owned   cu_name, cu_assetnumber (AST-{SEQNUM:6}), cu_assettype, cu_status,
                                          cu_criticality, cu_installdate, cu_lastinspectiondate,
                                          cu_healthscore, cu_maximoassetid (+ alternate key)
    cu_workorder       User/Team owned   cu_wonumber (primary, WO-{SEQNUM:6}), cu_title, cu_priority, cu_status,
                                          cu_estimatedcost, cu_approvalrequired, cu_duedate, cu_completedon,
                                          cu_maximowonum, cu_description
    cu_inspection      User/Team owned   cu_name, cu_inspectiondate, cu_result, cu_reading, cu_notes, cu_photo
    cu_integrationlog  Organization      cu_name, cu_source, cu_correlationid, cu_severity, cu_message, cu_payload
    Relationships      cu_location 1:N cu_asset (Restrict delete)      lookup cu_asset.cu_locationid
                       cu_asset 1:N cu_workorder (Restrict delete)     lookup cu_workorder.cu_assetid
                       cu_asset 1:N cu_inspection (Parental)           lookup cu_inspection.cu_assetid

.PREREQUISITES
  PowerShell 7.2+, Az.Accounts module (Install-Module Az.Accounts -Scope CurrentUser),
  and an account with System Customizer or System Administrator in the target environment.
  Run Connect-AzAccount (same tenant) before running this script.

.EXAMPLE
  Connect-AzAccount -Tenant contoso.onmicrosoft.com
  ./New-AwomSchema.ps1 -EnvironmentUrl https://contoso-awom-dev.crm.dynamics.com
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^https://')] [string] $EnvironmentUrl,
    [string] $SolutionUniqueName = 'ContosoAWOM',
    [string] $PublisherUniqueName = 'contosoutilities',
    [int]    $LanguageCode = 1033
)

$ErrorActionPreference = 'Stop'
$EnvironmentUrl = $EnvironmentUrl.TrimEnd('/')
$Api = "$EnvironmentUrl/api/data/v9.2"
$Prefix = 41520 * 10000   # choice values start at 415,200,000

# ---------------------------------------------------------------- auth + HTTP helpers
function Get-DataverseToken {
    $t = (Get-AzAccessToken -ResourceUrl $EnvironmentUrl).Token
    if ($t -is [System.Security.SecureString]) {
        $t = [System.Net.NetworkCredential]::new('', $t).Password
    }
    return $t
}
$script:Token = Get-DataverseToken

function Invoke-Dv {
    param(
        [ValidateSet('GET', 'POST', 'PATCH', 'PUT', 'DELETE')] [string] $Method = 'GET',
        [Parameter(Mandatory)] [string] $Path,
        [object] $Body,
        [switch] $InSolution
    )
    $headers = @{
        Authorization      = "Bearer $script:Token"
        'OData-MaxVersion' = '4.0'
        'OData-Version'    = '4.0'
        Accept             = 'application/json'
        'Content-Type'     = 'application/json; charset=utf-8'
    }
    if ($InSolution) { $headers['MSCRM.SolutionUniqueName'] = $SolutionUniqueName }
    $params = @{ Method = $Method; Uri = "$Api/$Path"; Headers = $headers }
    if ($null -ne $Body) { $params.Body = [System.Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 30)) }
    Invoke-RestMethod @params
}

function Test-Dv([string] $Path) {
    try { Invoke-Dv -Path $Path | Out-Null; return $true }
    catch {
        if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) { return $false }
        throw
    }
}

# ---------------------------------------------------------------- metadata builders
function New-Label([string] $Text) {
    @{
        '@odata.type'   = 'Microsoft.Dynamics.CRM.Label'
        LocalizedLabels = @(@{ '@odata.type' = 'Microsoft.Dynamics.CRM.LocalizedLabel'; Label = $Text; LanguageCode = $LanguageCode })
    }
}
function New-Required([string] $Level = 'None') {
    @{ Value = $Level; CanBeChanged = $true; ManagedPropertyLogicalName = 'canmodifyrequirementlevelsettings' }
}
function New-Options([string[]] $Labels) {
    $i = 0
    foreach ($l in $Labels) { @{ Value = $Prefix + $i; Label = (New-Label $l) }; $i++ }
}
function New-StringAttr($Schema, $Display, [int]$Max = 100, $Required = 'None', $AutoNumber = $null, [switch]$Primary) {
    $a = @{
        '@odata.type'     = 'Microsoft.Dynamics.CRM.StringAttributeMetadata'
        AttributeType     = 'String'
        AttributeTypeName = @{ Value = 'StringType' }
        SchemaName        = $Schema
        DisplayName       = New-Label $Display
        RequiredLevel     = New-Required $Required
        MaxLength         = $Max
        FormatName        = @{ Value = 'Text' }
    }
    if ($Primary)    { $a.IsPrimaryName = $true }
    if ($AutoNumber) { $a.AutoNumberFormat = $AutoNumber }
    $a
}
function New-MemoAttr($Schema, $Display, [int]$Max = 4000) {
    @{
        '@odata.type'     = 'Microsoft.Dynamics.CRM.MemoAttributeMetadata'
        AttributeType     = 'Memo'
        AttributeTypeName = @{ Value = 'MemoType' }
        SchemaName        = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        Format            = 'TextArea'; MaxLength = $Max
    }
}
function New-IntAttr($Schema, $Display, [int]$Min, [int]$Max) {
    @{
        '@odata.type' = 'Microsoft.Dynamics.CRM.IntegerAttributeMetadata'
        AttributeType = 'Integer'; AttributeTypeName = @{ Value = 'IntegerType' }
        SchemaName    = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        Format        = 'None'; MinValue = $Min; MaxValue = $Max
    }
}
function New-DecimalAttr($Schema, $Display, [int]$Precision = 2, [double]$Min = 0, [double]$Max = 1000000) {
    @{
        '@odata.type' = 'Microsoft.Dynamics.CRM.DecimalAttributeMetadata'
        AttributeType = 'Decimal'; AttributeTypeName = @{ Value = 'DecimalType' }
        SchemaName    = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        Precision     = $Precision; MinValue = $Min; MaxValue = $Max
    }
}
function New-FloatAttr($Schema, $Display, [double]$Min, [double]$Max) {
    @{
        '@odata.type' = 'Microsoft.Dynamics.CRM.DoubleAttributeMetadata'
        AttributeType = 'Double'; AttributeTypeName = @{ Value = 'DoubleType' }
        SchemaName    = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        Precision     = 5; MinValue = $Min; MaxValue = $Max
    }
}
function New-MoneyAttr($Schema, $Display) {
    @{
        '@odata.type'   = 'Microsoft.Dynamics.CRM.MoneyAttributeMetadata'
        AttributeType   = 'Money'; AttributeTypeName = @{ Value = 'MoneyType' }
        SchemaName      = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        PrecisionSource = 2; MinValue = 0; MaxValue = 1000000000
    }
}
function New-DateAttr($Schema, $Display) {
    @{
        '@odata.type'    = 'Microsoft.Dynamics.CRM.DateTimeAttributeMetadata'
        AttributeType    = 'DateTime'; AttributeTypeName = @{ Value = 'DateTimeType' }
        SchemaName       = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        Format           = 'DateOnly'; DateTimeBehavior = @{ Value = 'DateOnly' }
    }
}
function New-BoolAttr($Schema, $Display) {
    @{
        '@odata.type' = 'Microsoft.Dynamics.CRM.BooleanAttributeMetadata'
        AttributeType = 'Boolean'; AttributeTypeName = @{ Value = 'BooleanType' }
        SchemaName    = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        DefaultValue  = $false
        OptionSet     = @{
            '@odata.type' = 'Microsoft.Dynamics.CRM.BooleanOptionSetMetadata'
            OptionSetType = 'Boolean'
            TrueOption    = @{ Value = 1; Label = (New-Label 'Yes') }
            FalseOption   = @{ Value = 0; Label = (New-Label 'No') }
        }
    }
}
function New-LocalChoiceAttr($Schema, $Display, [string[]]$Labels, $Required = 'None') {
    @{
        '@odata.type' = 'Microsoft.Dynamics.CRM.PicklistAttributeMetadata'
        AttributeType = 'Picklist'; AttributeTypeName = @{ Value = 'PicklistType' }
        SchemaName    = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required $Required
        OptionSet     = @{
            '@odata.type' = 'Microsoft.Dynamics.CRM.OptionSetMetadata'
            IsGlobal      = $false
            OptionSetType = 'Picklist'
            Options       = @(New-Options $Labels)
        }
    }
}
function New-GlobalChoiceAttr($Schema, $Display, $GlobalName) {
    @{
        '@odata.type'            = 'Microsoft.Dynamics.CRM.PicklistAttributeMetadata'
        AttributeType            = 'Picklist'; AttributeTypeName = @{ Value = 'PicklistType' }
        SchemaName               = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        'GlobalOptionSet@odata.bind' = "/GlobalOptionSetDefinitions(Name='$GlobalName')"
    }
}
function New-ImageAttr($Schema, $Display) {
    @{
        '@odata.type'     = 'Microsoft.Dynamics.CRM.ImageAttributeMetadata'
        AttributeType     = 'Virtual'; AttributeTypeName = @{ Value = 'ImageType' }
        SchemaName        = $Schema; DisplayName = New-Label $Display; RequiredLevel = New-Required
        CanStoreFullImage = $true; IsPrimaryImage = $false; MaxSizeInKB = 10240
    }
}

# ---------------------------------------------------------------- create helpers
function Add-Table($Schema, $Display, $Plural, $Ownership, $PrimaryAttr, $Description) {
    $logical = $Schema.ToLower()
    if (Test-Dv "EntityDefinitions(LogicalName='$logical')?`$select=LogicalName") {
        Write-Host "  = table $logical exists" -ForegroundColor DarkGray; return
    }
    Write-Host "  + table $logical" -ForegroundColor Green
    Invoke-Dv -Method POST -Path 'EntityDefinitions' -InSolution -Body @{
        '@odata.type'          = 'Microsoft.Dynamics.CRM.EntityMetadata'
        SchemaName             = $Schema
        DisplayName            = New-Label $Display
        DisplayCollectionName  = New-Label $Plural
        Description            = New-Label $Description
        OwnershipType          = $Ownership          # UserOwned (= User or Team) | OrganizationOwned
        IsActivity             = $false
        HasActivities          = $false
        HasNotes               = $true
        PrimaryNameAttribute   = $PrimaryAttr.SchemaName.ToLower()
        Attributes             = @($PrimaryAttr)
    } | Out-Null
}
function Add-Column($Table, $Attr) {
    $logical = $Attr.SchemaName.ToLower()
    if (Test-Dv "EntityDefinitions(LogicalName='$Table')/Attributes(LogicalName='$logical')?`$select=LogicalName") {
        Write-Host "    = $Table.$logical exists" -ForegroundColor DarkGray; return
    }
    Write-Host "    + $Table.$logical" -ForegroundColor Green
    Invoke-Dv -Method POST -Path "EntityDefinitions(LogicalName='$Table')/Attributes" -InSolution -Body $Attr | Out-Null
}
function Add-OneToMany($SchemaName, $Parent, $Child, $LookupSchema, $LookupDisplay, [ValidateSet('Parental', 'Restrict', 'RemoveLink')] $Behaviour) {
    $lookupLogical = $LookupSchema.ToLower()
    if (Test-Dv "EntityDefinitions(LogicalName='$Child')/Attributes(LogicalName='$lookupLogical')?`$select=LogicalName") {
        Write-Host "    = relationship $SchemaName exists" -ForegroundColor DarkGray; return
    }
    $cascade = switch ($Behaviour) {
        'Parental'   { @{ Assign = 'Cascade';   Delete = 'Cascade';    Merge = 'Cascade';   Reparent = 'Cascade';   Share = 'Cascade';   Unshare = 'Cascade' } }
        'Restrict'   { @{ Assign = 'NoCascade'; Delete = 'Restrict';   Merge = 'NoCascade'; Reparent = 'NoCascade'; Share = 'NoCascade'; Unshare = 'NoCascade' } }
        'RemoveLink' { @{ Assign = 'NoCascade'; Delete = 'RemoveLink'; Merge = 'NoCascade'; Reparent = 'NoCascade'; Share = 'NoCascade'; Unshare = 'NoCascade' } }
    }
    Write-Host "    + relationship $SchemaName ($Behaviour)" -ForegroundColor Green
    Invoke-Dv -Method POST -Path 'RelationshipDefinitions' -InSolution -Body @{
        '@odata.type'        = 'Microsoft.Dynamics.CRM.OneToManyRelationshipMetadata'
        SchemaName           = $SchemaName
        ReferencedEntity     = $Parent
        ReferencedAttribute  = "${Parent}id"
        ReferencingEntity    = $Child
        CascadeConfiguration = $cascade
        Lookup               = @{
            '@odata.type'     = 'Microsoft.Dynamics.CRM.LookupAttributeMetadata'
            AttributeType     = 'Lookup'
            AttributeTypeName = @{ Value = 'LookupType' }
            SchemaName        = $LookupSchema
            DisplayName       = New-Label $LookupDisplay
            RequiredLevel     = New-Required 'ApplicationRequired'
        }
    } | Out-Null
}

# ================================================================ 1. publisher + solution
Write-Host "Publisher and solution" -ForegroundColor Cyan
$pub = (Invoke-Dv -Path "publishers?`$select=publisherid&`$filter=uniquename eq '$PublisherUniqueName'").value
if (-not $pub) {
    Invoke-Dv -Method POST -Path 'publishers' -Body @{
        uniquename                      = $PublisherUniqueName
        friendlyname                    = 'Contoso Utilities'
        customizationprefix             = 'cu'
        customizationoptionvalueprefix  = 41520
        description                     = 'Publisher for Contoso Utilities solutions'
    } | Out-Null
    $pub = (Invoke-Dv -Path "publishers?`$select=publisherid&`$filter=uniquename eq '$PublisherUniqueName'").value
    Write-Host "  + publisher $PublisherUniqueName" -ForegroundColor Green
}
$sol = (Invoke-Dv -Path "solutions?`$select=solutionid&`$filter=uniquename eq '$SolutionUniqueName'").value
if (-not $sol) {
    Invoke-Dv -Method POST -Path 'solutions' -Body @{
        uniquename               = $SolutionUniqueName
        friendlyname             = 'Contoso AWOM'
        version                  = '1.0.0.0'
        description              = 'Asset & Work Order Management (demo: single solution)'
        'publisherid@odata.bind' = "/publishers($($pub[0].publisherid))"
    } | Out-Null
    Write-Host "  + solution $SolutionUniqueName" -ForegroundColor Green
}

# ================================================================ 2. global choice
Write-Host "Global choice cu_region" -ForegroundColor Cyan
if (-not (Test-Dv "GlobalOptionSetDefinitions(Name='cu_region')")) {
    Invoke-Dv -Method POST -Path 'GlobalOptionSetDefinitions' -InSolution -Body @{
        '@odata.type' = 'Microsoft.Dynamics.CRM.OptionSetMetadata'
        Name          = 'cu_region'
        DisplayName   = New-Label 'Region'
        IsGlobal      = $true
        OptionSetType = 'Picklist'
        Options       = @(New-Options @('North', 'South', 'East', 'West'))
    } | Out-Null
    Write-Host "  + cu_region" -ForegroundColor Green
}

# ================================================================ 3. tables
Write-Host "Tables" -ForegroundColor Cyan
Add-Table 'cu_Location' 'Location' 'Locations' 'UserOwned' (New-StringAttr 'cu_Name' 'Name' 100 'ApplicationRequired' -Primary) 'Site or facility where assets are installed.'
Add-Table 'cu_Asset' 'Asset' 'Assets' 'UserOwned' (New-StringAttr 'cu_Name' 'Name' 200 'ApplicationRequired' -Primary) 'Physical asset mastered in IBM Maximo.'
Add-Table 'cu_WorkOrder' 'Work Order' 'Work Orders' 'UserOwned' (New-StringAttr 'cu_WONumber' 'WO Number' 20 'None' 'WO-{SEQNUM:6}' -Primary) 'Work order request raised in AWOM and pushed to Maximo when approved.'
Add-Table 'cu_Inspection' 'Inspection' 'Inspections' 'UserOwned' (New-StringAttr 'cu_Name' 'Name' 100 'ApplicationRequired' -Primary) 'Field inspection result for an asset.'
Add-Table 'cu_IntegrationLog' 'Integration Log' 'Integration Logs' 'OrganizationOwned' (New-StringAttr 'cu_Name' 'Name' 200 'ApplicationRequired' -Primary) 'Technical log written by flows, plug-ins and functions.'

# ================================================================ 4. columns
Write-Host "Columns" -ForegroundColor Cyan
Add-Column 'cu_location' (New-GlobalChoiceAttr 'cu_Region' 'Region' 'cu_region')
Add-Column 'cu_location' (New-FloatAttr 'cu_Latitude' 'Latitude' -90 90)
Add-Column 'cu_location' (New-FloatAttr 'cu_Longitude' 'Longitude' -180 180)

Add-Column 'cu_asset' (New-StringAttr 'cu_AssetNumber' 'Asset Number' 20 'None' 'AST-{SEQNUM:6}')
Add-Column 'cu_asset' (New-LocalChoiceAttr 'cu_AssetType' 'Asset Type' @('Pump', 'Transformer', 'Valve', 'Meter', 'Pipeline Segment') 'ApplicationRequired')
Add-Column 'cu_asset' (New-LocalChoiceAttr 'cu_Status' 'Asset Status' @('Operational', 'Degraded', 'Out of Service', 'Retired'))
Add-Column 'cu_asset' (New-LocalChoiceAttr 'cu_Criticality' 'Criticality' @('1 - Low', '2 - Minor', '3 - Moderate', '4 - High', '5 - Critical'))
Add-Column 'cu_asset' (New-DateAttr 'cu_InstallDate' 'Install Date')
Add-Column 'cu_asset' (New-DateAttr 'cu_LastInspectionDate' 'Last Inspection Date')
Add-Column 'cu_asset' (New-IntAttr 'cu_HealthScore' 'Health Score' 0 100)
Add-Column 'cu_asset' (New-StringAttr 'cu_MaximoAssetId' 'Maximo Asset ID' 30 'ApplicationRequired')

Add-Column 'cu_workorder' (New-StringAttr 'cu_Title' 'Title' 200 'ApplicationRequired')
Add-Column 'cu_workorder' (New-LocalChoiceAttr 'cu_Priority' 'Priority' @('Emergency', 'High', 'Medium', 'Low') 'ApplicationRequired')
Add-Column 'cu_workorder' (New-LocalChoiceAttr 'cu_Status' 'WO Status' @('Draft', 'Submitted', 'Approved', 'Rejected', 'Scheduled', 'In Progress', 'Completed', 'Cancelled'))
Add-Column 'cu_workorder' (New-MoneyAttr 'cu_EstimatedCost' 'Estimated Cost')
Add-Column 'cu_workorder' (New-BoolAttr 'cu_ApprovalRequired' 'Approval Required')
Add-Column 'cu_workorder' (New-DateAttr 'cu_DueDate' 'Due Date')
Add-Column 'cu_workorder' (New-DateAttr 'cu_CompletedOn' 'Completed On')
Add-Column 'cu_workorder' (New-StringAttr 'cu_MaximoWONum' 'Maximo WO Number' 30)
Add-Column 'cu_workorder' (New-MemoAttr 'cu_Description' 'Description' 4000)

Add-Column 'cu_inspection' (New-DateAttr 'cu_InspectionDate' 'Inspection Date')
Add-Column 'cu_inspection' (New-LocalChoiceAttr 'cu_Result' 'Result' @('Pass', 'Minor Issue', 'Major Issue', 'Fail') 'ApplicationRequired')
Add-Column 'cu_inspection' (New-DecimalAttr 'cu_Reading' 'Reading' 2 -100000 100000)
Add-Column 'cu_inspection' (New-MemoAttr 'cu_Notes' 'Notes' 2000)
Add-Column 'cu_inspection' (New-ImageAttr 'cu_Photo' 'Photo')

Add-Column 'cu_integrationlog' (New-StringAttr 'cu_Source' 'Source' 200)
Add-Column 'cu_integrationlog' (New-StringAttr 'cu_CorrelationId' 'Correlation ID' 100)
Add-Column 'cu_integrationlog' (New-LocalChoiceAttr 'cu_Severity' 'Severity' @('Info', 'Warning', 'Error'))
Add-Column 'cu_integrationlog' (New-MemoAttr 'cu_Message' 'Message' 4000)
Add-Column 'cu_integrationlog' (New-MemoAttr 'cu_Payload' 'Payload' 100000)

# ================================================================ 5. relationships
Write-Host "Relationships" -ForegroundColor Cyan
Add-OneToMany 'cu_location_cu_asset_LocationId'  'cu_location' 'cu_asset'      'cu_LocationId' 'Location' 'Restrict'
Add-OneToMany 'cu_asset_cu_workorder_AssetId'    'cu_asset'    'cu_workorder'  'cu_AssetId'    'Asset'    'Restrict'
Add-OneToMany 'cu_asset_cu_inspection_AssetId'   'cu_asset'    'cu_inspection' 'cu_AssetId'    'Asset'    'Parental'

# ================================================================ 6. alternate key
Write-Host "Alternate key on cu_asset.cu_maximoassetid" -ForegroundColor Cyan
$keys = (Invoke-Dv -Path "EntityDefinitions(LogicalName='cu_asset')/Keys?`$select=LogicalName,EntityKeyIndexStatus").value
if (-not ($keys | Where-Object LogicalName -eq 'cu_maximoassetidkey')) {
    Invoke-Dv -Method POST -Path "EntityDefinitions(LogicalName='cu_asset')/Keys" -InSolution -Body @{
        SchemaName    = 'cu_MaximoAssetIdKey'
        DisplayName   = New-Label 'Maximo Asset ID Key'
        KeyAttributes = @('cu_maximoassetid')
    } | Out-Null
    Write-Host "  + key cu_maximoassetidkey (index builds asynchronously)" -ForegroundColor Green
}

# ================================================================ 7. publish
Write-Host "Publishing customisations" -ForegroundColor Cyan
$xml = '<importexportxml><entities><entity>cu_location</entity><entity>cu_asset</entity><entity>cu_workorder</entity>' +
       '<entity>cu_inspection</entity><entity>cu_integrationlog</entity></entities><optionsets><optionset>cu_region</optionset></optionsets></importexportxml>'
Invoke-Dv -Method POST -Path 'PublishXml' -Body @{ ParameterXml = $xml } | Out-Null

# Wait for the alternate key index (needed before upserts in Import-AwomSeedData.ps1)
for ($i = 0; $i -lt 30; $i++) {
    $k = (Invoke-Dv -Path "EntityDefinitions(LogicalName='cu_asset')/Keys?`$select=LogicalName,EntityKeyIndexStatus").value |
         Where-Object LogicalName -eq 'cu_maximoassetidkey'
    Write-Host "  key status: $($k.EntityKeyIndexStatus)"
    if ($k.EntityKeyIndexStatus -eq 'Active') { break }
    if ($k.EntityKeyIndexStatus -eq 'Failed') { throw 'Alternate key index failed. Check for duplicate cu_maximoassetid values, then reactivate the key.' }
    Start-Sleep -Seconds 10
}
Write-Host "Done. Open make.powerapps.com > Solutions > $SolutionUniqueName to review." -ForegroundColor Cyan
