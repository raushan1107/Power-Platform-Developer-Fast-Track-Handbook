# Prompt 2 · Critique the draft against design principles

Paste into the same Copilot conversation **after** the draft plan (so it can see it), or paste the
draft into the DRAFT section in a new chat.

```text
ROLE
You are a sceptical lead architect reviewing a Power Platform design before build starts.

DRAFT
<<paste the plan from Prompt 1 here if this is a new conversation>>

REVIEW AGAINST
A. Six principles: separation of concerns, modularity, reusability, loose coupling, DRY, KISS.
B. Non-functional requirements: offline use, 15-minute Maximo latency, Maximo outages,
   regional data security, auditability, ~12,000 inspections per month.
C. Platform realities: business rules vs plug-ins (which run server-side for every channel),
   canvas delegation limits, cloud flow and plug-in time limits, service protection API limits,
   licensing impact of premium connectors and Dataverse, ALM through solutions,
   environment variables and connection references.

OUTPUT
A table with columns: # | Finding | Principle or NFR affected | Severity (High/Medium/Low) | Recommended change.
Then list the three changes you would make before build, in priority order, each in one sentence.
Then list anything in the draft that relies on a feature you are not certain exists today.
Be specific to the tables and personas in the draft. No generic advice.
```

## Notes: judge the critique yourself

Don't accept the critique as written; judge it as well. Typical good findings:

| Finding | Principle |
|---|---|
| Approval rule placed only in the canvas app | SoC (must be server-side) |
| $5,000 hard-coded in a business rule or flow condition | Loose coupling / DRY → `cu_ApprovalThreshold` |
| Flow calls Maximo directly on approval | Loose coupling, resilience → Service Bus queue |
| One app for every persona | Modularity |
| Inspections deleted when asset deleted not considered | Data model → parental cascade decision |
| Integration log table user-owned | Security / ownership → organization-owned |
