// Contoso Utilities · AWOM · SIMULATED Maximo work-order API.
// POST /api/maximo/workorders     -> creates (or returns the existing) Maximo work order
// GET  /api/maximo/workorders/{wonum}
//
// This stands in for IBM Maximo / MAS Manage so the course can run without a Maximo tenant.
// Behaviour that matters for the integration pattern is simulated on purpose:
//   * Idempotency: the same DataverseWorkOrderId always returns the same WONUM (200, Duplicate = true).
//   * Transient failure: app setting SimulateMaximoOutage = true (whole "Maximo" down), or a title
//     containing "[FAIL]" (one bad record), returns 503 + Retry-After, to show retries / dead-letter.
//   * Validation failure: missing title or id returns 400 (a non-retryable error).
// State is in memory, so it resets when the Function App restarts. That is fine for a demo.
using System.Collections.Concurrent;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;

namespace Contoso.AWOM.Functions;

public sealed class MaximoWorkOrderFunctions(ILogger<MaximoWorkOrderFunctions> logger, IConfiguration config)
{
    private static readonly ConcurrentDictionary<Guid, MaximoWorkOrderResponse> ByDataverseId = new();
    private static readonly ConcurrentDictionary<string, MaximoWorkOrderResponse> ByWonum = new(StringComparer.OrdinalIgnoreCase);
    private static int _sequence = 1000;

    [Function("CreateMaximoWorkOrder")]
    public async Task<IActionResult> CreateWorkOrder(
        [HttpTrigger(AuthorizationLevel.Function, "post", Route = "maximo/workorders")] HttpRequest req)
    {
        MaximoWorkOrderRequest? body;
        try
        {
            body = await req.ReadFromJsonAsync<MaximoWorkOrderRequest>();
        }
        catch (JsonException ex)
        {
            return new BadRequestObjectResult(new ApiError("InvalidJson", ex.Message));
        }

        if (body is null || body.DataverseWorkOrderId == Guid.Empty || string.IsNullOrWhiteSpace(body.Title))
        {
            return new BadRequestObjectResult(new ApiError(
                "ValidationFailed", "dataverseWorkOrderId and title are required.", body?.CorrelationId));
        }

        bool outage = string.Equals(config["SimulateMaximoOutage"], "true", StringComparison.OrdinalIgnoreCase);
        if (outage || body.Title.Contains("[FAIL]", StringComparison.OrdinalIgnoreCase))
        {
            logger.LogWarning("Simulating Maximo outage for {WoNumber}. CorrelationId {CorrelationId}",
                body.WoNumber, body.CorrelationId);
            req.HttpContext.Response.Headers["Retry-After"] = "30";
            return new ObjectResult(new ApiError(
                "MaximoUnavailable", "Simulated Maximo maintenance window. Retry later.", body.CorrelationId))
            { StatusCode = StatusCodes.Status503ServiceUnavailable };
        }

        // Idempotent create: at-least-once delivery means the same event can arrive twice.
        if (ByDataverseId.TryGetValue(body.DataverseWorkOrderId, out var existing))
        {
            logger.LogInformation("Duplicate request for {DataverseId}; returning {Wonum}",
                body.DataverseWorkOrderId, existing.Wonum);
            return new OkObjectResult(existing with { Duplicate = true });
        }

        var created = new MaximoWorkOrderResponse(
            Wonum: $"MXWO-{Interlocked.Increment(ref _sequence)}",
            Status: "WAPPR",                    // Maximo "waiting on approval" status
            DataverseWorkOrderId: body.DataverseWorkOrderId,
            WoNumber: body.WoNumber,
            CreatedOn: DateTimeOffset.UtcNow,
            Duplicate: false);

        created = ByDataverseId.GetOrAdd(body.DataverseWorkOrderId, created);
        ByWonum.TryAdd(created.Wonum, created);

        logger.LogInformation("Simulated Maximo created {Wonum} for {WoNumber}. CorrelationId {CorrelationId}",
            created.Wonum, body.WoNumber, body.CorrelationId);

        return new CreatedResult($"/api/maximo/workorders/{created.Wonum}", created);
    }

    [Function("GetMaximoWorkOrder")]
    public IActionResult GetWorkOrder(
        [HttpTrigger(AuthorizationLevel.Function, "get", Route = "maximo/workorders/{wonum}")] HttpRequest req,
        string wonum)
    {
        return ByWonum.TryGetValue(wonum, out var wo)
            ? new OkObjectResult(wo)
            : new NotFoundObjectResult(new ApiError("WorkOrderNotFound", $"No Maximo work order '{wonum}'."));
    }
}
