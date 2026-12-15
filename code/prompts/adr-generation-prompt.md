# Prompt 3 · Generate an Architecture Decision Record (ADR)

Use after the team has **made** the decision. The model formats and sharpens; it does not decide.

```text
Write an Architecture Decision Record in Markdown using exactly this template. Use plain, short sentences.
Do not add options we did not consider. If something is missing, write "TBD" and list it under Open points.

TEMPLATE
# ADR-<number>: <decision as a short imperative sentence>
Status: <Proposed | Accepted | Superseded by ADR-x>     Date: <yyyy-mm-dd>     Deciders: <roles>
## Context
<forces: requirement, NFRs, constraints, facts about systems involved>
## Options considered
1. <option> (<one-line pros/cons>)
2. ...
## Decision
<chosen option and the main reason>
## Consequences
+ <positive>
- <negative / cost / new risk>
## Open points
- <item>

INPUT
ADR number: 0004
Decision: Store the work-order approval threshold in Dataverse environment variable cu_ApprovalThreshold
          (decimal, default 5000) and enforce it server-side in plug-in
          Contoso.AWOM.Plugins.WorkOrderValidation (PreOperation, synchronous) which sets cu_approvalrequired.
Deciders: Solution Architect, Lead Developer, Ops Manager (Elena)
Date: 2026-12-15
Options we considered:
  a) Hard-code 5000 in the canvas app OnSelect
  b) Business rule with table (entity) scope comparing cu_estimatedcost to 5000
  c) Cloud flow on create/update that sets cu_approvalrequired
  d) Plug-in reading the environment variable (chosen)
Facts: data arrives from the canvas app, the model-driven app, Excel import and Maximo sync;
       the threshold changes about once a year; approvals must start immediately after submit.
```

## Variation

Replace the INPUT block with any decision from Demo D1 (for example ADR-0005 "Use a parental
relationship from cu_asset to cu_inspection").
