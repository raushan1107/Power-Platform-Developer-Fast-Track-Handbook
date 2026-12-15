// =====================================================================================
// AWOM Field Inspector · screens, galleries and Patch patterns
// Control names match code/testing/testPlan.fx.yaml (scrHome, galAssets, btnInspect,
// scrInspection, drpResult, txtReading, txtNotes, btnSaveInspection, btnRaiseWorkOrder,
// scrWorkOrder, txtWoTitle, btnSubmitWorkOrder, lblWoStatus, lblEstimatedCost, txtSearch).
// Inputs are classic Text input controls (.Text). With modern Text input use .Value instead.
// =====================================================================================


// ##################################### scrHome #######################################

// === scrHome.OnVisible ===============================================================
// Small reference lists only. Concurrent() runs the two independent loads in parallel.
// The asset gallery reads Dataverse directly (delegable) - never ClearCollect 60,000 assets.
Concurrent(
    ClearCollect(colLocations, Locations),
    ClearCollect(
        colMyDraftWOs,
        Filter('Work Orders',
            'WO Status' = 'WO Status (Work Orders)'.Draft,
            'Created By'.User = nfMe.User)
    )
)

// === galAssets.Items =================================================================
// Delegable to Dataverse: choice <>, StartsWith, Sort on a column. Security roles already
// trim the rows to the technician's region (owner team / business unit) - no region filter needed.
Sort(
    Filter(
        Assets,
        'Asset Status' <> 'Asset Status (Assets)'.Retired,
        IsBlank(txtSearch.Text)
            || StartsWith('Asset Number', txtSearch.Text)
            || StartsWith(Name, txtSearch.Text)
    ),
    'Last Inspection Date',
    SortOrder.Ascending
)

// === galAssets template · lblAssetName.Text ===========================================
ThisItem.Name

// === galAssets template · lblAssetMeta.Text ===========================================
ThisItem.'Asset Number' & " · " & ThisItem.Location.Name & " · " & fxLastInspectedText(ThisItem.'Last Inspection Date')

// === galAssets template · lblAssetStatus.Text / .Color ===============================
// Inside a gallery use a plain label + UDF (light for many rows); use cmpStatusChip on detail screens.
Text(ThisItem.'Asset Status')
// (Color)
Switch(Text(ThisItem.'Asset Status'), "Operational", nfTheme.Ok, "Degraded", nfTheme.Warning, "Out of Service", nfTheme.Danger, nfTheme.Muted)

// === galAssets template · btnInspect.OnSelect ========================================
Navigate(scrInspection, ScreenTransition.Cover, { locAsset: ThisItem })

// === galAssets template · btnInspect.AccessibleLabel ==================================
"Inspect " & ThisItem.Name


// ################################## scrInspection ####################################

// === scrInspection.OnVisible =========================================================
// Supports the deep link from App.StartScreen (?assetid=<GUID>) and resets the form.
If(
    IsBlank(locAsset) && !IsBlank(Param("assetid")),
    UpdateContext({ locAsset: LookUp(Assets, Asset = GUID(Param("assetid"))) })
);
Set(gblLastInspection, Blank());
Reset(drpResult); Reset(txtReading); Reset(txtNotes)

// === drpResult.Items =================================================================
Choices('Result (Inspections)')

// === txtReading.Format ===============================================================
TextFormat.Number

// === btnRaiseWorkOrder.Visible =======================================================
// R-07: only for Major Issue or Fail (UDF from App.Formulas - one definition, many uses)
fxResultNeedsWO(Text(drpResult.Selected.Value))

// === btnRaiseWorkOrder.DisplayMode ===================================================
If(IsBlank(gblLastInspection), DisplayMode.Disabled, DisplayMode.Edit)

// === btnSaveInspection.OnSelect ======================================================
// Patch returns the saved record; IfError turns a failure into a message and Blank().
// Works offline when the app uses a Dataverse mobile offline profile: the row is queued and synced.
Set(
    gblLastInspection,
    IfError(
        Patch(
            Inspections,
            Defaults(Inspections),
            {
                Name:              fxInspectionName(locAsset.'Maximo Asset ID', Today()),
                Asset:             locAsset,
                'Inspection Date': Today(),
                Result:            drpResult.Selected.Value,
                Reading:           Value(txtReading.Text),
                Notes:             txtNotes.Text,
                Photo:             imgPhoto.Image
            }
        ),
        Notify("Inspection not saved: " & FirstError.Message, NotificationType.Error);
        Blank()
    )
);
If(!IsBlank(gblLastInspection), Notify("Inspection saved", NotificationType.Success))

// === lblLastInspected.Text (With: name a sub-expression once, use it twice) ===========
With(
    { days: fxDaysSince(locAsset.'Last Inspection Date') },
    If(days > 180, "Overdue: ", "") & fxLastInspectedText(locAsset.'Last Inspection Date')
)

// === btnRaiseWorkOrder.OnSelect ======================================================
Navigate(scrWorkOrder, ScreenTransition.Cover, { locAsset: locAsset, locInspection: gblLastInspection })


// ################################### scrWorkOrder ####################################

// === txtWoTitle.Default ==============================================================
Text(locInspection.Result) & ": " & locAsset.Name

// === drpPriority.Items / drpPriority.Default ==========================================
Choices('Priority (Work Orders)')
// (Default) - Fail suggests High, everything else Medium
If(Text(locInspection.Result) = "Fail", "High", "Medium")

// === btnSubmitWorkOrder.OnSelect =====================================================
// Validation first (Error() raises a typed validation error that IfError handles uniformly).
// Estimated cost is NOT set here: technicians cannot see it (column security "AWOM Cost Visibility").
// Approval Required is NOT set here: the plug-in sets it on the server.
Set(
    gblLastWorkOrder,
    IfError(
        If(
            Len(Trim(txtWoTitle.Text)) < 5,
            Error({ Kind: ErrorKind.Validation, Message: "Give the work order a title of at least 5 characters." }),
            Patch(
                'Work Orders',
                Defaults('Work Orders'),
                {
                    Title:       Trim(txtWoTitle.Text),
                    Asset:       locAsset,
                    Priority:    drpPriority.Selected.Value,
                    'WO Status': 'WO Status (Work Orders)'.Submitted,
                    'Due Date':  dteDue.SelectedDate,
                    Description: txtWoDescription.Text & Char(10) & "Raised from inspection " & locInspection.Name
                }
            )
        ),
        Notify(FirstError.Message, NotificationType.Error);
        Blank()
    )
);
If(
    !IsBlank(gblLastWorkOrder),
    Notify("Work order " & gblLastWorkOrder.'WO Number' & " submitted", NotificationType.Success)
)

// === lblWoStatus.Text ================================================================
Text(gblLastWorkOrder.'WO Status')

// === lblEstimatedCost.Text ===========================================================
// Empty for technicians: column security returns no value for cu_estimatedcost.
If(IsBlank(gblLastWorkOrder.'Estimated Cost'), "", Text(gblLastWorkOrder.'Estimated Cost', "[$-en-US]$#,##0.00"))


// ############################ optional: behaviour UDF ################################
// Behaviour user-defined functions (curly braces, side effects) may still require a preview
// setting in your studio version (Settings > Updates). Put this in App.Formulas only when enabled.
//
// fxLogClientError(source: Text, message: Text): Void = {
//     Patch('Integration Logs', Defaults('Integration Logs'), {
//         Name: "Field Inspector error",
//         Source: "AWOM Field Inspector/" & source,
//         'Correlation ID': gblSessionId,
//         Severity: 'Severity (Integration Logs)'.Error,
//         Message: message
//     })
// };
