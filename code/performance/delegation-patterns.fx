// =====================================================================================
// Contoso Utilities · AWOM Field Inspector
// Delegation patterns: BAD (non-delegable) vs GOOD (delegable) Power Fx
// Used in Module 06 and Demo D9. Paste each formula into the property named in the header.
//
// Data sources assumed:
//   Dataverse tables : Assets (cu_asset), 'Work Orders' (cu_workorder), Inspections (cu_inspection),
//                      Locations (cu_location)
//   SharePoint list  : AssetsList (Demo D9 comparison list: Title, AssetNumber, Status, HealthScore)
// Choice values use the display names from the case study (e.g. 'Status (Work Orders)'.Submitted).
// Tip: set Settings > General > Data row limit = 5 in a COPY of the app to expose truncation.
// =====================================================================================


// -------------------------------------------------------------------------------------
// D9-1  Function applied to a column (Len) — NOT delegable on any source
// Property: galAssets.Items
// -------------------------------------------------------------------------------------
// BAD  (SharePoint and Dataverse): Len() runs locally on the first N rows only
Filter(AssetsList, Len(Title) > 20)

// GOOD (Dataverse): add a formula column 'Name Length' (cu_namelength) = Len(Name) on cu_asset,
//                   then compare the stored/server-side column (delegable)
Filter(Assets, 'Name Length' > 20)


// -------------------------------------------------------------------------------------
// D9-2  Search box — Search() delegates to Dataverse, NOT to SharePoint
// Property: galAssets.Items   (txtSearch.DelayOutput = true)
// -------------------------------------------------------------------------------------
// BAD  (SharePoint): searches only the first 500/2,000 items
Search(AssetsList, txtSearch.Text, Title, AssetNumber)

// GOOD (SharePoint): StartsWith on an INDEXED text column is delegable
Filter(AssetsList, StartsWith(Title, txtSearch.Text) || StartsWith(AssetNumber, txtSearch.Text))

// GOOD (Dataverse): Search is delegable
Search(Assets, txtSearch.Text, Name, 'Asset Number')

// BEST for type-ahead on large Dataverse tables: begins-with uses indexes
Filter(Assets, StartsWith('Asset Number', txtSearch.Text) || StartsWith(Name, txtSearch.Text))


// -------------------------------------------------------------------------------------
// D9-3  Date parts on a column — rewrite as a range
// Property: galWorkOrders.Items
// -------------------------------------------------------------------------------------
// BAD: Year() applied to the column
Filter('Work Orders', Year('Due Date') = Year(Today()))

// GOOD: row-independent boundaries, column compared to constants
With(
    { yStart: Date(Year(Today()), 1, 1), yEnd: Date(Year(Today()) + 1, 1, 1) },
    Filter('Work Orders', 'Due Date' >= yStart && 'Due Date' < yEnd)
)


// -------------------------------------------------------------------------------------
// D9-4  Collection used as a cache of a transactional table
// Property: App.OnStart  /  galMyWorkOrders.Items
// -------------------------------------------------------------------------------------
// BAD: ClearCollect stops at the data row limit; filter then runs on a partial copy
ClearCollect(colWO, 'Work Orders');
Filter(colWO, Owner.'Primary Email' = User().Email)

// GOOD: query the table directly with a delegable predicate
Filter(
    'Work Orders',
    Owner.'Primary Email' = User().Email,
    Status <> 'Status (Work Orders)'.Completed,
    Status <> 'Status (Work Orders)'.Cancelled
)


// -------------------------------------------------------------------------------------
// D9-5  Membership test against a local collection
// Property: galWorkOrders.Items
// -------------------------------------------------------------------------------------
// RISKY: 'in' against a local collection is not delegable on most sources
Filter('Work Orders', Asset.'Asset Number' in colMyAssets.'Asset Number')

// GOOD: navigate the 1:N relationship (Asset -> Work Orders) from the selected parent
galAssets.Selected.'Work Orders'

// GOOD: filter on the lookup chain instead of a list of IDs
Filter('Work Orders', Asset.Location.Location = drpLocation.Selected.Location)


// -------------------------------------------------------------------------------------
// D9-6  N+1 lookups inside a gallery template
// Property: lblAssetName.Text inside galWorkOrders
// -------------------------------------------------------------------------------------
// BAD: one request per visible row
LookUp(Assets, Asset = ThisItem.Asset.Asset).Name

// GOOD: relationship navigation, expanded in the gallery's own query
ThisItem.Asset.Name


// -------------------------------------------------------------------------------------
// D9-7  Use a Dataverse view as a delegable filter
// Property: galOpenHighPriority.Items
// -------------------------------------------------------------------------------------
// The whole view definition (including conditions you cannot express delegably) runs server-side
Filter('Work Orders', 'Work Orders (Views)'.'Active Work Orders')


// -------------------------------------------------------------------------------------
// D9-8  Reference data: small, shaped, loaded in parallel
// Property: App.Formulas (named formulas)  /  App.OnStart
// -------------------------------------------------------------------------------------
// App.Formulas
nfLocationsNorth = ShowColumns(
    Filter(Locations, Region = 'Region (Locations)'.North),
    Location, Name, Region
);

// App.OnStart (only what must be state; everything else as named formulas)
Concurrent(
    ClearCollect(colAssetTypes, Choices('Asset Type (Assets)')),
    ClearCollect(colPriorities, Choices('Priority (Work Orders)'))
)


// -------------------------------------------------------------------------------------
// D9-9  Aggregates
// Property: lblOpenCount.Text
// -------------------------------------------------------------------------------------
// Dataverse: CountRows over a delegable Filter is delegated
CountRows(Filter('Work Orders', Status = 'Status (Work Orders)'.Submitted))

// SharePoint: NOT delegable — counts only the downloaded rows. Maintain a counter list via a flow,
// or move the data to Dataverse.
CountRows(Filter(AssetsList, Status.Value = "Out of Service"))
