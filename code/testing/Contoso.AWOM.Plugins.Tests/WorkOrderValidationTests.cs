using System;
using FakeXrmEasy.Abstractions;
using FakeXrmEasy.Abstractions.Enums;
using FakeXrmEasy.Middleware;
using FakeXrmEasy.Middleware.Crud;
using FakeXrmEasy.Plugins;
using Microsoft.Xrm.Sdk;
using Xunit;

namespace Contoso.AWOM.Plugins.Tests
{
    /// <summary>
    /// Unit tests for Contoso.AWOM.Plugins.WorkOrderValidation using FakeXrmEasy (v2/v3 middleware API).
    /// FakeXrmEasy gives the plug-in an in-memory IOrganizationService, so Retrieve/RetrieveMultiple
    /// calls made by the plug-in hit seeded test data instead of a real Dataverse environment.
    ///
    /// Behaviour under test (from the case study):
    ///   1. A work order cannot be created or re-pointed to an asset whose cu_status = Retired.
    ///   2. cu_approvalrequired = true when cu_estimatedcost > cu_ApprovalThreshold (default 5000).
    /// </summary>
    public class WorkOrderValidationTests
    {
        // Choice values use the publisher prefix 41,520 (option values 415,200,000 onward).
        // Keep these in sync with the cu_asset.cu_status choice in ContosoAWOM_Core.
        private const int AssetStatusOperational = 415200000;
        private const int AssetStatusRetired = 415200003;

        // PreOperation stage number in the Dataverse event pipeline.
        private const int PreOperationStage = 20;

        private readonly IXrmFakedContext _context;

        public WorkOrderValidationTests()
        {
            _context = MiddlewareBuilder
                .New()
                .AddCrud()
                .UseCrud()
                .SetLicense(FakeXrmEasyLicense.NonCommercial)
                .Build();
        }

        private static Entity NewAsset(int status)
        {
            return new Entity("cu_asset", Guid.NewGuid())
            {
                ["cu_name"] = "Pump P-104",
                ["cu_status"] = new OptionSetValue(status)
            };
        }

        private XrmFakedPluginExecutionContext CreateContext(Entity target, string message = "Create")
        {
            var ctx = _context.GetDefaultPluginContext();
            ctx.MessageName = message;
            ctx.Stage = PreOperationStage;
            ctx.PrimaryEntityName = "cu_workorder";
            ctx.InputParameters = new ParameterCollection { { "Target", target } };
            return ctx;
        }

        [Fact]
        public void Create_On_Retired_Asset_Is_Blocked()
        {
            var asset = NewAsset(AssetStatusRetired);
            _context.Initialize(new[] { asset });

            var workOrder = new Entity("cu_workorder")
            {
                ["cu_title"] = "Replace seal",
                ["cu_assetid"] = asset.ToEntityReference(),
                ["cu_estimatedcost"] = new Money(1200m)
            };

            var ex = Assert.Throws<InvalidPluginExecutionException>(
                () => _context.ExecutePluginWith<WorkOrderValidation>(CreateContext(workOrder)));

            Assert.Contains("Retired", ex.Message, StringComparison.OrdinalIgnoreCase);
        }

        [Fact]
        public void Cost_Above_Default_Threshold_Sets_Approval_Required()
        {
            var asset = NewAsset(AssetStatusOperational);
            _context.Initialize(new[] { asset });

            var workOrder = new Entity("cu_workorder")
            {
                ["cu_title"] = "Replace transformer bushing",
                ["cu_assetid"] = asset.ToEntityReference(),
                ["cu_estimatedcost"] = new Money(7500m)
            };

            _context.ExecutePluginWith<WorkOrderValidation>(CreateContext(workOrder));

            // PreOperation: the plug-in changes the Target in memory; Dataverse then saves it.
            Assert.True(workOrder.GetAttributeValue<bool>("cu_approvalrequired"));
        }

        [Fact]
        public void Cost_Below_Default_Threshold_Does_Not_Require_Approval()
        {
            var asset = NewAsset(AssetStatusOperational);
            _context.Initialize(new[] { asset });

            var workOrder = new Entity("cu_workorder")
            {
                ["cu_title"] = "Tighten valve gland",
                ["cu_assetid"] = asset.ToEntityReference(),
                ["cu_estimatedcost"] = new Money(800m)
            };

            _context.ExecutePluginWith<WorkOrderValidation>(CreateContext(workOrder));

            Assert.False(workOrder.GetAttributeValue<bool>("cu_approvalrequired"));
        }

        [Fact]
        public void Threshold_Is_Read_From_Environment_Variable()
        {
            // Seed the environment variable definition with a higher default (10,000).
            // Assumes the plug-in reads cu_ApprovalThreshold from environmentvariabledefinition /
            // environmentvariablevalue (see README). 7,500 is then below the threshold.
            var asset = NewAsset(AssetStatusOperational);
            var definition = new Entity("environmentvariabledefinition", Guid.NewGuid())
            {
                ["schemaname"] = "cu_ApprovalThreshold",
                ["defaultvalue"] = "10000"
            };
            _context.Initialize(new[] { asset, definition });

            var workOrder = new Entity("cu_workorder")
            {
                ["cu_title"] = "Replace meter",
                ["cu_assetid"] = asset.ToEntityReference(),
                ["cu_estimatedcost"] = new Money(7500m)
            };

            _context.ExecutePluginWith<WorkOrderValidation>(CreateContext(workOrder));

            Assert.False(workOrder.GetAttributeValue<bool>("cu_approvalrequired"));
        }
    }
}
