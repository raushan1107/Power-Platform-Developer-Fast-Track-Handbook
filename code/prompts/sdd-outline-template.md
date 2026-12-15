# Solution Design Document — Asset & Work Order Management (AWOM)

| | |
|---|---|
| Version | 0.1 (draft from Demo D1) |
| Owner | Solution Architect |
| Reviewers | Lead Developer, Platform Admin (CoE), Integration Lead, Security, Ops Manager |
| Status | Draft |

> Fill the *italic* prompts. Sections marked **[D1]** are drafted in walkthrough D1 from requirement R-07.

## 1. Context and scope
* Business problem: *why AWOM, what Maximo stays responsible for.*
* Personas: Priya (field technician), Marcus (planner), Elena (approver / ops manager), Sam (platform admin), Dev (pro developer), external contractors.
* In scope: inspections, work-order requests, approvals, Maximo hand-off, contractor view.
* Out of scope: Maximo replacement, work execution scheduling in Maximo, finance posting.

## 2. Requirements
### 2.1 Functional (user stories)
| ID | Story | Acceptance criteria |
|---|---|---|
| R-07 **[D1]** | Raise WO from Major Issue / Fail inspection; approval over $5,000; in Maximo within 15 min; works with poor signal | *Given / When / Then …* |

### 2.2 Non-functional
| Area | Target |
|---|---|
| Volumes | ~60,000 assets, ~12,000 inspections/month, ~2,500 WOs/month |
| Latency | Approved WO in Maximo ≤ 15 min |
| Availability | Field app usable offline; tolerate Maximo 2 h weekly outage |
| Security | Regional visibility; cost visible to planners/approvers only |
| Audit | Auditing on cu_workorder status and cost |
| Accessibility | WCAG 2.1 AA |

## 3. Architecture overview **[D1]**
*Diagram: canvas (Field Inspector), model-driven (Back Office), Power Pages (Contractor Portal), Dataverse, flows, plug-in, Service Bus, Function, Maximo, Power BI.*

## 4. Data model **[D1]**
* ERD: cu_location 1:N cu_asset (Restrict) · cu_asset 1:N cu_workorder (Restrict) · cu_asset 1:N cu_inspection (Parental) · cu_integrationlog (organization-owned, no lookups).
* Table list with ownership, keys (alternate key cu_maximoassetid), autonumbers, choices (global cu_region).
* Data ownership: Maximo masters assets and WO execution; Dataverse masters inspections and WO requests until approved.
* Retention: *inspections 7 years, integration log 90 days (bulk delete job).*

## 5. Component design
| Component | Type | Reason chosen | ADR |
|---|---|---|---|
| AWOM Field Inspector | Canvas app (phone, offline) | Task-focused, offline | ADR-0001 |
| AWOM Back Office | Model-driven app | Data-dense, views, BPF, security-trimmed | ADR-0001 |
| AWOM UI Kit | Component library | Reuse across canvas apps | — |
| WorkOrderValidation | Plug-in | Server-side rule for every channel | ADR-0004 |
| WO \| Approval on Submit | Cloud flow + child flows | Human approval, modular | ADR-0002 |
| Contoso.HealthGauge | PCF | Reusable visual not available OOB | — |

## 6. Integration design
* Pattern per interface (sync / async / batch / virtual / analytics), contract, error handling, retry, monitoring.
* Maximo outbound: Dataverse service endpoint → Service Bus `workorder-events` → Function → Maximo (ADR-0003).
* Asset master inbound: *nightly batch upsert on cu_maximoassetid (dataflow or ADF).*

## 7. Security and governance
* Business units North / South; owner teams per region (Entra groups sg-awom-north, sg-awom-south).
* Roles: AWOM Field Technician, AWOM Planner, AWOM Approver, AWOM Administrator.
* Column security profile: AWOM Cost Visibility.
* DLP: Contoso Baseline (tenant) + Prod environment policy.

## 8. Environments and ALM
* Contoso-AWOM-Dev (developer), Contoso-AWOM-Test, Contoso-AWOM-UAT (optional), Contoso-AWOM-Prod (Managed Environment), Contoso-Pipelines-Host.
* Solutions: ContosoAWOM_Core, _Apps, _Automation, _Integration. Environment variables and connection references listed in the appendix.

## 9. Decisions (ADR log) and risks
| ADR | Title | Status |
|---|---|---|
| 0001 | Two apps by persona (canvas + model-driven) | Accepted |
| 0002 | Approvals in cloud flows with child flows | Accepted |
| 0003 | Maximo integration asynchronous via Service Bus | Accepted |
| 0004 | Approval threshold in env var, enforced by plug-in | Proposed |

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Offline conflict on same WO | Medium | Medium | Field app edits only own Draft WOs |
| Maximo API changes | Low | High | Function owns mapping; contract tests |

## Appendix
* Environment variables: cu_ApprovalThreshold, cu_AssetRiskApiHost, cu_MaximoBaseUrl, cu_ApprovalsTeamEmail, cu_AssetRiskApiKey.
* Connection references: cu_CR_Dataverse, cu_CR_Outlook, cu_CR_Approvals, cu_CR_Teams, cu_CR_AssetRiskApi.
