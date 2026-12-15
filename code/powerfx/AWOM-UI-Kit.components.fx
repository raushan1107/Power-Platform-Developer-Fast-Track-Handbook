// =====================================================================================
// AWOM UI Kit (canvas component library) · component definitions
// Create: make.powerapps.com > Solutions > ContosoAWOM > New > App > Canvas app > Component library
//         (or Apps > Component libraries > + New component library), name "AWOM UI Kit".
// For each component: create the custom properties listed in the table comment, then paste each
// formula into the property named in the "=== control.Property ===" marker.
// Event (behaviour) and function properties need "Enhanced component properties" turned on in
// Settings > Updates if your studio version still lists it there.
// =====================================================================================


// #####################################################################################
// cmpHeader  · width 640, height 72 (phone layout). Root: horizontal container cntHeader.
//
// Custom property  | Kind          | Data type | Default
// -----------------|---------------|-----------|------------------------------------------
// Title            | Input         | Text      | "AWOM"
// Subtitle         | Input         | Text      | ""
// ShowBack         | Input         | Boolean   | false
// IsOnline         | Input         | Boolean   | true
// Theme            | Input         | Record    | (see cmpHeader.Theme default below)
// OnBack           | Event         | (none)    | false        (behaviour property, raised by icoBack)
// ContentTop       | Output        | Number    | (formula below) - Y where screen content should start
// #####################################################################################

// === cmpHeader.Theme (default value; defines the record schema) =====================
{
    Primary:   ColorValue("#5B2A86"),
    OnPrimary: Color.White,
    Ink:       ColorValue("#1F1B24"),
    Muted:     ColorValue("#6B6475"),
    Ok:        ColorValue("#0F7B6C"),
    Info:      ColorValue("#2563EB"),
    Warning:   ColorValue("#B54708"),
    Danger:    ColorValue("#B42318"),
    Neutral:   ColorValue("#667085")
}

// === cmpHeader.Height ================================================================
If(cmpHeader.IsOnline, 72, 100)

// === cmpHeader.ContentTop (Output) ===================================================
cmpHeader.Height + 8

// === cntHeader.Fill ==================================================================
cmpHeader.Theme.Primary

// === cntHeader.Width =================================================================
Parent.Width

// === icoBack.Visible =================================================================
cmpHeader.ShowBack

// === icoBack.OnSelect ================================================================
cmpHeader.OnBack()

// === icoBack.Color ===================================================================
cmpHeader.Theme.OnPrimary

// === icoBack.AccessibleLabel =========================================================
"Back"

// === icoBack.TabIndex ================================================================
If(cmpHeader.ShowBack, 0, -1)

// === lblTitle.Text ===================================================================
cmpHeader.Title

// === lblTitle.Color ==================================================================
cmpHeader.Theme.OnPrimary

// === lblTitle.Role (classic label: heading level for screen readers) ================
TextRole.Heading1

// === lblSubtitle.Text ================================================================
cmpHeader.Subtitle

// === lblSubtitle.Visible =============================================================
!IsBlank(cmpHeader.Subtitle)

// === lblOffline.Visible ==============================================================
!cmpHeader.IsOnline

// === lblOffline.Text =================================================================
"Offline · changes are saved on this device and sync when you reconnect"

// === lblOffline.Fill =================================================================
cmpHeader.Theme.Warning

// === lblOffline.Live (announce to screen readers when it appears) ===================
Live.Polite


// #####################################################################################
// cmpStatusChip · height 28. Single label lblChip.
//
// Custom property  | Kind   | Data type | Default
// -----------------|--------|-----------|----------------------------------------------
// Status           | Input  | Text      | "Draft"
// Kind             | Input  | Text      | "WO"      ("WO" | "Asset" | "Result")
// Theme            | Input  | Record    | same default record as cmpHeader.Theme
// ChipColour       | Output | Color     | (formula below)
// #####################################################################################

// === cmpStatusChip.ChipColour (Output) ===============================================
With(
    { t: cmpStatusChip.Theme, s: cmpStatusChip.Status },
    Switch(
        cmpStatusChip.Kind,
        "WO",
            Switch(s,
                "Draft", t.Neutral, "Submitted", t.Info, "Approved", t.Ok, "Scheduled", t.Ok,
                "In Progress", t.Primary, "Completed", t.Ok, "Rejected", t.Danger, "Cancelled", t.Muted,
                t.Neutral),
        "Asset",
            Switch(s,
                "Operational", t.Ok, "Degraded", t.Warning, "Out of Service", t.Danger, "Retired", t.Muted,
                t.Neutral),
        "Result",
            Switch(s,
                "Pass", t.Ok, "Minor Issue", t.Warning, "Major Issue", t.Danger, "Fail", t.Danger,
                t.Neutral),
        t.Neutral
    )
)

// === cmpStatusChip.Width =============================================================
// Grows with the text so the chip never truncates "Out of Service"
Len(cmpStatusChip.Status) * 8 + 28

// === lblChip.Text ====================================================================
cmpStatusChip.Status

// === lblChip.Color ===================================================================
cmpStatusChip.ChipColour

// === lblChip.Fill ====================================================================
ColorFade(cmpStatusChip.ChipColour, 85%)

// === lblChip.BorderColor =============================================================
cmpStatusChip.ChipColour

// === lblChip.Width / lblChip.Height ==================================================
Parent.Width
// (Height)
Parent.Height

// === lblChip.AccessibleLabel =========================================================
// Colour is never the only signal: the text and the accessible label carry the meaning.
cmpStatusChip.Kind & " status: " & cmpStatusChip.Status


// #####################################################################################
// cmpConfirmDialog · full-screen overlay. Use one per screen for destructive actions.
//
// Custom property  | Kind   | Data type | Default
// -----------------|--------|-----------|-----------------------------
// Title            | Input  | Text      | "Are you sure?"
// Message          | Input  | Text      | ""
// ConfirmText      | Input  | Text      | "Confirm"
// Theme            | Input  | Record    | same default as cmpHeader.Theme
// OnConfirm        | Event  | (none)    | false
// OnCancel         | Event  | (none)    | false
// #####################################################################################

// === cmpConfirmDialog.Width / Height =================================================
App.Width
// (Height)
App.Height

// === shpScrim.Fill ===================================================================
RGBA(0, 0, 0, 0.45)

// === lblDialogTitle.Text =============================================================
cmpConfirmDialog.Title

// === lblDialogMessage.Text ===========================================================
cmpConfirmDialog.Message

// === btnConfirm.Text / btnConfirm.OnSelect / btnConfirm.Fill =========================
cmpConfirmDialog.ConfirmText
// (OnSelect)
cmpConfirmDialog.OnConfirm()
// (Fill)
cmpConfirmDialog.Theme.Danger

// === btnCancel.OnSelect ==============================================================
cmpConfirmDialog.OnCancel()


// =====================================================================================
// USING THE COMPONENTS IN "AWOM Field Inspector"
// Insert > Get more components > AWOM UI Kit > select all > Import. They appear under
// Insert > Library components. Instance names follow the cmp prefix + screen purpose.
// =====================================================================================

// === cmpHeaderInspection (on scrInspection) · Title ==================================
"Inspect · " & locAsset.Name

// === cmpHeaderInspection · Subtitle ==================================================
locAsset.'Asset Number' & " · " & locAsset.Location.Name

// === cmpHeaderInspection · ShowBack / IsOnline / Theme ===============================
true
// (IsOnline)
nfIsOnline
// (Theme)
nfTheme

// === cmpHeaderInspection · OnBack ====================================================
Back()

// === cntInspectionBody.Y (content starts under the header, using the output property)
cmpHeaderInspection.ContentTop

// === cmpStatusChipAsset (on scrInspection) · Status / Kind / Theme ===================
Text(locAsset.'Asset Status')
// (Kind)
"Asset"
// (Theme)
nfTheme

// === cmpConfirmDialogCancelWO (on scrWorkOrder) · Visible / OnConfirm / OnCancel =====
locShowCancelDialog
// (OnConfirm)
Patch('Work Orders', gblLastWorkOrder, { 'WO Status': 'WO Status (Work Orders)'.Cancelled });
UpdateContext({ locShowCancelDialog: false });
Notify("Work order cancelled", NotificationType.Information)
// (OnCancel)
UpdateContext({ locShowCancelDialog: false })
