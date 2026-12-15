// Contoso Utilities · AWOM · parse the JSON body Dataverse posts to Service Bus.
//
// When a Dataverse service endpoint uses Message Format = JSON, the body is a
// RemoteExecutionContext serialised with the WCF DataContractJsonSerializer. Its quirks:
//   * Collections (InputParameters, PostEntityImages, Attributes, ...) are arrays of {"key": ..., "value": ...}
//   * Complex values carry a "__type" hint, e.g. "OptionSetValue:http://schemas.microsoft.com/xrm/2011/Contracts"
//   * OptionSetValue / Money look like {"__type": "...", "Value": 415200002}
//   * EntityReference looks like {"__type": "EntityReference:...", "Id": "...", "LogicalName": "...", "Name": "..."}
//   * Dates look like "\/Date(1765708800000)\/"
// You could reference Microsoft.Xrm.Sdk and deserialise to RemoteExecutionContext, but that package
// targets .NET Framework. A small, tolerant JsonDocument reader is simpler and keeps the Function lean.
using System.Text.Json;

namespace Contoso.AWOM.Functions;

public static class RemoteExecutionContextParser
{
    public static WorkOrderEvent Parse(string json)
    {
        using JsonDocument doc = JsonDocument.Parse(json);
        JsonElement root = doc.RootElement;

        string entityName = GetString(root, "PrimaryEntityName")
            ?? throw new InvalidDataException("PrimaryEntityName is missing; this is not a RemoteExecutionContext.");
        if (!string.Equals(entityName, "cu_workorder", StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidDataException($"Unexpected entity '{entityName}'. This queue only carries cu_workorder events.");
        }

        Guid workOrderId = GetGuid(root, "PrimaryEntityId")
            ?? throw new InvalidDataException("PrimaryEntityId is missing.");

        JsonElement? target = FindKeyValue(root, "InputParameters", "Target");
        JsonElement? post = FindKeyValue(root, "PostEntityImages", "PostImage");
        JsonElement? pre = FindKeyValue(root, "PreEntityImages", "PreImage");

        // Prefer the post-image (full picture after the save); fall back to Target (changed columns only).
        return new WorkOrderEvent(
            MessageName: GetString(root, "MessageName") ?? "Unknown",
            WorkOrderId: workOrderId,
            CorrelationId: GetGuid(root, "CorrelationId") ?? Guid.Empty,
            OperationId: GetGuid(root, "OperationId") ?? Guid.Empty,
            Depth: root.TryGetProperty("Depth", out var d) && d.ValueKind == JsonValueKind.Number ? d.GetInt32() : 0,
            Status: GetInt(post, "cu_status") ?? GetInt(target, "cu_status"),
            PreviousStatus: GetInt(pre, "cu_status"),
            WoNumber: GetText(post, "cu_wonumber") ?? GetText(target, "cu_wonumber"),
            Title: GetText(post, "cu_title") ?? GetText(target, "cu_title"),
            Description: GetText(post, "cu_description") ?? GetText(target, "cu_description"),
            Priority: GetInt(post, "cu_priority") ?? GetInt(target, "cu_priority"),
            EstimatedCost: GetDecimal(post, "cu_estimatedcost") ?? GetDecimal(target, "cu_estimatedcost"),
            AssetId: GetReferenceId(post, "cu_assetid") ?? GetReferenceId(target, "cu_assetid"),
            AssetName: GetReferenceName(post, "cu_assetid") ?? GetReferenceName(target, "cu_assetid"),
            MaximoWoNum: GetText(post, "cu_maximowonum") ?? GetText(target, "cu_maximowonum"));
    }

    // ---------- helpers for the {"key": ..., "value": ...} collections ----------

    private static JsonElement? FindKeyValue(JsonElement parent, string collection, string key)
    {
        if (!parent.TryGetProperty(collection, out JsonElement items) || items.ValueKind != JsonValueKind.Array)
        {
            return null;
        }
        foreach (JsonElement kv in items.EnumerateArray())
        {
            if (kv.TryGetProperty("key", out JsonElement k) &&
                string.Equals(k.GetString(), key, StringComparison.OrdinalIgnoreCase) &&
                kv.TryGetProperty("value", out JsonElement v))
            {
                return v;
            }
        }
        return null;
    }

    private static JsonElement? Attribute(JsonElement? entity, string logicalName)
    {
        if (entity is null || entity.Value.ValueKind != JsonValueKind.Object) return null;
        JsonElement? value = FindKeyValue(entity.Value, "Attributes", logicalName);
        return value is { ValueKind: JsonValueKind.Null } ? null : value;
    }

    /// <summary>Unwraps OptionSetValue / Money ({"Value": x}) or returns the raw element.</summary>
    private static JsonElement? Unwrap(JsonElement? value)
    {
        if (value is { ValueKind: JsonValueKind.Object } v && v.TryGetProperty("Value", out JsonElement inner))
        {
            return inner;
        }
        return value;
    }

    private static int? GetInt(JsonElement? entity, string name) =>
        Unwrap(Attribute(entity, name)) is { ValueKind: JsonValueKind.Number } n ? n.GetInt32() : null;

    private static decimal? GetDecimal(JsonElement? entity, string name) =>
        Unwrap(Attribute(entity, name)) is { ValueKind: JsonValueKind.Number } n ? n.GetDecimal() : null;

    private static string? GetText(JsonElement? entity, string name) =>
        Attribute(entity, name) is { ValueKind: JsonValueKind.String } s ? s.GetString() : null;

    private static Guid? GetReferenceId(JsonElement? entity, string name) =>
        Attribute(entity, name) is { ValueKind: JsonValueKind.Object } r && r.TryGetProperty("Id", out var id) && id.TryGetGuid(out var g)
            ? g : null;

    private static string? GetReferenceName(JsonElement? entity, string name) =>
        Attribute(entity, name) is { ValueKind: JsonValueKind.Object } r && r.TryGetProperty("Name", out var n) && n.ValueKind == JsonValueKind.String
            ? n.GetString() : null;

    private static string? GetString(JsonElement e, string name) =>
        e.TryGetProperty(name, out var p) && p.ValueKind == JsonValueKind.String ? p.GetString() : null;

    private static Guid? GetGuid(JsonElement e, string name) =>
        e.TryGetProperty(name, out var p) && p.ValueKind == JsonValueKind.String && p.TryGetGuid(out var g) ? g : null;
}
