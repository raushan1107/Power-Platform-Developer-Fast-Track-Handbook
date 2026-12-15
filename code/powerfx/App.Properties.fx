// =====================================================================================
// AWOM Field Inspector · App object properties (other than Formulas)
// Each block = one property. Paste the formula (lines below the marker) into that property.
// =====================================================================================

// === App.StartScreen ===============================================================
// Deep link: https://apps.powerapps.com/play/e/<env-id>/a/<app-id>?assetid=<cu_assetid GUID>
// StartScreen is declarative: no Navigate() in OnStart, so the app can load screens lazily.
If(
    !IsBlank(Param("assetid")),
    scrInspection,
    scrHome
)

// === App.OnStart ===================================================================
// Intentionally minimal. Theme, user and threshold live in App.Formulas (named formulas).
// Only behaviour that MUST run once at start goes here, and it should be fast.
Set(gblSessionId, Text(GUID()))

// === App.OnError ===================================================================
// Runs for every error that is not handled by IfError / IsError. Replaces the default banner.
// Trace() goes to Monitor and to Application Insights (App > Settings > Instrumentation key /
// connection string). Severity choice and table names: see code/data/README.md.
Trace(
    $"Unhandled error in {FirstError.Source}: {FirstError.Message}",
    TraceSeverity.Error,
    {
        Source:    FirstError.Source,
        Observed:  FirstError.Observed,
        Message:   FirstError.Message,
        SessionId: gblSessionId,
        Screen:    App.ActiveScreen.Name
    }
);
Notify(
    "Something went wrong and has been logged. Reference: " & Left(gblSessionId, 8),
    NotificationType.Error
)

// === App.ConfirmExit ===============================================================
// Warn technicians who close the browser tab with unsaved notes (web player; mobile players ignore it).
!IsBlank(txtNotes.Text) && IsBlank(gblLastInspection)
