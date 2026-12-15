<#
.SYNOPSIS
    Contoso Utilities · AWOM · create the ALM service principal and application users.

.DESCRIPTION
    1. Creates (or reuses) the Entra ID app registration 'sp-contoso-awom-alm' and its service principal.
    2. Adds EITHER a client secret OR GitHub federated credentials (workload identity federation, no secret).
    3. Registers the app as an APPLICATION USER with a security role in each Power Platform environment.
    4. (Optional) Prepares Key Vault for Secret environment variables:
         - registers the Microsoft.PowerPlatform resource provider on the subscription
         - grants the Dataverse service principal 'Key Vault Secrets User' on the vault

    Prerequisites
      - Azure CLI (az) signed in as a user who can create app registrations (Application Developer or higher)
        and assign roles on the Key Vault (Owner / User Access Administrator on the vault).
      - Power Platform CLI (pac) signed in as a Power Platform admin (or System Administrator of each env).

    Alternative for a quick start (creates a NEW app registration and the application user in one go):
        pac admin create-service-principal --environment https://contoso-awom-test.crm.dynamics.com --role "System Administrator"

.EXAMPLE
    ./setup-spn.ps1 -CredentialType Secret
.EXAMPLE
    ./setup-spn.ps1 -CredentialType GitHubFederated -GitHubRepo "contoso-utilities/contoso-awom"
.EXAMPLE
    ./setup-spn.ps1 -CredentialType Secret -ConfigureKeyVault -KeyVaultName kv-contoso-awom-test -KeyVaultResourceGroup rg-contoso-awom-test
#>
[CmdletBinding()]
param(
    [ValidateSet('Secret', 'GitHubFederated', 'None')]
    [string] $CredentialType = 'Secret',

    [string] $AppName = 'sp-contoso-awom-alm',

    [string] $GitHubRepo = 'contoso-utilities/contoso-awom',

    [string[]] $GitHubEnvironments = @('dev', 'test', 'production'),

    [hashtable] $Environments = @{
        Dev  = 'https://contoso-awom-dev.crm.dynamics.com'
        Test = 'https://contoso-awom-test.crm.dynamics.com'
        Prod = 'https://contoso-awom-prod.crm.dynamics.com'
    },

    [string] $SecurityRole = 'System Administrator',

    [switch] $ConfigureKeyVault,
    [string] $KeyVaultName = 'kv-contoso-awom-dev',
    [string] $KeyVaultResourceGroup = 'rg-contoso-awom-dev'
)

$ErrorActionPreference = 'Stop'

function Assert-LastExit([string] $what) {
    if ($LASTEXITCODE -ne 0) { throw "$what failed (exit code $LASTEXITCODE)." }
}

# -------------------------------------------------------------------------------------------
# 1. App registration + service principal (idempotent)
# -------------------------------------------------------------------------------------------
$tenantId = az account show --query tenantId -o tsv; Assert-LastExit 'az account show'
$appId = az ad app list --display-name $AppName --query "[0].appId" -o tsv
if (-not $appId) {
    Write-Host "Creating app registration $AppName" -ForegroundColor Cyan
    $appId = az ad app create --display-name $AppName --sign-in-audience AzureADMyOrg --query appId -o tsv
    Assert-LastExit 'az ad app create'
}
$spId = az ad sp list --filter "appId eq '$appId'" --query "[0].id" -o tsv
if (-not $spId) {
    az ad sp create --id $appId | Out-Null; Assert-LastExit 'az ad sp create'
}
Write-Host "App (client) ID: $appId   Tenant ID: $tenantId" -ForegroundColor Green

# -------------------------------------------------------------------------------------------
# 2. Credential
# -------------------------------------------------------------------------------------------
switch ($CredentialType) {
    'Secret' {
        # Short-lived secret, appended so existing secrets are not invalidated.
        $secret = az ad app credential reset --id $appId --append --display-name "alm-$(Get-Date -Format yyyyMMdd)" `
            --years 1 --query password -o tsv
        Assert-LastExit 'az ad app credential reset'
        Write-Host 'Client secret created. Store it NOW as a CI secret (GitHub: POWERPLATFORM_CLIENT_SECRET; Azure DevOps: service connection). It is not shown again.' -ForegroundColor Yellow
        Write-Host $secret
    }
    'GitHubFederated' {
        foreach ($envName in $GitHubEnvironments) {
            $fic = @{
                name        = "github-$($GitHubRepo.Replace('/', '-'))-$envName"
                issuer      = 'https://token.actions.githubusercontent.com'
                subject     = "repo:$($GitHubRepo):environment:$envName"
                description = "GitHub Actions, environment '$envName'"
                audiences   = @('api://AzureADTokenExchange')
            } | ConvertTo-Json -Compress
            $tmp = New-TemporaryFile
            Set-Content -Path $tmp -Value $fic -Encoding utf8
            az ad app federated-credential create --id $appId --parameters "@$tmp" | Out-Null
            Assert-LastExit "federated credential for $envName"
            Remove-Item $tmp
            Write-Host "Federated credential added for environment '$envName'." -ForegroundColor Green
        }
        # Pull-request builds (no environment) need their own subject if they must authenticate:
        #   subject = "repo:<org>/<repo>:pull_request"
    }
    'None' { Write-Host 'No credential created.' }
}

# -------------------------------------------------------------------------------------------
# 3. Application user in every environment
#    UI equivalent: PPAC > Environments > <env> > Settings > Users + permissions > Application users > + New app user
# -------------------------------------------------------------------------------------------
foreach ($key in $Environments.Keys) {
    $url = $Environments[$key]
    Write-Host "Adding application user to $key ($url) with role '$SecurityRole'" -ForegroundColor Cyan
    pac admin assign-user --environment $url --user $appId --role $SecurityRole --application-user
    Assert-LastExit "pac admin assign-user ($key)"
}

# -------------------------------------------------------------------------------------------
# 4. Key Vault for Secret environment variables (optional)
# -------------------------------------------------------------------------------------------
if ($ConfigureKeyVault) {
    Write-Host 'Registering Microsoft.PowerPlatform resource provider' -ForegroundColor Cyan
    az provider register --namespace Microsoft.PowerPlatform | Out-Null; Assert-LastExit 'az provider register'

    $vaultId = az keyvault show --name $KeyVaultName --resource-group $KeyVaultResourceGroup --query id -o tsv
    Assert-LastExit 'az keyvault show'

    # Well-known application ID of the 'Dataverse' first-party service principal
    $dataverseAppId = '00000007-0000-0000-c000-000000000000'
    az role assignment create --assignee $dataverseAppId --role 'Key Vault Secrets User' --scope $vaultId | Out-Null
    Assert-LastExit 'az role assignment create'
    Write-Host "Dataverse can now read secrets in $KeyVaultName (RBAC). Makers creating Secret env vars also need read access." -ForegroundColor Green
}

Write-Host ''
Write-Host 'Next steps' -ForegroundColor Green
Write-Host "  GitHub  : secrets POWERPLATFORM_CLIENT_ID=$appId, POWERPLATFORM_TENANT_ID=$tenantId (+ POWERPLATFORM_CLIENT_SECRET if using a secret)"
Write-Host '  ADO     : Project settings > Service connections > New > Power Platform (one per environment), using the same app.'
Write-Host '  Verify  : pac auth create --name AWOM-Test-SPN --environment <url> --applicationId <id> --clientSecret <secret> --tenant <tenant>; pac org who'
