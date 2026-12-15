# code/security

Ready-made security and governance design assets for the Contoso Utilities AWOM case study. Used in Module 08 and Demo D12.

| File | What it is | How to use |
|---|---|---|
| `awom-role-matrix.csv` | Privilege-by-privilege matrix for the four AWOM security roles plus column security | Open in Excel. Use it as the build sheet when you create the roles (copy of Basic User) in the Dev environment. |
| `awom-role-matrix.md` | Readable security design: business units, Entra ID group teams, access levels, column security profiles, application users | Paste into the Security section of the Solution Design Document. |
| `dlp-contoso-baseline.json` | Design description of the tenant data policy "Contoso Baseline" and the Prod environment policy | A reviewable, source-controlled description. It is **not** an API payload. Build the policy in the Power Platform admin center using it as the spec. |

## Prerequisites

- Environment `Contoso-AWOM-Dev` with solution `ContosoAWOM_Core` (or the single demo solution `ContosoAWOM`).
- Power Platform administrator (or Dynamics 365 administrator) role in the tenant to create tenant-level data policies.
- System Administrator in the environment to create security roles, teams and column security profiles.
- Entra ID security groups `sg-awom-north`, `sg-awom-south`, `sg-awom-planners`, `sg-awom-approvers`, `sg-awom-admins` (create in entra.microsoft.com > Groups).

## Build order (approx. 25 minutes)

1. Business units: North Region, South Region under the root BU.
2. Security roles in the solution: Solutions > ContosoAWOM_Core > New > Security > Security role (or copy Basic User in Power Platform admin center > Environment > Settings > Users + permissions > Security roles > Basic User > Copy).
3. Entra ID group teams (owner type) linked to the groups above, assign roles to teams.
4. Enable column security on `cu_estimatedcost`, create profiles, assign teams.
5. Data policy "Contoso Baseline" in the admin center.

Always verify connector names and admin center menu labels in your tenant; the admin center UI is updated frequently.
