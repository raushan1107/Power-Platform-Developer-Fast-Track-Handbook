// Contoso Utilities · AWOM · write the Maximo WONUM back to the Dataverse work order.
//
// Uses the Dataverse Web API with the Function App's managed identity:
//   1. Enable a system-assigned identity on func-contoso-awom-dev.
//   2. In Power Platform admin center -> environment -> Settings -> Users + permissions ->
//      Application users -> New app user: pick the managed identity's application (client) ID,
//      business unit "Contoso Utilities", security role with Write on cu_workorder.
//   3. Set app setting DataverseUrl = https://<org>.crm.dynamics.com
// If DataverseUrl is empty the write-back is skipped (the demo still works without it).
//
// No loop: the service endpoint step is filtered on cu_status, and this update only
// touches cu_maximowonum, so it does not raise another Service Bus message.
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Azure.Core;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;

namespace Contoso.AWOM.Functions;

public sealed class DataverseWriteBack(
    IHttpClientFactory httpClientFactory,
    TokenCredential credential,
    IConfiguration config,
    ILogger<DataverseWriteBack> logger)
{
    public const string HttpClientName = "dataverse";

    public bool IsEnabled => !string.IsNullOrWhiteSpace(config["DataverseUrl"]);

    public async Task SetMaximoWoNumAsync(Guid workOrderId, string maximoWoNum, Guid correlationId, CancellationToken ct)
    {
        string baseUrl = config["DataverseUrl"]!.TrimEnd('/');

        AccessToken token = await credential.GetTokenAsync(
            new TokenRequestContext([$"{baseUrl}/.default"]), ct);

        using var request = new HttpRequestMessage(HttpMethod.Patch,
            $"{baseUrl}/api/data/v9.2/cu_workorders({workOrderId})");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token.Token);
        request.Headers.Add("OData-MaxVersion", "4.0");
        request.Headers.Add("OData-Version", "4.0");
        request.Headers.Add("If-Match", "*");                       // update only; never upsert-create
        request.Headers.Add("x-ms-correlation-request-id", correlationId.ToString());
        request.Content = JsonContent.Create(new Dictionary<string, object?>
        {
            ["cu_maximowonum"] = maximoWoNum
        });

        HttpClient client = httpClientFactory.CreateClient(HttpClientName);
        using HttpResponseMessage response = await client.SendAsync(request, ct);

        if (!response.IsSuccessStatusCode)
        {
            string body = await response.Content.ReadAsStringAsync(ct);
            logger.LogError("Dataverse write-back failed for {WorkOrderId}: {Status} {Body}",
                workOrderId, (int)response.StatusCode, body);
            response.EnsureSuccessStatusCode();                    // throws -> message is retried
        }

        logger.LogInformation("Wrote {Wonum} back to cu_workorder {WorkOrderId}", maximoWoNum, workOrderId);
    }
}
