// Contoso Utilities · AWOM · Function App host (func-contoso-awom-dev)
// .NET isolated worker with ASP.NET Core integration.
using Azure.Core;
using Azure.Identity;
using Contoso.AWOM.Functions;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Azure.Functions.Worker.Builder;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

var builder = FunctionsApplication.CreateBuilder(args);

// ASP.NET Core integration: lets functions use HttpRequest / IActionResult, like a Web API controller.
builder.ConfigureFunctionsWebApplication();

// Application Insights for the worker process (the host has its own telemetry channel).
builder.Services
    .AddApplicationInsightsTelemetryWorkerService()
    .ConfigureFunctionsApplicationInsights();

// By default the App Insights logger provider only keeps Warning and above from the worker.
// Remove that rule so our Information-level business logs reach App Insights.
builder.Logging.Services.Configure<LoggerFilterOptions>(options =>
{
    var defaultRule = options.Rules.FirstOrDefault(rule =>
        rule.ProviderName == "Microsoft.Extensions.Logging.ApplicationInsights.ApplicationInsightsLoggerProvider");
    if (defaultRule is not null)
    {
        options.Rules.Remove(defaultRule);
    }
});

// Domain services
builder.Services.AddSingleton<IAssetRiskCalculator, AssetRiskCalculator>();

// One credential for every Azure / Dataverse call. In Azure it resolves to the Function App's
// managed identity; on a developer machine it falls back to Azure CLI / Visual Studio sign-in.
builder.Services.AddSingleton<TokenCredential>(_ => new DefaultAzureCredential());

// Typed configuration of outbound HTTP clients (IHttpClientFactory handles socket reuse).
builder.Services.AddHttpClient(MaximoClient.HttpClientName, (sp, client) =>
{
    var config = sp.GetRequiredService<IConfiguration>();
    var baseUrl = config["MaximoBaseUrl"]
        ?? throw new InvalidOperationException("App setting 'MaximoBaseUrl' is missing.");
    client.BaseAddress = new Uri(baseUrl.TrimEnd('/') + "/");
    client.Timeout = TimeSpan.FromSeconds(30);

    // The simulated Maximo endpoint is protected by a function key. A real Maximo
    // (MAS Manage) API would use its own apikey header or OAuth instead.
    var apiKey = config["MaximoApiKey"];
    if (!string.IsNullOrWhiteSpace(apiKey))
    {
        client.DefaultRequestHeaders.Add("x-functions-key", apiKey);
    }
});
builder.Services.AddSingleton<MaximoClient>();

builder.Services.AddHttpClient(DataverseWriteBack.HttpClientName, client =>
{
    client.Timeout = TimeSpan.FromSeconds(30);
});
builder.Services.AddSingleton<DataverseWriteBack>();

builder.Build().Run();
