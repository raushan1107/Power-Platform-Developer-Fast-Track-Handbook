# code/github — GitHub Actions for Power Platform

Supports **Module 07 · ALM and DevOps** and **Demo D11 · Source control & GitHub Actions**.
Uses [GitHub Actions for Power Platform](https://github.com/microsoft/powerplatform-actions) `@v1`
(`actions-install`, `who-am-i`, `export-solution`, `unpack-solution`, `branch-solution`, `pack-solution`, `check-solution`, `import-solution`).

| File | Trigger | What it does |
|---|---|---|
| `.github/workflows/export-unpack.yml` | Manual (`workflow_dispatch`) | Optionally stamps a version in Dev, exports unmanaged + managed `ContosoAWOM` from `Contoso-AWOM-Dev`, unpacks (`Both`, canvas apps processed), commits to `export/ContosoAWOM-<run>` with `branch-solution`, opens a PR to `main`. |
| `.github/workflows/release.yml` | Push to `main`, PRs to `main`, manual | **build**: stamps `major.minor.<run>.0`, packs a managed solution from source, runs solution checker (fails on any High issue), uploads artefact. **deploy-test**: imports to Test with `deploymentSettings.test.json`. **deploy-prod**: waits for the `production` environment approval, imports to Prod with `deploymentSettings.prod.json`, tags `v<version>`. PRs run only the build job. |

## Repository layout expected

```
contoso-awom/
├─ .github/workflows/export-unpack.yml, release.yml
├─ src/solutions/ContosoAWOM/          (unpacked solution; created by export-unpack)
└─ deployment/settings/deploymentSettings.test.json, deploymentSettings.prod.json   (copy from ../alm)
```

## One-time setup

1. **Service principal**: run `../alm/setup-spn.ps1` (app registration `sp-contoso-awom-alm`, application user with System Administrator in Dev, Test, Prod).
2. **Secrets** (Settings → Secrets and variables → Actions → Secrets): `POWERPLATFORM_CLIENT_ID`, `POWERPLATFORM_TENANT_ID`, `POWERPLATFORM_CLIENT_SECRET`.
3. **Variables**: `POWERPLATFORM_DEV_URL`, `POWERPLATFORM_TEST_URL`, `POWERPLATFORM_PROD_URL`.
4. **Environments** (Settings → Environments): `dev`, `test`, `production`. On `production` add **Required reviewers** (Elena / CAB) and restrict **Deployment branches** to `main`. Environment-level secrets can override repository secrets if Prod uses a different app registration.
5. **Workflow permissions** (Settings → Actions → General): Read and write, and allow GitHub Actions to create pull requests.
6. **Branch protection** on `main`: require PRs, require the `release / build` check to pass.

## Federated credentials (no client secret)

`setup-spn.ps1 -CredentialType GitHubFederated` adds federated credentials with subject `repo:<org>/<repo>:environment:<env>`.
PAC CLI supports GitHub OIDC (`pac auth create --githubFederated --applicationId <id> --tenant <tenant> --environment <url>`), and the jobs then need `permissions: id-token: write`.
Check the current `microsoft/powerplatform-actions` README for the federated-auth inputs supported by the actions you use before removing the secret.

## Runners

The v1 actions run on `ubuntu-latest` and `windows-latest`. If a step fails on Linux because of a Windows-only dependency in your solution tooling, switch that job to `windows-latest`.
