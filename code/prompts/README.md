# code/prompts — Copilot prompts for requirement → design

Used by **Demo D1 · Requirement → design** (Module 01) and reusable on real projects.

| File | Use it in | Purpose |
|---|---|---|
| `plan-designer-prompt.md` | Power Apps **Plan designer** (make.powerapps.com) or Microsoft 365 Copilot | Turn requirement R-07 plus context into a first-cut data model and solution plan. |
| `critique-prompt.md` | Microsoft 365 Copilot (or any chat model approved by your organisation) | Ask the model to review the draft against the six design principles, NFRs and platform limits. |
| `adr-generation-prompt.md` | Microsoft 365 Copilot | Produce an Architecture Decision Record in the course template from a decision you have made. |
| `sdd-outline-template.md` | Word / Loop / repo `docs/` | Solution Design Document skeleton with the AWOM sections pre-filled where Demo D1 decides them. |

## How to use

1. Open the file, copy everything inside the fenced `text` block.
2. Paste into the tool named in the table. Keep the CONTEXT section; it stops the model inventing names.
3. Treat the output as a draft. The architect decides; the model proposes.

## Prerequisites

* Plan designer needs a Dataverse environment where the feature is available to makers (check the environment's
  generative AI settings and region availability in the Power Platform admin center; features and labels change, so verify on Microsoft Learn).
* Microsoft 365 Copilot licence for the M365 route. Do not paste real customer data or secrets into any prompt.
