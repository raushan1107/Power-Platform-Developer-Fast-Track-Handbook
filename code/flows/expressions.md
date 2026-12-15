# Expressions for Demo D4 — ready to paste

All expressions below are written for the **expression editor** (the *fx* / *Expression* tab). Paste them **without** a leading `@`; the designer adds it. Where a value is typed into a plain text box (for example *Filter rows*), it is marked **(text box)**.

Action names assume you renamed actions exactly as in the demo. The designer turns spaces into underscores in references, so the action *Filter Try failures* is referenced as `body('Filter_Try_failures')`.

> Choice values assume the publisher prefix 41,520 (Submitted = 415200001, Approved = 415200002, Rejected = 415200003; Integration Log severity Info/Warning/Error = 415200000/1/2). Verify in your environment.

---

## 1. Parent trigger · *When a Work Order is submitted*

Dataverse trigger: **When a row is added, modified or deleted**

| Setting | Value |
|---|---|
| Change type | Modified |
| Table name | Work Orders |
| Scope | Organization |
| Select columns **(text box)** | `cu_status` |
| Filter rows **(text box)** | `cu_status eq 415200001` |

Trigger condition (Settings → Trigger conditions → + Add). Here you **do** type the leading `@`:

```
@not(empty(triggerOutputs()?['body/_cu_assetid_value']))
```

Optional second trigger condition: ignore changes made by the integration service account. Replace the GUID with the `systemuserid` of your own service account (Settings → Users → open the user → the ID is in the URL):

```
@not(equals(triggerOutputs()?['body/_modifiedby_value'], '6f1c3a52-0b8e-4b7d-9a43-2d5e8c0f7a11'))
```

Several trigger conditions are combined with **AND**. For OR, put both tests in one expression with `or(...)`.

---

## 2. Correlation and run URL (top level, before *Try*)

**Compose Correlation Id**

```
concat(triggerOutputs()?['body/cu_wonumber'], '|', workflow()?['run']?['name'])
```

**Compose Run URL** — the deep link to this exact run in the maker portal:

```
concat('https://make.powerautomate.com/environments/', workflow()?['tags']?['environmentName'], '/flows/', workflow()?['name'], '/runs/', workflow()?['run']?['name'])
```

`workflow()` returns metadata about the running flow: `name` (flow ID), `run.name` (run ID) and `tags.environmentName` (environment ID). Note that in solution flows `workflow()?['name']` is the flow's runtime ID, which is what the run-history URL expects.

---

## 3. Inside *Try*

**Get Asset row** (Dataverse → Get a row by ID → Table: Assets) · Row ID

Production value:

```
triggerOutputs()?['body/_cu_assetid_value']
```

Demo value with a **failure switch** (a title that contains `FAIL-TEST` asks for an asset that does not exist, which returns HTTP 404 and fails the action without retries):

```
if(contains(triggerOutputs()?['body/cu_title'], 'FAIL-TEST'), '00000000-0000-0000-0000-000000000001', triggerOutputs()?['body/_cu_assetid_value'])
```

Select columns **(text box)**: `cu_name,cu_assetnumber,cu_status`

**Condition Approval required** — left side:

```
triggerOutputs()?['body/cu_approvalrequired']
```

operator *is equal to*, right side expression `true`.

**Run Child Request Approval** inputs:

| Child input | Expression |
|---|---|
| WorkOrderId | `triggerOutputs()?['body/cu_workorderid']` |
| WorkOrderNumber | `triggerOutputs()?['body/cu_wonumber']` |
| Title | `triggerOutputs()?['body/cu_title']` |
| EstimatedCost | `float(coalesce(triggerOutputs()?['body/cu_estimatedcost'], 0))` |
| AssetName | `outputs('Get_Asset_row')?['body/cu_name']` |
| ApproverEmail | `parameters('Approvals Team Email (cu_ApprovalsTeamEmail)')` |
| CorrelationId | `outputs('Compose_Correlation_Id')` |

**Update WO set outcome** (Dataverse → Update a row → Work Orders) · Status:

```
if(equals(body('Run_Child_Request_Approval')?['outcome'], 'Approve'), 415200002, 415200003)
```

**Update WO auto-approve** · Status: `415200002`

---

## 4. Inside *Catch* (Configure run after → *Try*: **has failed**, **has timed out**)

**Filter Try failures** (Data Operation → Filter array)

From:

```
result('Try')
```

Condition (edit in advanced mode):

```
@or(equals(item()?['status'], 'Failed'), equals(item()?['status'], 'TimedOut'))
```

**Compose Error message**

```
coalesce(first(body('Filter_Try_failures'))?['error']?['message'], first(body('Filter_Try_failures'))?['outputs']?['body']?['error']?['message'], 'Unknown failure in Try scope')
```

**Compose Failed action name**

```
coalesce(first(body('Filter_Try_failures'))?['name'], 'unknown')
```

**Run Child Log Error** inputs:

| Child input | Expression |
|---|---|
| Source | `concat(workflow()?['tags']?['flowDisplayName'], ' / ', outputs('Compose_Failed_action_name'))` |
| CorrelationId | `outputs('Compose_Correlation_Id')` |
| Severity | `Error` (plain text) |
| Message | `outputs('Compose_Error_message')` |
| Payload | `string(body('Filter_Try_failures'))` |
| RunUrl | `outputs('Compose_Run_URL')` |

> `workflow()?['tags']?['flowDisplayName']` is populated in current cloud flows. If it is empty in your tenant, hard-code the flow name: `'WO | Approval on Submit'`.

---

## 5. *Finally* (Configure run after → *Catch*: **is successful**, **has failed**, **is skipped**, **has timed out**)

**Compose Run summary**

```
concat('WO ', triggerOutputs()?['body/cu_wonumber'], ' | Try=', actions('Try')?['status'], ' | Catch=', actions('Catch')?['status'])
```

**Condition Did Catch run** (after *Finally*, run after: is successful, has failed):

```
@not(equals(actions('Catch')?['status'], 'Skipped'))
```

Yes branch → **Terminate** · Status *Failed* · Code `WO_APPROVAL_FAILED` · Message:

```
concat('Handled failure. See Integration Log, correlation ', outputs('Compose_Correlation_Id'))
```

Terminating as *Failed* keeps the run red in run history and in analytics, even though *Catch* handled the error. A run that "succeeds" after swallowing an error is invisible to monitoring.

---

## 6. Child flow expressions

### CHILD | Request Approval

**Start and wait for an approval** → Title:

```
concat('Approve ', triggerBody()?['text_1'], ': ', triggerBody()?['text_2'])
```

Details (Markdown is supported in the approval details):

```
concat('**Asset:** ', triggerBody()?['text_3'], '\n\n**Estimated cost:** ', formatNumber(triggerBody()?['number'], 'C2', 'en-US'), '\n\n**Correlation:** ', triggerBody()?['text_5'])
```

Item link (model-driven app record URL; set the app ID once in an environment variable if you prefer):

```
concat('https://', uriHost(workflow()?['tags']?['environmentWebUrl']), '/main.aspx?pagetype=entityrecord&etn=cu_workorder&id=', triggerBody()?['text'])
```

> If `environmentWebUrl` is empty in your tenant, store the org URL in a text environment variable (for example `https://contoso-awom-dev.crm.dynamics.com`) and use that instead.

**Respond to a PowerApp or flow** outputs:

| Output | Expression |
|---|---|
| outcome | `outputs('Start_and_wait_for_an_approval')?['body/outcome']` |
| approverEmail | `first(outputs('Start_and_wait_for_an_approval')?['body/responses'])?['responder']?['email']` |
| comments | `coalesce(first(outputs('Start_and_wait_for_an_approval')?['body/responses'])?['comments'], '')` |

### CHILD | Log Error

**Add a new row** (Integration Logs) → Severity:

```
if(equals(triggerBody()?['text_2'], 'Error'), 415200002, if(equals(triggerBody()?['text_2'], 'Warning'), 415200001, 415200000))
```

Name:

```
concat(formatDateTime(utcNow(), 'yyyy-MM-dd HH:mm:ss'), ' | ', triggerBody()?['text'])
```

Message (Dataverse text columns have a max length; truncate defensively to 4,000 characters):

```
substring(coalesce(triggerBody()?['text_3'], ''), 0, min(length(coalesce(triggerBody()?['text_3'], '')), 4000))
```

Payload (append the run URL so the log row links back to the failed run):

```
concat('RunUrl: ', triggerBody()?['text_5'], '\n\n', coalesce(triggerBody()?['text_4'], ''))
```

**Respond to a PowerApp or flow** (Configure run after → *Add a new row*: **is successful**, **has failed**) outputs:

| Output | Expression |
|---|---|
| logId | `coalesce(outputs('Add_a_new_row')?['body/cu_integrationlogid'], '')` |
| logged | `equals(actions('Add_a_new_row')?['status'], 'Succeeded')` |

The logger always responds, so a logging failure never fails the caller's Catch.

---

## 7. Retry policy (action → Settings → Networking → Retry policy)

| Policy | Fields | Example |
|---|---|---|
| Default | none | exponential, up to 4 retries |
| Exponential interval | Count, Interval, Minimum interval, Maximum interval (ISO 8601) | 6, `PT10S`, `PT5S`, `PT1H` |
| Fixed interval | Count, Interval | 3, `PT30S` |
| None | none | fail on first error |

In code view the same setting is a `retryPolicy` object, for example:

```json
"retryPolicy": { "type": "exponential", "count": 6, "interval": "PT10S", "minimumInterval": "PT5S", "maximumInterval": "PT1H" }
```

---

## 8. Everyday expression cheat sheet

| Need | Expression |
|---|---|
| Null-safe value with default | `coalesce(triggerOutputs()?['body/cu_estimatedcost'], 0)` |
| Is a field empty? | `empty(triggerOutputs()?['body/cu_description'])` |
| Today in UTC, ISO | `utcNow()` |
| Local time for UK users | `convertFromUtc(utcNow(), 'GMT Standard Time', 'dd/MM/yyyy HH:mm')` |
| Add days | `addDays(utcNow(), 7, 'yyyy-MM-dd')` |
| OData date filter (last 24h) | `modifiedon ge @{addHours(utcNow(), -24)}` (text box with inline expression) |
| Escape a quote in OData | `replace(variables('varName'), '''', '''''')` |
| First row of List rows | `first(outputs('List_rows')?['body/value'])` |
| Row count | `length(outputs('List_rows')?['body/value'])` |
| Join an array to text | `join(body('Select_emails'), ';')` |
| Lookup bind in Add/Update row | `concat('/cu_assets(', triggerOutputs()?['body/_cu_assetid_value'], ')')` |
| Formatted currency | `formatNumber(float(coalesce(triggerOutputs()?['body/cu_estimatedcost'], 0)), 'C2', 'en-GB')` |
| Choice label from trigger | `triggerOutputs()?['body/_cu_status_label']` |
| New GUID | `guid()` |
| Status of another action | `actions('Get_Asset_row')?['status']` |
