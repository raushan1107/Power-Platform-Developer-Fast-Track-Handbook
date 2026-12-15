using System;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using Moq;
using Xunit;

namespace Contoso.AWOM.Plugins.Tests
{
    /// <summary>
    /// The same "retired asset" rule tested with a hand-mocked IServiceProvider and IOrganizationService (Moq).
    /// No third-party Dataverse fake is needed, which is useful when licensing rules out FakeXrmEasy v2+.
    /// The trade-off: you must stub every service call the plug-in makes, so tests are more brittle.
    /// </summary>
    public class WorkOrderValidationMoqTests
    {
        private const int AssetStatusRetired = 415200003;

        [Fact]
        public void Create_On_Retired_Asset_Throws()
        {
            var assetId = Guid.NewGuid();
            var target = new Entity("cu_workorder")
            {
                ["cu_title"] = "Replace seal",
                ["cu_assetid"] = new EntityReference("cu_asset", assetId),
                ["cu_estimatedcost"] = new Money(1200m)
            };

            // --- Plug-in execution context (what Dataverse passes in) ---
            var pluginContext = new Mock<IPluginExecutionContext>();
            pluginContext.SetupGet(c => c.MessageName).Returns("Create");
            pluginContext.SetupGet(c => c.Stage).Returns(20);
            pluginContext.SetupGet(c => c.PrimaryEntityName).Returns("cu_workorder");
            pluginContext.SetupGet(c => c.UserId).Returns(Guid.NewGuid());
            pluginContext.SetupGet(c => c.Depth).Returns(1);
            pluginContext.SetupGet(c => c.InputParameters).Returns(new ParameterCollection { { "Target", target } });
            pluginContext.SetupGet(c => c.PreEntityImages).Returns(new EntityImageCollection());
            pluginContext.SetupGet(c => c.PostEntityImages).Returns(new EntityImageCollection());

            // --- Organization service: return a Retired asset for any Retrieve of cu_asset ---
            var service = new Mock<IOrganizationService>();
            service
                .Setup(s => s.Retrieve("cu_asset", assetId, It.IsAny<ColumnSet>()))
                .Returns(new Entity("cu_asset", assetId) { ["cu_status"] = new OptionSetValue(AssetStatusRetired) });
            // Environment variable lookups return nothing, so the plug-in falls back to its default threshold.
            service
                .Setup(s => s.RetrieveMultiple(It.IsAny<QueryBase>()))
                .Returns(new EntityCollection());

            var factory = new Mock<IOrganizationServiceFactory>();
            factory.Setup(f => f.CreateOrganizationService(It.IsAny<Guid?>())).Returns(service.Object);

            var tracing = new Mock<ITracingService>();

            var serviceProvider = new Mock<IServiceProvider>();
            serviceProvider.Setup(p => p.GetService(typeof(IPluginExecutionContext))).Returns(pluginContext.Object);
            serviceProvider.Setup(p => p.GetService(typeof(IOrganizationServiceFactory))).Returns(factory.Object);
            serviceProvider.Setup(p => p.GetService(typeof(ITracingService))).Returns(tracing.Object);

            // --- Act / Assert ---
            var plugin = new WorkOrderValidation();
            Assert.Throws<InvalidPluginExecutionException>(() => plugin.Execute(serviceProvider.Object));

            // The plug-in must look the asset up exactly once (no N+1 or ColumnSet(true) surprises).
            service.Verify(s => s.Retrieve("cu_asset", assetId, It.IsAny<ColumnSet>()), Times.Once);
        }
    }
}
