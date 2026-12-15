# code/plugin — Contoso.AWOM.Plugins.WorkOrderValidation (Demo D5, Module 04)

A classic C# Dataverse plug-in that enforces two AWOM rules on the server, for every channel (apps, flows, Web API, imports, Maximo sync):

- **R1** A work order cannot reference an asset whose `cu_status` is *Retired* (throws `InvalidPluginExecutionException`).
- **R2** `cu_approvalrequired` is set to `true` when `cu_estimatedcost` is greater than environment variable `cu_ApprovalThreshold` (current value → default value → coded fallback 5000).

| File | Purpose |
|---|---|
| `WorkOrderValidation.cs` | The plug-in. Derives from `PluginBase`. |
| `PluginBase.cs` | Same shape as the base class `pac plugin init` generates (`ILocalPluginContext`, `ExecuteDataversePlugin`). Keep the generated one or this one, not both. |
| `Contoso.AWOM.Plugins.csproj` | SDK-style project targeting `net462`, signed. Equivalent to the generated project. |
| `lowcode-alternative.powerfx` | The same rules as a Dataverse low-code (Power Fx) automated plug-in, for comparison. |

## Prerequisites

- Windows with the .NET SDK (6 or later) **and** the .NET Framework 4.6.2 targeting pack (or let the `Microsoft.NETFramework.ReferenceAssemblies` package supply it).
- Power Platform CLI (`pac`), either the standalone MSI, the .NET tool (`dotnet tool install --global Microsoft.PowerApps.CLI.Tool`) or the Power Platform Tools VS Code extension.
- System Customizer or System Administrator in `Contoso-AWOM-Dev`.
- Tables `cu_workorder` and `cu_asset` and env var `cu_ApprovalThreshold` (decimal, default 5000) from Demo D2.

## 1 · Create the project

```powershell
mkdir Contoso.AWOM.Plugins
cd Contoso.AWOM.Plugins
pac plugin init            # generates .csproj, PluginBase.cs, Plugin1.cs and a strong-name key
# copy WorkOrderValidation.cs from this folder into the project
Remove-Item Plugin1.cs
```

If you use the `Contoso.AWOM.Plugins.csproj` from this folder instead, create the key yourself (`sn -k ContosoAWOMPlugins.snk`) or set `<AssemblyOriginatorKeyFile>` to the key `pac plugin init` produced.

`pac plugin init --skip-signing` creates an unsigned project for a **plug-in package** (NuGet package that can include dependent assemblies). This demo uses the classic signed assembly.

## 2 · Build

```powershell
dotnet build -c Release
# output: bin\Release\net462\Contoso.AWOM.Plugins.dll
```

## 3 · Register (Plug-in Registration Tool)

```powershell
pac auth create --environment https://contoso-awom-dev.crm.dynamics.com   # once
pac tool prt                                                              # downloads + launches PRT
```

In PRT: **Create New Connection** → Office 365 → sign in → pick `Contoso-AWOM-Dev`.

1. **Register → Register New Assembly** → browse to the DLL → Isolation mode **Sandbox** → Location **Database** → *Register Selected Plugins*.
2. Right-click `Contoso.AWOM.Plugins.WorkOrderValidation` → **Register New Step**:

| Field | Step 1 | Step 2 |
|---|---|---|
| Message | Create | Update |
| Primary Entity | cu_workorder | cu_workorder |
| Filtering Attributes | (n/a for Create) | `cu_assetid`, `cu_estimatedcost` |
| Event Pipeline Stage | PreOperation | PreOperation |
| Execution Mode | Synchronous | Synchronous |
| Run in User's Context | Calling User | Calling User |
| Deployment | Server | Server |

3. Select the Update step → **Register New Image** → Pre Image, Name `PreImage`, Entity Alias `PreImage`, Parameters `cu_assetid`, `cu_estimatedcost`.

## 4 · Update after code changes

```powershell
dotnet build -c Release
pac plugin push --pluginId <plug-in assembly id shown in PRT properties>
```

Or in PRT: select the assembly → **Update**. Keep the assembly version's major.minor unchanged for in-place updates; a change in major or minor version registers as a new assembly side by side.

## 5 · Debug

- **Plug-in Trace Log**: enable *All* (classic: Advanced settings → Settings → Administration → System Settings → Customization tab → *Enable logging to plug-in trace log*). View rows in the *Plug-in Trace Log* table or in PRT → **Plug-in Trace Viewer**. Turn it back to *Exception* when done.
- **Plug-in Profiler**: PRT → **Install Profiler** → select a step → **Start Profiling** → *Persist to Entity* → reproduce the save → **Debug** (Replay Plug-in Execution) with Visual Studio attached to the PRT process (`PluginRegistration.exe`) and the matching PDB. Stop profiling and uninstall the profiler afterwards.

## 6 · Add to a solution

make.powerapps.com → Solutions → `ContosoAWOM` (or `ContosoAWOM_Integration`) → **Add existing → More → Developer → Plug-in assembly** → select `Contoso.AWOM.Plugins`. Then **Add existing → More → Developer → Plug-in step** and add both steps. Adding the assembly does not add its steps.

## Security note

The plug-in reads `environmentvariabledefinition` / `environmentvariablevalue` as the calling user. If the query fails (for example a user without read access), the plug-in uses the coded fallback of 5000 and writes a trace line. If you need the exact configured value for every user, run the step as a dedicated application user or give AWOM roles read access to environment variables (Basic User already includes it at time of writing; verify in your security roles).
