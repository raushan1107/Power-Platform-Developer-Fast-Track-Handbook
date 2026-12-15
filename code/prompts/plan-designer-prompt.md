# Prompt 1 · Plan designer / M365 Copilot — draft data model and solution plan from R-07

Paste the block below into **make.powerapps.com → Home → describe what you want to build (Plan designer)**,
or into Microsoft 365 Copilot. Plan designer accepts long descriptions; if it truncates, paste the
REQUIREMENT section first and add CONTEXT and CONSTRAINTS as a follow-up message.

```text
ROLE
You are a Microsoft Power Platform solution architect. Produce a first-cut solution plan that a
senior team will review. Prefer out-of-box features, then configuration, then low-code, then pro-code.

REQUIREMENT (R-07)
"As a field technician, I want to raise a work order from an inspection when the result is Major Issue
or Fail, so that repairs start the same day. Work orders over $5,000 need Ops Manager approval.
Approved orders must appear in Maximo within 15 minutes. Must work with poor signal."

CONTEXT
- Company: Contoso Utilities, water and power utility, about 3,000 staff, 4 regions (North, South, East, West).
- IBM Maximo is the system of record for assets and work-order execution. The new solution modernises
  the front end: inspections, work-order requests and approvals.
- Personas: Priya (field technician, phone, often offline), Marcus (planner, desktop),
  Elena (approver / ops manager), Sam (platform admin), Dev (pro developer).
- Use Microsoft Dataverse. Publisher prefix: cu. Use these table names if you need them:
  cu_location, cu_asset, cu_workorder, cu_inspection, cu_integrationlog.
- Volumes: ~60,000 assets, ~12,000 inspections per month, ~2,500 work orders per month.

CONSTRAINTS
- Technicians see only their own region's data.
- Maximo has a weekly 2-hour maintenance window and rate-limits its REST API.
- Approval threshold may change; it must not be hard-coded.
- Everything must be deployable through solutions from Dev to Test to Prod.

OUTPUT (use headings exactly)
1. Personas and the app each one uses (canvas, model-driven, Power Pages, Teams, Copilot Studio) with one-line reason.
2. Data model: for each table give columns (logical name, type), primary name column, ownership
   (user/team or organization), relationships with cascade behaviour, alternate keys, and choices
   (say global or local).
3. Business logic: each rule, where it runs (client, business rule, Power Fx formula column, plug-in,
   cloud flow, Azure) and why.
4. Integration with Maximo: pattern (sync, async, batch), direction, error handling.
5. Security: business units, teams, roles, column security.
6. Assumptions and open questions (at least 5).
Keep it under 900 words. Do not invent product features; flag anything you are unsure of.
```

## What good output looks like (check your result against this)

* Two apps (canvas for Priya, model-driven for Marcus and Elena) rather than one.
* `cu_workorder` → `cu_asset` lookup; `cu_inspection` → `cu_asset` lookup; ideally a parental relationship for inspections.
* An alternate key on the Maximo asset ID.
* Approval threshold in an environment variable; enforcement on the server.
* An asynchronous Maximo integration (queue) because of the maintenance window.

Expect at least two of these to be missing or wrong. That gap is the point of walkthrough D1: AI drafts quickly, but you still own the decisions.
