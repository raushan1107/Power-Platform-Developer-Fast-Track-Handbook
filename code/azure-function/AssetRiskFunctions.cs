// Contoso Utilities · AWOM · GET /api/assets/{assetId}/risk
// Called by the custom connector "Contoso Asset Risk API" (operationId GetAssetRisk).
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Logging;

namespace Contoso.AWOM.Functions;

public sealed partial class AssetRiskFunctions(
    ILogger<AssetRiskFunctions> logger,
    IAssetRiskCalculator calculator)
{
    // Accept Maximo asset numbers (e.g. MX-100102) and AWOM numbers (e.g. AST-000123).
    [GeneratedRegex("^[A-Za-z0-9-]{3,40}$")]
    private static partial Regex AssetIdPattern();

    /// <summary>
    /// AuthorizationLevel.Function: the caller must send a function or host key in the
    /// x-functions-key header (or ?code=). The custom connector stores that key in its connection.
    /// For production, switch to AuthorizationLevel.Anonymous behind App Service Authentication
    /// (Easy Auth, Microsoft Entra ID) and/or API Management. See README.md.
    /// </summary>
    [Function("GetAssetRisk")]
    public IActionResult GetAssetRisk(
        [HttpTrigger(AuthorizationLevel.Function, "get", Route = "assets/{assetId}/risk")] HttpRequest req,
        string assetId)
    {
        string correlationId = req.Headers.TryGetValue("x-correlation-id", out var cid) && !string.IsNullOrWhiteSpace(cid)
            ? cid.ToString()
            : Guid.NewGuid().ToString();

        if (!AssetIdPattern().IsMatch(assetId))
        {
            logger.LogWarning("Rejected asset id {AssetId}. CorrelationId {CorrelationId}", assetId, correlationId);
            return new BadRequestObjectResult(new ApiError(
                "InvalidAssetId",
                "assetId must be 3-40 characters: letters, digits or hyphen.",
                correlationId));
        }

        // Convention for demos: any asset id starting with UNKNOWN returns 404,
        // so you can show how the connector and Power Fx handle errors.
        if (assetId.StartsWith("UNKNOWN", StringComparison.OrdinalIgnoreCase))
        {
            return new NotFoundObjectResult(new ApiError(
                "AssetNotFound", $"No asset '{assetId}' in the risk model.", correlationId));
        }

        bool includeFactors = !string.Equals(req.Query["includeFactors"], "false", StringComparison.OrdinalIgnoreCase);

        AssetRiskResponse result = calculator.Calculate(assetId, includeFactors, correlationId);

        logger.LogInformation(
            "Risk for {AssetId}: {RiskScore} ({RiskBand}). CorrelationId {CorrelationId}",
            result.AssetId, result.RiskScore, result.RiskBand, correlationId);

        req.HttpContext.Response.Headers["x-correlation-id"] = correlationId;
        return new OkObjectResult(result);
    }
}
