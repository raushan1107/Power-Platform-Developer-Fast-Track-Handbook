# AWOM security design (role matrix)

Solution: `ContosoAWOM_Core` (security roles and column security profiles are solution-aware; add them to the Core solution).

## Business units and teams

| Business unit | Parent | Owner team | Linked Entra ID group | Team roles |
|---|---|---|---|---|
| Contoso Utilities | (root) | AWOM Admins | `sg-awom-admins` | AWOM Administrator |
| North Region | Contoso Utilities | AWOM North | `sg-awom-north` | AWOM Field Technician |
| South Region | Contoso Utilities | AWOM South | `sg-awom-south` | AWOM Field Technician |
| Contoso Utilities | (root) | AWOM Planners | `sg-awom-planners` | AWOM Planner |
| Contoso Utilities | (root) | AWOM Approvers | `sg-awom-approvers` | AWOM Approver |

Teams are **Microsoft Entra ID group teams** of type *Owner* (Settings > Users + permissions > Teams > Create team > Team type = Microsoft Entra ID Security Group, Membership type = Members and guests). Membership is synchronised when the user signs in, so joiners/movers/leavers are managed in Entra ID, not in Dataverse.

Assets (`cu_asset`) are owned by the regional owner team, so `Business Unit` read on the Field Technician role gives Priya (North) the North assets only.

## Access level legend

| Level | Old name | Means |
|---|---|---|
| None | | No access |
| User | Basic | Records the user owns, records shared with the user, records owned by teams the user belongs to (see note) |
| Business Unit | Local | All records owned in the user's / team's business unit |
| Parent: Child Business Units | Deep | The business unit and every child business unit below it |
| Organization | Global | Every record in the environment |

Note: when a role is assigned to a team, the role's *Member's privilege inheritance* setting decides whether members get User-level privileges directly (*Direct User (Basic) access level and Team privileges*) or only through team ownership (*Team privileges only*). For the AWOM Field Technician role, set it to **Direct User (Basic) access level and Team privileges** so a technician can own the work orders and inspections they create.

## Table privileges (summary)

Legend: C = Create, R = Read, W = Write, D = Delete, A = Append, AT = Append To, As = Assign, S = Share.
Levels: U = User, BU = Business Unit, P = Parent: Child Business Units, O = Organization, `-` = None.

| Table | AWOM Field Technician | AWOM Planner | AWOM Approver | AWOM Administrator |
|---|---|---|---|---|
| cu_location | R:O AT:O | R:O A:O AT:O | R:O AT:O | all O |
| cu_asset | R:BU W:BU A:BU AT:BU | C:BU R:P W:BU A:BU AT:P As:BU | R:P AT:P | all O |
| cu_workorder | C:U R:BU W:U A:U AT:U | C:BU R:P W:BU A:BU AT:BU As:BU S:BU | R:P W:P A:P AT:P | all O |
| cu_inspection | C:U R:BU W:U D:U A:U AT:U | R:P AT:BU | R:P | all O |
| cu_integrationlog (org-owned) | C:O | C:O R:O | C:O | C:O R:O W:O D:O |

The full privilege-by-privilege list is in `awom-role-matrix.csv` (import into Excel to review with the business).

## Miscellaneous privileges

Start every AWOM role as a **copy of Basic User** (it already contains the privileges a user needs to open apps, read their own user record, use saved views, and so on). Then:

- Remove privileges the AWOM persona does not need (for example Basic User grants Account/Contact access you may not want).
- Add the `cu_` table privileges above.
- AWOM Administrator: also give *Customization > Environment Variable Definition / Value* read; do not give System Customizer unless the admin also maintains the solution in Dev.

## Column security

| Profile | Column | Read | Create | Update | Assigned to |
|---|---|---|---|---|---|
| AWOM Cost Visibility | `cu_workorder.cu_estimatedcost` | Allowed | Allowed for Planner / Admin | Allowed for Planner / Admin | Teams: AWOM Planners, AWOM Approvers (read only profile variant), AWOM Admins |

Implementation: two profiles are clearer than one when access differs:

- `AWOM Cost Visibility` - Read: Allowed, Create: Allowed, Update: Allowed. Assign to AWOM Planners and AWOM Admins.
- `AWOM Cost Read Only` - Read: Allowed, Create/Update: Not allowed. Assign to AWOM Approvers.

Field technicians get neither, so the cost column shows a lock icon and is empty in the app.

System Administrators always have full access to secured columns.

## Hierarchy security

Not used for AWOM v1. Considered for the Ops Manager (Elena) to see her team's draft work orders; rejected in favour of the Approver role with Parent: Child BU read (see ADR-0007).

## Application users (service principals)

| App user | Entra app registration | Role | Used by |
|---|---|---|---|
| `awom-func-dev` | `app-contoso-awom-func` | AWOM Integration (custom, minimal) | Azure Function writing `cu_integrationlog` and updating `cu_maximowonum` |
| `awom-pipeline` | `app-contoso-awom-pipelines` | System Administrator (target env only) | ALM pipeline / GitHub Actions service connection |

Application users do not consume a user licence and cannot sign in interactively. Give them the least privilege needed.
