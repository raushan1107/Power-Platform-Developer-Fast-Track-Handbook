# code/flows — modular cloud flows with error handling (Demo D4, Module 04)

Ready-made assets for **Demo D4 · Modular flows & error handling** and **Module 04 · Power Automate & Dataverse best practices**.

| File | What it is | How to use it |
|---|---|---|
| `expressions.md` | Every expression used in D4, ready to paste into the expression editor (fx). | Copy one expression at a time into the **Expression** tab of the dynamic-content pane. |
| `child-request-approval.schema.json` | Input (trigger) and output (response) contract of **CHILD \| Request Approval**. | Build the child's *Manually trigger a flow* inputs and *Respond to a PowerApp or flow* outputs to match. |
| `child-log-error.schema.json` | Input and output contract of **CHILD \| Log Error**. | Same as above. |
| `wo-approval-on-submit.definition.json` | Workflow Definition Language (WDL) definition of the parent **WO \| Approval on Submit**, as it appears in an unpacked solution (`Workflows/*.json`, `properties.definition`). | Read it, diff it in code review, or compare with your own export. Do not paste it into the designer. |
| `scope-try-catch-finally.snippet.json` | Minimal, valid WDL snippet showing three scopes wired with `runAfter`. | Teaching aid for "what does *Configure run after* actually write?". |

## Prerequisites

- Environment `Contoso-AWOM-Dev` with Dataverse and the AWOM tables (built in Demo D2).
- A solution (`ContosoAWOM` for the demos; `ContosoAWOM_Automation` in the segmented design) containing:
  - connection references `cu_CR_Dataverse`, `cu_CR_Approvals`, `cu_CR_Outlook`
  - environment variables `cu_ApprovalsTeamEmail` (text) and `cu_ApprovalThreshold` (decimal, default 5000)
- Licences: the Dataverse connector is premium, so makers and flow owners need a Power Automate Premium (or Power Apps per-app/per-user that covers the context) licence.

## Choice values assumed

The publisher choice-value prefix is **41,520**, so the first option of every local choice is `415200000`. The expressions assume:

| Column | Value | Label |
|---|---|---|
| `cu_workorder.cu_status` | 415200000 | Draft |
| | 415200001 | Submitted |
| | 415200002 | Approved |
| | 415200003 | Rejected |
| | 415200004 | Scheduled |
| | 415200005 | In Progress |
| | 415200006 | Completed |
| | 415200007 | Cancelled |
| `cu_integrationlog.cu_severity` | 415200000 / 415200001 / 415200002 | Info / Warning / Error |

Check the real values in your environment (make.powerapps.com → Tables → Work Order → Columns → Status → Choices) and adjust if they differ.

## Child-flow trigger keys

The classic *Manually trigger a flow* trigger names its inputs `text`, `text_1`, `number`, `email` and so on, in the order you add them. The display title (for example *Severity*) is only a label. The schema files list both, so the expressions in `expressions.md` line up with the keys you get if you add the inputs **in the order shown**.

## Build order

1. Build **CHILD \| Log Error** first (it has no dependencies).
2. Build **CHILD \| Request Approval**.
3. For both children: open the flow's details page → **Run only users** → **Edit** → for every connection choose the embedded connection (**not** "Provided by run-only user"). A child flow cannot prompt for connections.
4. Build the parent **WO \| Approval on Submit** in the same solution.

See `../../demos/demo-04-modular-flows-error-handling.html` for the full step-by-step walkthrough.
