// =====================================================================================
// AWOM Field Inspector · App.Formulas
// Paste this whole file into: Tree view > App > Formulas (property dropdown "Formulas").
// Contains only named formulas (nf...) and user-defined functions (fx...). No behaviour.
// Table/column display names follow code/data/README.md.
// =====================================================================================

// ---------- Theme: one home for colours (DRY). Field names must match the Theme
// ---------- input property of the AWOM UI Kit components (cmpHeader, cmpStatusChip).
nfTheme = {
    Primary:   ColorValue("#5B2A86"),
    OnPrimary: Color.White,
    Ink:       ColorValue("#1F1B24"),
    Muted:     ColorValue("#6B6475"),
    Ok:        ColorValue("#0F7B6C"),
    Info:      ColorValue("#2563EB"),
    Warning:   ColorValue("#B54708"),
    Danger:    ColorValue("#B42318"),
    Neutral:   ColorValue("#667085")
};

// ---------- Layout tokens (spacing, radius) kept separate from colours
nfLayout = { Gap: 12, Radius: 8, Padding: 16, HeaderHeight: 72 };

// ---------- App metadata
nfAppVersion = "1.4.0";

// ---------- Signed-in user, evaluated on first use and cached (no OnStart needed).
// Users.'Primary Email' is the user's primary email in Dataverse; if your UPN differs from
// the mailbox address, compare 'User Name' with User().Email instead.
nfMe = LookUp(Users, 'Primary Email' = User().Email);
nfMyBusinessUnitName = nfMe.'Business Unit'.Name;

// ---------- Connectivity signal for offline-aware UI (offline banner, disabled buttons)
nfIsOnline = Connection.Connected;

// ---------- Approval threshold: DISPLAY ONLY (shows "approval will be needed" hint).
// The rule itself is enforced server-side by the WorkOrderValidation plug-in (Module 05).
nfApprovalThreshold = Coalesce(
    Value(LookUp('Environment Variable Values',
        'Environment Variable Definition'.'Schema Name' = "cu_ApprovalThreshold").Value),
    Value(LookUp('Environment Variable Definitions',
        'Schema Name' = "cu_ApprovalThreshold").'Default Value'),
    5000
);

// =====================================================================================
// User-defined functions (UDFs). Pure functions: input -> output, no side effects.
// =====================================================================================

// Colour for a work-order priority label ("Emergency", "High", "Medium", "Low")
fxPriorityColour(priority: Text): Color =
    Switch(priority,
        "Emergency", nfTheme.Danger,
        "High",      nfTheme.Warning,
        "Medium",    nfTheme.Info,
        nfTheme.Neutral);

// Colour for a work-order status label
fxWOStatusColour(status: Text): Color =
    Switch(status,
        "Draft",       nfTheme.Neutral,
        "Submitted",   nfTheme.Info,
        "Approved",    nfTheme.Ok,
        "Scheduled",   nfTheme.Ok,
        "In Progress", nfTheme.Primary,
        "Completed",   nfTheme.Ok,
        "Rejected",    nfTheme.Danger,
        "Cancelled",   nfTheme.Muted,
        nfTheme.Neutral);

// Colour for an inspection result label
fxResultColour(result: Text): Color =
    Switch(result,
        "Pass",        nfTheme.Ok,
        "Minor Issue", nfTheme.Warning,
        "Major Issue", nfTheme.Danger,
        "Fail",        nfTheme.Danger,
        nfTheme.Neutral);

// R-07: a work order can be raised only for Major Issue or Fail
fxResultNeedsWO(result: Text): Boolean = result = "Major Issue" || result = "Fail";

// Days since a date; -1 when blank (never inspected)
fxDaysSince(d: Date): Number = If(IsBlank(d), -1, DateDiff(d, Today(), TimeUnit.Days));

// Friendly text for the last-inspection label
fxLastInspectedText(d: Date): Text =
    With({ days: fxDaysSince(d) },
        If(days < 0, "Never inspected",
           days = 0, "Inspected today",
           days = 1, "Inspected yesterday",
           "Inspected " & days & " days ago"));

// Health band from cu_healthscore (0-100)
fxHealthBand(score: Number): Text = If(score >= 80, "Good", score >= 50, "Watch", "Poor");

// UX hint only (server decides): will this cost need approval?
fxNeedsApproval(cost: Number): Boolean = cost > nfApprovalThreshold;

// Inspection name in the same format as the seed data: INS-yyyymmdd-<maximo number>
fxInspectionName(maximoAssetId: Text, d: Date): Text =
    "INS-" & Text(d, "yyyymmdd") & "-" & Mid(maximoAssetId, 4);
