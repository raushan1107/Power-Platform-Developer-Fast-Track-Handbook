// Contoso Utilities · AWOM · data contracts shared by the functions.
// JSON is camelCase on the wire (ASP.NET Core default). Keep these in step with
// code/custom-connector/apiDefinition.swagger.json — the OpenAPI file IS the contract.
namespace Contoso.AWOM.Functions;

/// <summary>Response of GET /api/assets/{assetId}/risk.</summary>
public sealed record AssetRiskResponse(
    string AssetId,
    int RiskScore,
    string RiskBand,
    double FailureProbability90d,
    string RecommendedAction,
    IReadOnlyList<RiskFactor> Factors,
    string ModelVersion,
    DateTimeOffset CalculatedOn,
    string CorrelationId);

public sealed record RiskFactor(string Code, string Description, int Weight);

/// <summary>Request body of POST /api/maximo/workorders (simulated Maximo).</summary>
public sealed record MaximoWorkOrderRequest(
    string? SourceSystem,
    Guid DataverseWorkOrderId,
    string? WoNumber,
    string? Title,
    string? Description,
    string? MaximoAssetId,
    string? AssetName,
    int? Priority,
    decimal? EstimatedCost,
    string? CorrelationId);

/// <summary>Response of the simulated Maximo work-order endpoint.</summary>
public sealed record MaximoWorkOrderResponse(
    string Wonum,
    string Status,
    Guid DataverseWorkOrderId,
    string? WoNumber,
    DateTimeOffset CreatedOn,
    bool Duplicate);

/// <summary>Uniform error body for every 4xx/5xx returned by this Function App.</summary>
public sealed record ApiError(string Code, string Message, string? CorrelationId = null);

/// <summary>
/// cu_workorder.cu_status choice values. Publisher choice-value prefix is 41,520,
/// so values start at 415,200,000 in the order defined in the AWOM data model.
/// </summary>
public static class WorkOrderStatus
{
    public const int Draft = 415200000;
    public const int Submitted = 415200001;
    public const int Approved = 415200002;
    public const int Rejected = 415200003;
    public const int Scheduled = 415200004;
    public const int InProgress = 415200005;
    public const int Completed = 415200006;
    public const int Cancelled = 415200007;
}

/// <summary>The fields the integration needs, flattened out of a Dataverse RemoteExecutionContext.</summary>
public sealed record WorkOrderEvent(
    string MessageName,
    Guid WorkOrderId,
    Guid CorrelationId,
    Guid OperationId,
    int Depth,
    int? Status,
    int? PreviousStatus,
    string? WoNumber,
    string? Title,
    string? Description,
    int? Priority,
    decimal? EstimatedCost,
    Guid? AssetId,
    string? AssetName,
    string? MaximoWoNum);
