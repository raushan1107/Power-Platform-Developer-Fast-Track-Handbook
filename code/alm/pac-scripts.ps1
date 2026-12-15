<#
.SYNOPSIS
    Contoso Utilities · AWOM · PAC CLI ALM helper.
    Auth, set version, export, unpack, pack, check, create deployment settings, import.

.DESCRIPTION
    Thin, readable wrapper around Power Platform CLI (pac) commands used in Module 07 and Demos D10/D11.
    Every function prints the exact pac command it runs, so the script doubles as documentation.

    Prerequisites
      - Power Platform CLI: `dotnet tool install --global Microsoft.PowerApps.CLI.Tool`
        (or the Power Platform Tools VS Code extension, or the MSI installer)
      - For SPN auth: environment variables PP_CLIENT_ID, PP_CLIENT_SECRET, PP_TENANT_ID
        (see setup-spn.ps1). For interactive auth, omit -UseSpn.

.EXAMPLE
    # Full inner loop from Dev to source control (interactive sign-in)
    ./pac-scripts.ps1 -Action ExportUnpack -Version 1.4.27.0

.EXAMPLE
    # Build a managed solution from source, check it, deploy to Test as the service principal
    ./pac-scripts.ps1 -Action Pack
    ./pac-scripts.ps1 -Action Check
    ./pac-scripts.ps1 -Action Import -Target Test -UseSpn

.EXAMPLE
    # Generate the deployment settings skeleton from the managed zip
    ./pac-scripts.ps1 -Action CreateSettings
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Auth', 'SetVersion', 'Export', 'Unpack', 'ExportUnpack', 'Pack', 'Check', 'CreateSettings', 'Import', 'All')]
    [string] $Action,

    [ValidateSet('Dev', 'Test', 'Prod')]
    [string] $Target = 'Test',

    [string] $SolutionName = 'ContosoAWOM',

    [string] $Version,

    [switch] $UseSpn
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------------------------
# Configuration: environment URLs and paths (adjust to your tenant)
# ---------------------------------------------------------------------------------------------
$Environments = @{
    Dev  = 'https://contoso-awom-dev.crm.dynamics.com'
    Test = 'https://contoso-awom-test.crm.dynamics.com'
    Prod = 'https://contoso-awom-prod.crm.dynamics.com'
}

$RepoRoot      = Split-Path -Parent $PSScriptRoot      # when copied to <repo>/scripts
$OutDir        = Join-Path $RepoRoot 'out'
$SolutionDir   = Join-Path $RepoRoot "src/solutions/$SolutionName"
$SettingsDir   = Join-Path $RepoRoot 'deployment/settings'
$UnmanagedZip  = Join-Path $OutDir "$SolutionName.zip"
$ManagedZip    = Join-Path $OutDir "${SolutionName}_managed.zip"
$CheckerOut    = Join-Path $OutDir 'checker'

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Invoke-Pac {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]] $PacArgs)
    Write-Host ">> pac $($PacArgs -join ' ')" -ForegroundColor Cyan
    & pac @PacArgs
    if ($LASTEXITCODE -ne 0) { throw "pac $($PacArgs[0]) $($PacArgs[1]) failed with exit code $LASTEXITCODE" }
}

# ---------------------------------------------------------------------------------------------
# Auth: one named profile per environment; SPN for automation, interactive for people
# ---------------------------------------------------------------------------------------------
function Connect-AwomEnvironment {
    param([string] $Name)
    $url = $Environments[$Name]
    $profileName = if ($UseSpn) { "AWOM-$Name-SPN" } else { "AWOM-$Name" }

    $existing = (& pac auth list) -join "`n"
    if ($existing -notmatch [regex]::Escape($profileName)) {
        if ($UseSpn) {
            foreach ($v in 'PP_CLIENT_ID', 'PP_CLIENT_SECRET', 'PP_TENANT_ID') {
                if (-not (Get-Item "env:$v" -ErrorAction SilentlyContinue)) { throw "Environment variable $v is not set." }
            }
            Invoke-Pac auth create --name $profileName --environment $url `
                --applicationId $env:PP_CLIENT_ID --clientSecret $env:PP_CLIENT_SECRET --tenant $env:PP_TENANT_ID
        }
        else {
            Invoke-Pac auth create --name $profileName --environment $url
        }
    }
    Invoke-Pac auth select --name $profileName
    Invoke-Pac org who
}

# ---------------------------------------------------------------------------------------------
# Set version in Dev (major.minor.build.revision) before export
# ---------------------------------------------------------------------------------------------
function Set-AwomVersion {
    if (-not $Version) { throw 'Pass -Version, e.g. 1.4.27.0' }
    Connect-AwomEnvironment -Name 'Dev'
    Invoke-Pac solution online-version --solution-name $SolutionName --solution-version $Version
}

# ---------------------------------------------------------------------------------------------
# Export unmanaged + managed from Dev (both are needed to unpack as 'Both')
# ---------------------------------------------------------------------------------------------
function Export-AwomSolution {
    Connect-AwomEnvironment -Name 'Dev'
    Invoke-Pac solution publish
    Invoke-Pac solution export --name $SolutionName --path $UnmanagedZip --overwrite --async
    Invoke-Pac solution export --name $SolutionName --path $ManagedZip --managed --overwrite --async
}

# ---------------------------------------------------------------------------------------------
# Unpack into source-control friendly folders
# ---------------------------------------------------------------------------------------------
function Expand-AwomSolution {
    Invoke-Pac solution unpack --zipfile $UnmanagedZip --folder $SolutionDir `
        --packagetype Both --allowDelete true --allowWrite true --processCanvasApps true
    Write-Host "Unpacked to $SolutionDir. Review 'git status' and commit on a feature branch." -ForegroundColor Green
}

# ---------------------------------------------------------------------------------------------
# Pack a managed solution from source (the build artefact)
# ---------------------------------------------------------------------------------------------
function Compress-AwomSolution {
    Invoke-Pac solution pack --zipfile $ManagedZip --folder $SolutionDir `
        --packagetype Managed --processCanvasApps true
    Invoke-Pac solution pack --zipfile $UnmanagedZip --folder $SolutionDir `
        --packagetype Unmanaged --processCanvasApps true
}

# ---------------------------------------------------------------------------------------------
# Solution checker (static analysis). Results: SARIF in $CheckerOut
# ---------------------------------------------------------------------------------------------
function Test-AwomSolution {
    Connect-AwomEnvironment -Name 'Dev'
    Invoke-Pac solution check --path $ManagedZip --outputDirectory $CheckerOut --geo Europe
    Write-Host "Checker results in $CheckerOut (open the .sarif with the SARIF Viewer extension)." -ForegroundColor Green
}

# ---------------------------------------------------------------------------------------------
# Deployment settings skeleton (env var values + connection references)
# ---------------------------------------------------------------------------------------------
function New-AwomSettings {
    New-Item -ItemType Directory -Force -Path $SettingsDir | Out-Null
    $file = Join-Path $SettingsDir 'deploymentSettings.template.json'
    Invoke-Pac solution create-settings --solution-zip $ManagedZip --settings-file $file
    Write-Host "Copy $file to deploymentSettings.test.json / .prod.json and fill in values." -ForegroundColor Green
}

# ---------------------------------------------------------------------------------------------
# Import managed solution with per-environment settings (upgrade in one step)
# ---------------------------------------------------------------------------------------------
function Import-AwomSolution {
    if ($Target -eq 'Dev') { throw 'Do not import the managed solution into Dev.' }
    $settings = Join-Path $SettingsDir ("deploymentSettings.{0}.json" -f $Target.ToLower())
    if (-not (Test-Path $settings)) { throw "Settings file not found: $settings" }

    Connect-AwomEnvironment -Name $Target
    Invoke-Pac solution import --path $ManagedZip --settings-file $settings `
        --async --max-async-wait-time 60 --activate-plugins --publish-changes --stage-and-upgrade
    Invoke-Pac solution list
}

switch ($Action) {
    'Auth'           { Connect-AwomEnvironment -Name $Target }
    'SetVersion'     { Set-AwomVersion }
    'Export'         { Export-AwomSolution }
    'Unpack'         { Expand-AwomSolution }
    'ExportUnpack'   { if ($Version) { Set-AwomVersion }; Export-AwomSolution; Expand-AwomSolution }
    'Pack'           { Compress-AwomSolution }
    'Check'          { Test-AwomSolution }
    'CreateSettings' { New-AwomSettings }
    'Import'         { Import-AwomSolution }
    'All'            {
        if ($Version) { Set-AwomVersion }
        Export-AwomSolution; Expand-AwomSolution; Compress-AwomSolution; Test-AwomSolution; Import-AwomSolution
    }
}
