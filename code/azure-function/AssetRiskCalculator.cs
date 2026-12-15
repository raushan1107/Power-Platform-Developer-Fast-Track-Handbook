// Contoso Utilities · AWOM · simulated asset risk model.
// Deterministic: the same asset ID always returns the same score, so demos are repeatable.
// In a real project this would call an ML endpoint (Azure ML / Fabric) or a rules engine.
using Microsoft.Extensions.Configuration;

namespace Contoso.AWOM.Functions;

public interface IAssetRiskCalculator
{
    AssetRiskResponse Calculate(string assetId, bool includeFactors, string correlationId);
}

public sealed class AssetRiskCalculator(IConfiguration config) : IAssetRiskCalculator
{
    private static readonly RiskFactor[] FactorCatalogue =
    [
        new("AGE", "Asset is older than 15 years", 18),
        new("INSP", "Two or more failed inspections in the last 12 months", 22),
        new("LOAD", "Operating above rated load for more than 10% of hours", 15),
        new("SPARE", "Critical spare part lead time exceeds 8 weeks", 9),
        new("ENV", "Located in a flood-risk zone", 11),
        new("WO", "Three or more corrective work orders in the last 6 months", 20)
    ];

    public AssetRiskResponse Calculate(string assetId, bool includeFactors, string correlationId)
    {
        uint hash = StableHash(assetId.ToUpperInvariant());
        int score = (int)(hash % 101);                          // 0..100

        string band = score switch
        {
            >= 80 => "Critical",
            >= 60 => "High",
            >= 35 => "Medium",
            _ => "Low"
        };

        string action = band switch
        {
            "Critical" => "Raise an Emergency work order and inspect within 24 hours.",
            "High" => "Schedule a High priority inspection within 7 days.",
            "Medium" => "Include in next planned maintenance round.",
            _ => "No action. Continue routine inspections."
        };

        var factors = new List<RiskFactor>();
        if (includeFactors)
        {
            // Pick 1-3 factors from the hash bits so the explanation is stable per asset.
            int count = 1 + (int)(hash >> 8) % 3;
            for (int i = 0; i < count; i++)
            {
                var f = FactorCatalogue[(int)((hash >> (i * 4)) % (uint)FactorCatalogue.Length)];
                if (!factors.Contains(f)) factors.Add(f);
            }
        }

        return new AssetRiskResponse(
            AssetId: assetId,
            RiskScore: score,
            RiskBand: band,
            FailureProbability90d: Math.Round(score / 100.0 * 0.6, 2),
            RecommendedAction: action,
            Factors: factors,
            ModelVersion: config["RiskModelVersion"] ?? "sim-1.0",
            CalculatedOn: DateTimeOffset.UtcNow,
            CorrelationId: correlationId);
    }

    // string.GetHashCode() is randomised per process in .NET, so use FNV-1a for a stable value.
    private static uint StableHash(string value)
    {
        const uint offset = 2166136261;
        const uint prime = 16777619;
        uint hash = offset;
        foreach (char c in value)
        {
            hash ^= c;
            hash *= prime;
        }
        return hash;
    }
}
