# code/powerfx — Power Fx for the AWOM apps

Used by **Demo D3 · Components, Power Fx & model-driven** and referenced from Module 03.

| File | Paste into | What it shows |
|---|---|---|
| `App.Formulas.fx` | AWOM Field Inspector → App → **Formulas** (whole file) | Named formulas (`nfTheme`, `nfMe`, `nfIsOnline`, `nfApprovalThreshold`) and pure user-defined functions (`fxPriorityColour`, `fxResultNeedsWO`, `fxLastInspectedText`, …). |
| `App.Properties.fx` | App → StartScreen, OnStart, OnError, ConfirmExit | Declarative start screen with deep link, minimal OnStart, global error handler with `Trace()`. |
| `AWOM-UI-Kit.components.fx` | Component library **AWOM UI Kit** | Custom property tables and formulas for `cmpHeader`, `cmpStatusChip`, `cmpConfirmDialog`, plus how the Field Inspector instances are wired. |
| `FieldInspector.screens.fx` | scrHome, scrInspection, scrWorkOrder controls | Delegable gallery, `Concurrent()`, `With()`, `Patch` + `IfError` + `Error()` patterns for R-07. |
| `ErrorHandling.fx` | Any behaviour property | Eight error-handling patterns: `IfError`, `Error`, `Errors()`, `IsError` in `ForAll`, `App.OnError`, logging to `cu_integrationlog`. |
| `BackOffice.commands.fx` | AWOM Back Office → command designer | Modern commands: Submit for approval (grid), Mark completed (form), Open asset (grid). |

## Format

Each file is a set of blocks. A block starts with `// === control.Property ===` and the lines
under it are the formula for that one property. `// (Property)` inside a block introduces a second,
short formula for a related property. `App.Formulas.fx` is the exception: the whole file is one
valid `App.Formulas` value.

## Assumptions

* Tables and columns use the display names in `code/data/README.md` (for example **WO Status**, **Asset Status**).
  Local choices appear in Power Fx as `'WO Status (Work Orders)'`, `'Result (Inspections)'`, etc.
* Classic Text input controls (`.Text`), to match `code/testing/testPlan.fx.yaml`. If you use the modern
  Text input, replace `.Text` with `.Value`.
* Data sources added to the app: Assets, Locations, Inspections, Work Orders, Integration Logs, Users,
  Environment Variable Definitions, Environment Variable Values.
* User-defined functions are generally available in current studio versions. Behaviour UDFs (with `{ }`)
  and some component property kinds may still sit behind *Settings → Updates*; check before you start.

## Prerequisites

Solution `ContosoAWOM` with the data model from Demo D2 and seed data loaded (`code/data`).
