// WorkOrderValidation.cs
// Contoso Utilities · AWOM · Demo D5
//
// Registration (Plug-in Registration Tool):
//   Step 1  Message: Create   Primary entity: cu_workorder   Stage: PreOperation (20)   Mode: Synchronous
//   Step 2  Message: Update   Primary entity: cu_workorder   Stage: PreOperation (20)   Mode: Synchronous
//           Filtering attributes: cu_assetid, cu_estimatedcost
//           Pre-image  name/alias "PreImage"  attributes: cu_assetid, cu_estimatedcost
//
// Business rules enforced (server-side, for every channel: apps, flows, API, imports, Maximo sync):
//   R1  A work order cannot reference an asset whose status is Retired.
//   R2  cu_approvalrequired = (cu_estimatedcost > env var cu_ApprovalThreshold, default 5000).

using System;
using System.Globalization;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace Contoso.AWOM.Plugins
{
    /// <summary>
    /// PreOperation validation and defaulting for cu_workorder (Create and Update).
    /// Stateless: every value is read from the execution context or queried per execution.
    /// </summary>
    public class WorkOrderValidation : PluginBase
    {
        // ---- Schema constants (one place to change if the model changes) ----------------
        private const string WorkOrderTable = "cu_workorder";
        private const string AssetTable = "cu_asset";
        private const string PreImageAlias = "PreImage";

        private const string ColAssetId = "cu_assetid";
        private const string ColEstimatedCost = "cu_estimatedcost";
        private const string ColApprovalRequired = "cu_approvalrequired";

        private const string ColAssetStatus = "cu_status";
        private const string ColAssetNumber = "cu_assetnumber";
        private const string ColAssetName = "cu_name";

        // cu_asset.cu_status: Operational 415200000, Degraded 415200001,
        // Out of Service 415200002, Retired 415200003 (publisher prefix 41,520).
        // Verify in make.powerapps.com -> Tables -> Asset -> Columns -> Status.
        private const int AssetStatusRetired = 415200003;

        private const string ThresholdSchemaName = "cu_ApprovalThreshold";
        private const decimal ThresholdFallback = 5000m;

        private const int StagePreOperation = 20;

        // Unsecure / secure configuration are passed by the platform when the step has them.
        // They are stored in read-only fields only; never write to instance fields in Execute.
        private readonly string _unsecureConfiguration;
        private readonly string _secureConfiguration;

        public WorkOrderValidation(string unsecureConfiguration, string secureConfiguration)
            : base(typeof(WorkOrderValidation))
        {
            _unsecureConfiguration = unsecureConfiguration;
            _secureConfiguration = secureConfiguration;
        }

        protected override void ExecuteDataversePlugin(ILocalPluginContext localPluginContext)
        {
            if (localPluginContext == null)
            {
                throw new ArgumentNullException(nameof(localPluginContext));
            }

            var context = localPluginContext.PluginExecutionContext;

            // ---- 1. Guard: are we registered where we expect to be? -----------------------
            if (!string.Equals(context.PrimaryEntityName, WorkOrderTable, StringComparison.OrdinalIgnoreCase)
                || context.Stage != StagePreOperation
                || !(context.MessageName == "Create" || context.MessageName == "Update"))
            {
                localPluginContext.Trace(
                    $"Mis-registered: {context.MessageName}/{context.PrimaryEntityName}/stage {context.Stage}. Exiting.");
                return;
            }

            if (!context.InputParameters.Contains("Target") || !(context.InputParameters["Target"] is Entity target))
            {
                localPluginContext.Trace("No Target entity in InputParameters. Exiting.");
                return;
            }

            // Depth is traced, not used to exit. This step only changes the Target in
            // PreOperation (no extra Update call), so it cannot cause recursion. Exiting on
            // depth would silently skip validation when another plug-in or flow saves a WO.
            localPluginContext.Trace($"Message={context.MessageName} Depth={context.Depth} Mode={context.Mode} Id={target.Id}");

            var isCreate = context.MessageName == "Create";

            Entity preImage = null;
            if (!isCreate && context.PreEntityImages.Contains(PreImageAlias))
            {
                preImage = context.PreEntityImages[PreImageAlias];
            }

            var service = localPluginContext.PluginUserService;

            // ---- 2. R1: block Retired assets ------------------------------------------------
            // Validate on Create, or on Update only when the asset lookup itself changes.
            // An existing WO on an asset that was retired later can still be completed.
            if (isCreate || target.Contains(ColAssetId))
            {
                var assetRef = target.GetAttributeValue<EntityReference>(ColAssetId);
                if (assetRef != null)
                {
                    ValidateAssetIsNotRetired(localPluginContext, service, assetRef);
                }
                else
                {
                    localPluginContext.Trace("No asset on Target (cleared or not supplied). R1 skipped.");
                }
            }

            // ---- 3. R2: approval required when cost > threshold ----------------------------
            // On Update the filtering attributes mean we only run when asset or cost changed,
            // but we still only recalculate when cost is actually in the Target.
            if (isCreate || target.Contains(ColEstimatedCost))
            {
                var cost = GetEffectiveMoney(target, preImage, ColEstimatedCost);
                var threshold = GetApprovalThreshold(localPluginContext, service);
                var approvalRequired = cost.HasValue && cost.Value > threshold;

                // Setting a value on Target in PreOperation becomes part of the same save:
                // no extra Update call, no extra audit entry, no recursion.
                target[ColApprovalRequired] = approvalRequired;

                localPluginContext.Trace(
                    $"R2: cost={(cost.HasValue ? cost.Value.ToString(CultureInfo.InvariantCulture) : "null")} " +
                    $"threshold={threshold.ToString(CultureInfo.InvariantCulture)} -> {ColApprovalRequired}={approvalRequired}");
            }
        }

        /// <summary>R1. Throws InvalidPluginExecutionException if the asset is Retired.</summary>
        private static void ValidateAssetIsNotRetired(
            ILocalPluginContext localPluginContext, IOrganizationService service, EntityReference assetRef)
        {
            // Retrieve only the columns we need. Never use new ColumnSet(true).
            var asset = service.Retrieve(
                AssetTable,
                assetRef.Id,
                new ColumnSet(ColAssetStatus, ColAssetNumber, ColAssetName));

            var status = asset.GetAttributeValue<OptionSetValue>(ColAssetStatus)?.Value;
            localPluginContext.Trace($"R1: asset {assetRef.Id} status={(status.HasValue ? status.Value.ToString(CultureInfo.InvariantCulture) : "null")}");

            if (status == AssetStatusRetired)
            {
                var number = asset.GetAttributeValue<string>(ColAssetNumber) ?? assetRef.Id.ToString();
                var name = asset.GetAttributeValue<string>(ColAssetName) ?? string.Empty;

                // The message is shown to the user in apps and returned to API/flow callers.
                // Make it actionable; do not leak stack traces or internal ids.
                throw new InvalidPluginExecutionException(
                    OperationStatus.Failed,
                    $"Work order cannot be saved: asset {number} ({name}) is Retired. " +
                    "Choose an operational asset, or ask an AWOM Administrator to reinstate the asset.");
            }
        }

        /// <summary>
        /// Returns the value the row will have after this save: Target wins (it holds the
        /// changed columns), otherwise fall back to the pre-image (the stored value).
        /// </summary>
        private static decimal? GetEffectiveMoney(Entity target, Entity preImage, string column)
        {
            if (target.Contains(column))
            {
                return target.GetAttributeValue<Money>(column)?.Value;
            }

            return preImage?.GetAttributeValue<Money>(column)?.Value;
        }

        /// <summary>
        /// Reads env var cu_ApprovalThreshold: current value (environmentvariablevalue) if one
        /// exists, otherwise the definition's default value, otherwise the coded fallback.
        /// One query with an outer join; no static cache (instances are shared across threads).
        /// </summary>
        private static decimal GetApprovalThreshold(ILocalPluginContext localPluginContext, IOrganizationService service)
        {
            var query = new QueryExpression("environmentvariabledefinition")
            {
                ColumnSet = new ColumnSet("schemaname", "defaultvalue"),
                TopCount = 1,
                NoLock = true
            };
            query.Criteria.AddCondition("schemaname", ConditionOperator.Equal, ThresholdSchemaName);

            var valueLink = query.AddLink(
                "environmentvariablevalue",
                "environmentvariabledefinitionid",
                "environmentvariabledefinitionid",
                JoinOperator.LeftOuter);
            valueLink.EntityAlias = "v";
            valueLink.Columns = new ColumnSet("value");

            try
            {
                var results = service.RetrieveMultiple(query);
                if (results.Entities.Count == 0)
                {
                    localPluginContext.Trace($"Env var {ThresholdSchemaName} not found. Using fallback {ThresholdFallback}.");
                    return ThresholdFallback;
                }

                var definition = results.Entities[0];
                var currentValue = definition.GetAttributeValue<AliasedValue>("v.value")?.Value as string;
                var defaultValue = definition.GetAttributeValue<string>("defaultvalue");

                if (TryParseDecimal(currentValue, out var fromValue))
                {
                    localPluginContext.Trace($"Threshold from current value: {fromValue}");
                    return fromValue;
                }

                if (TryParseDecimal(defaultValue, out var fromDefault))
                {
                    localPluginContext.Trace($"Threshold from default value: {fromDefault}");
                    return fromDefault;
                }
            }
            catch (Exception ex)
            {
                // Missing read privilege or a transient fault must not block the save:
                // fall back to the documented default and leave evidence in the trace log.
                localPluginContext.Trace($"Could not read {ThresholdSchemaName}: {ex.Message}. Using fallback.");
            }

            return ThresholdFallback;
        }

        private static bool TryParseDecimal(string text, out decimal value)
        {
            // Env var values are stored as strings using invariant culture ("5000.00").
            return decimal.TryParse(text, NumberStyles.Number, CultureInfo.InvariantCulture, out value);
        }
    }
}
