// =====================================================================================
// Error-handling patterns for canvas apps (formula-level error management is on by default)
// Each block is independent. Names follow the AWOM conventions.
// =====================================================================================

// === Pattern 1 · IfError with success branch =========================================
// IfError(Value, Fallback, DefaultResult): DefaultResult runs only when Value had no error.
IfError(
    Patch('Work Orders', gblLastWorkOrder, { 'Due Date': dteDue.SelectedDate }),
    Notify("Could not change the due date: " & FirstError.Message, NotificationType.Error),
    Notify("Due date updated", NotificationType.Success)
)

// === Pattern 2 · Keep the saved record, or Blank() on failure ========================
Set(
    gblLastInspection,
    IfError(
        Patch(Inspections, Defaults(Inspections), { Name: "Quick check", Asset: locAsset, Result: 'Result (Inspections)'.Pass }),
        Notify(FirstError.Message, NotificationType.Error);
        Blank()
    )
)

// === Pattern 3 · Validate first with Error() and handle every error in one place ======
IfError(
    If(
        IsBlank(drpResult.Selected),
        Error({ Kind: ErrorKind.Validation, Message: "Choose a result before saving." }),
        Patch(Inspections, Defaults(Inspections), { Name: "Validated", Asset: locAsset, Result: drpResult.Selected.Value })
    ),
    Notify(FirstError.Message, If(FirstError.Kind = ErrorKind.Validation, NotificationType.Warning, NotificationType.Error))
)

// === Pattern 4 · Errors() after a form or Patch on a data source =====================
// Errors(source) returns a table: Record, Column, Message, Error. Show the first message.
If(
    !IsEmpty(Errors('Work Orders')),
    Notify(First(Errors('Work Orders')).Message, NotificationType.Error)
)

// === Pattern 5 · Many rows: report how many failed instead of stopping at the first ===
// ForAll returns a table; IsError() per row turns each failure into a flagged row.
With(
    {
        results: ForAll(
            colMyDraftWOs As wo,
            {
                title: wo.Title,
                ok:    !IsError(Patch('Work Orders', wo, { 'WO Status': 'WO Status (Work Orders)'.Submitted }))
            }
        )
    },
    Notify(
        CountIf(results, ok) & " submitted, " & CountIf(results, !ok) & " failed",
        If(CountIf(results, !ok) > 0, NotificationType.Warning, NotificationType.Success)
    )
)

// === Pattern 6 · IsError / IsBlankOrError for a value, not an action =================
// Shows a dash instead of an error when the reading cannot be parsed.
If(IsBlankOrError(Value(txtReading.Text)), "-", Text(Value(txtReading.Text), "0.00"))

// === Pattern 7 · App.OnError: last line of defence (see App.Properties.fx) ===========
// Trace() + friendly Notify(). Do not swallow errors silently: Trace makes them visible in
// Monitor and Application Insights.
Trace(
    $"Unhandled error in {FirstError.Source}: {FirstError.Message}",
    TraceSeverity.Error,
    { Source: FirstError.Source, Observed: FirstError.Observed }
);
Notify("Something went wrong and has been logged.", NotificationType.Error)

// === Pattern 8 · Write a server-side log row (org-owned table cu_integrationlog) ======
// Use sparingly from the client (e.g. a failed sync); flows and plug-ins write most log rows.
// FirstError is only available inside an IfError fallback or App.OnError, so log from there.
IfError(
    Patch('Work Orders', gblLastWorkOrder, { Description: txtWoDescription.Text }),
    Patch(
        'Integration Logs',
        Defaults('Integration Logs'),
        {
            Name:             "Field Inspector save failure",
            Source:           "AWOM Field Inspector/" & App.ActiveScreen.Name,
            'Correlation ID': gblSessionId,
            Severity:         'Severity (Integration Logs)'.Error,
            Message:          FirstError.Message
        }
    );
    Notify("Save failed and was logged.", NotificationType.Error)
)
