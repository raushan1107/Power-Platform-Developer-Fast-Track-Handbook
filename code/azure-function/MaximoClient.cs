// Contoso Utilities · AWOM · outbound client for (simulated) Maximo.
// Classifies failures so the Service Bus consumer can decide: retry, or dead-letter.
using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.Logging;

namespace Contoso.AWOM.Functions;

public enum MaximoOutcome { Created, Duplicate, Transient, Rejected }

public sealed record MaximoResult(MaximoOutcome Outcome, string? Wonum, string Detail);

public sealed class MaximoClient(IHttpClientFactory httpClientFactory, ILogger<MaximoClient> logger)
{
    public const string HttpClientName = "maximo";

    public async Task<MaximoResult> CreateWorkOrderAsync(MaximoWorkOrderRequest request, CancellationToken ct)
    {
        HttpClient client = httpClientFactory.CreateClient(HttpClientName);
        try
        {
            using HttpResponseMessage response = await client.PostAsJsonAsync("maximo/workorders", request, ct);

            if (response.IsSuccessStatusCode)
            {
                var body = await response.Content.ReadFromJsonAsync<MaximoWorkOrderResponse>(cancellationToken: ct);
                if (body is null)
                {
                    return new MaximoResult(MaximoOutcome.Transient, null, "Empty response body from Maximo.");
                }
                return new MaximoResult(body.Duplicate ? MaximoOutcome.Duplicate : MaximoOutcome.Created, body.Wonum,
                    $"HTTP {(int)response.StatusCode}");
            }

            string detail = $"HTTP {(int)response.StatusCode}: {await response.Content.ReadAsStringAsync(ct)}";

            // 408, 429 and 5xx are worth retrying. Other 4xx mean the message itself is wrong.
            bool transient = response.StatusCode is HttpStatusCode.RequestTimeout or HttpStatusCode.TooManyRequests
                             || (int)response.StatusCode >= 500;
            return new MaximoResult(transient ? MaximoOutcome.Transient : MaximoOutcome.Rejected, null, detail);
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException)
        {
            logger.LogWarning(ex, "Maximo call failed for {WoNumber}", request.WoNumber);
            return new MaximoResult(MaximoOutcome.Transient, null, ex.Message);
        }
    }
}
