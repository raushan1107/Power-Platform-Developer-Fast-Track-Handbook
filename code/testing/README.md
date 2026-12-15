# code/testing

Ready-made quality assets for Module 08 and Demo D12.

| File | What it is |
|---|---|
| `playwright/awom.spec.ts` | **Recommended UI tests.** TypeScript end-to-end tests using the Power Platform Playwright samples toolkit: Field Inspector smoke test, the R-07 regression (failed inspection raises a submitted work order) and a model-driven column-security check. |
| `testPlan.fx.yaml` | **Legacy.** The same journeys as a Power Apps Test Engine plan (YAML + Power Fx). Test Engine was deprecated by Microsoft in April 2026; kept for teams that still run it and for comparison. |
| `Contoso.AWOM.Plugins.Tests/Contoso.AWOM.Plugins.Tests.csproj` | xUnit test project (.NET Framework 4.6.2, same as the plug-in). |
| `Contoso.AWOM.Plugins.Tests/WorkOrderValidationTests.cs` | Plug-in unit tests with **FakeXrmEasy** (in-memory Dataverse). |
| `Contoso.AWOM.Plugins.Tests/WorkOrderValidationMoqTests.cs` | The same rule tested with **Moq** mocks of `IServiceProvider` / `IOrganizationService` (no third-party fake). |

## 1. UI tests with Playwright (recommended)

Microsoft deprecated Power Apps Test Engine in April 2026 and points to the **Power Platform Playwright samples** (Learn: "Power Platform Playwright samples overview"; repo `microsoft/power-platform-playwright-samples`). The toolkit gives you `AppProvider` (launch canvas or model-driven apps), `CanvasAppPage` (iframe + wait helpers), `ModelDrivenAppPage` (grid, form, command bar) and `LocatorUtils.getByControlName`.

Prerequisites: Node.js LTS, Git, the AWOM apps in `Contoso-AWOM-Dev`, a test user with the *AWOM Field Technician* role (Priya).

1. Clone the samples repo and follow its README to install (it is a Rush monorepo) and to create the storage-state sign-in for Priya.
2. Copy `playwright/awom.spec.ts` to `packages/e2e-tests/tests/awom/`.
3. Check control names match your app (`galAssets`, `btnInspect`, `drpResult`, `txtReading`, `txtNotes`, `btnSaveInspection`, `btnRaiseWorkOrder`, `txtWoTitle`, `btnSubmitWorkOrder`, `lblWoStatus`).
4. Run from `packages/e2e-tests`:

```powershell
npx playwright test tests/awom            # headless
npx playwright test tests/awom --headed   # watch it drive the app (demo)
npx playwright show-report                # HTML report with traces
```

The same command runs in GitHub Actions or Azure Pipelines after deployment to `Contoso-AWOM-Test`.

## 1b. Legacy: Test Engine

If your team still runs Test Engine, `testPlan.fx.yaml` contains equivalent test cases. Set `appLogicalName`, set `$env:user1Email`, then:

```powershell
pac test run --test-plan-file .\testPlan.fx.yaml --tenant <tenant-id> --environment-id <environment-id>
```

Plan a migration to Playwright: Test Engine documentation and repository are no longer maintained.

## 2. Plug-in unit tests

```powershell
cd .\Contoso.AWOM.Plugins.Tests
dotnet test
```

Assumptions about the plug-in under test (align with `handbook/code/plugin`):

- Class `Contoso.AWOM.Plugins.WorkOrderValidation : IPlugin`, registered on `cu_workorder` Create and Update, PreOperation (stage 20), synchronous.
- Retrieves the asset with `IOrganizationService.Retrieve("cu_asset", id, columns)` and throws `InvalidPluginExecutionException` (message contains "Retired") when `cu_status` = Retired (`415200003`).
- Reads `cu_ApprovalThreshold` from `environmentvariabledefinition` / `environmentvariablevalue`, defaulting to 5000, and sets `cu_approvalrequired` on the Target.

If your plug-in reads the threshold differently (for example from secure/unsecure configuration), adjust `Threshold_Is_Read_From_Environment_Variable`.

### Licensing note

FakeXrmEasy v1 (MIT) targets older SDKs. FakeXrmEasy v2 and later require a licence choice in code (`SetLicense(FakeXrmEasyLicense.NonCommercial)` for training / non-commercial use; RPL-1.5 or commercial licences for company use). Confirm with your organisation before using it in a commercial pipeline. The Moq file shows the licence-free alternative.
