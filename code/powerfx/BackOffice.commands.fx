// =====================================================================================
// AWOM Back Office (model-driven app) · modern commands written in Power Fx
// Where: make.powerapps.com > Solutions > ContosoAWOM > AWOM Back Office > Edit (app designer)
//        > Pages > Work Orders > ... (more) > Edit command bar > choose Main grid or Main form.
// The first Power Fx command creates a command component library for the app
// (it appears in the solution as a component library). Add the 'Work Orders' table to it via
// Data in the command designer before using it in formulas. Publish after every change.
//
// Self.Selected.Item      = the current row (form) or single selected row (grid)
// Self.Selected.AllItems  = all selected rows (grid)
// Security is still enforced by Dataverse: hiding a button is UX, not authorisation.
// =====================================================================================


// ##################### MAIN GRID · "Submit for approval" (icon: Send) ##################

// === Visible =========================================================================
// Show only when one or more rows are selected and every selected row is Draft.
!IsEmpty(Self.Selected.AllItems) &&
IsEmpty(Filter(Self.Selected.AllItems, 'WO Status' <> 'WO Status (Work Orders)'.Draft))

// === OnSelect (Action: Run formula) ==================================================
// Status change to Submitted fires cloud flow "WO | Approval on Submit" (Demo D4) and the
// plug-in WorkOrderValidation (Demo D5) on the server for each row.
ForAll(
    Self.Selected.AllItems,
    Patch('Work Orders', ThisRecord, { 'WO Status': 'WO Status (Work Orders)'.Submitted })
);
Notify(
    CountRows(Self.Selected.AllItems) & " work order(s) submitted for approval",
    NotificationType.Success
)


// ##################### MAIN FORM · "Mark completed" (icon: CheckMark) #################

// === Visible =========================================================================
// Hidden on the create form (no saved row yet) and unless the order is In Progress.
!IsBlank(Self.Selected.Item) &&
Self.Selected.Item.'WO Status' = 'WO Status (Work Orders)'.'In Progress'

// === OnSelect ========================================================================
// Note: Patch writes the saved row. Unsaved edits on the form are not included;
// ask users to save first, or put this behind a form save in a JavaScript command if needed.
Patch(
    'Work Orders',
    Self.Selected.Item,
    {
        'WO Status':    'WO Status (Work Orders)'.Completed,
        'Completed On': Today()
    }
);
Notify("Work order marked as completed. Refresh the form to see the new status.", NotificationType.Success)


// ##################### MAIN GRID · "Open asset" (icon: Package) ######################

// === Visible =========================================================================
CountRows(Self.Selected.AllItems) = 1

// === OnSelect ========================================================================
// Navigate() with a Dataverse record opens that row's main form in the model-driven app.
Navigate(Self.Selected.Item.Asset)


// ##################### MAIN GRID · "Overdue only" quick filter is NOT a command #########
// Use a system view (Active Overdue Work Orders) instead of a command for filtering.
// Commands are for actions; views are for filtering. (KISS)
