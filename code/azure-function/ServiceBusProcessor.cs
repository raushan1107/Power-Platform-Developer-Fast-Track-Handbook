// Contoso Utilities · AWOM · ProcessWorkOrderEvent
// Service Bus queue "workorder-events"  ->  (simulated) Maximo  ->  write WONUM back to Dataverse.
//
// Settlement rules (AutoCompleteMessages = false, so this code decides):
//   * Message cannot be parsed / is not a cu_workorder event   -> DEAD-LETTER now ("InvalidMessage")
//   * Status is not Approved                                    -> COMPLETE (nothing to do)
//   * Already has cu_maximowonum                                -> COMPLETE (idempotent skip)
//   * Maximo returns 4xx (bad data)                             -> DEAD-LETTER now ("MaximoRejected")
//   * Maximo returns 5xx/429/timeout                            -> THROW: not completed, Service Bus
//        redelivers after the lock expires; after MaxDeliveryCount it is dead-lettered by
//        Service Bus with reason "MaxDeliveryCountExceeded".
//   * Success                                                   -> write back (optional) -> COMPLETE
using System.Text.Json;
using Azure.Messaging.ServiceBus;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Logging;

namespace Contoso.AWOM.Functions;

public sealed class WorkOrderEventProcessor(
    ILogger<WorkOrderEventProcessor> logger,
    MaximoClient maximo,
    DataverseWriteBack writeBack)
{
    [Function(nameof(ProcessWorkOrderEvent))]
    public async Task ProcessWorkOrderEvent(
        [ServiceBusTrigger("%WorkOrderQueueName%", Connection = "ServiceBusConnection", AutoCompleteMessages = false)]
        ServiceBusReceivedMessage message,
        ServiceBusMessageActions messageActions,
        CancellationToken cancellationToken)
    {
        // Dataverse adds claims-style application properties; handy for logging and routing.
        message.ApplicationProperties.TryGetValue(
            "http://schemas.microsoft.com/xrm/2011/Claims/Organization", out object? org);

        using var scope = logger.BeginScope(new Dictionary<string, object?>
        {
            ["MessageId"] = message.MessageId,
            ["DeliveryCount"] = message.DeliveryCount,
            ["Organization"] = org
        });

        WorkOrderEvent evt;
        try
        {
            evt = RemoteExecutionContextParser.Parse(message.Body.ToString());
        }
        catch (Exception ex) when (ex is JsonException or InvalidDataException or FormatException)
        {
            // Poison message: retrying will never fix it. Park it for a human.
            logger.LogError(ex, "Dead-lettering unparseable message {MessageId}", message.MessageId);
            await messageActions.DeadLetterMessageAsync(message,
                deadLetterReason: "InvalidMessage",
                deadLetterErrorDescription: Truncate(ex.Message, 1000),
                cancellationToken: cancellationToken);
            return;
        }

        logger.LogInformation(
            "WO {WoNumber} ({WorkOrderId}) {Message}: status {Previous} -> {Status}, delivery {DeliveryCount}, correlation {CorrelationId}",
            evt.WoNumber, evt.WorkOrderId, evt.MessageName, evt.PreviousStatus, evt.Status,
            message.DeliveryCount, evt.CorrelationId);

        if (evt.Status != WorkOrderStatus.Approved)
        {
            await messageActions.CompleteMessageAsync(message, cancellationToken);
            return;
        }

        if (!string.IsNullOrWhiteSpace(evt.MaximoWoNum))
        {
            logger.LogInformation("WO {WoNumber} already linked to {Wonum}; skipping.", evt.WoNumber, evt.MaximoWoNum);
            await messageActions.CompleteMessageAsync(message, cancellationToken);
            return;
        }

        var request = new MaximoWorkOrderRequest(
            SourceSystem: "Contoso.AWOM",
            DataverseWorkOrderId: evt.WorkOrderId,
            WoNumber: evt.WoNumber,
            Title: evt.Title,
            Description: evt.Description,
            MaximoAssetId: null,              // resolve from cu_asset.cu_maximoassetid in a real build
            AssetName: evt.AssetName,
            // cu_priority choice 415200000 Emergency .. 415200003 Low  ->  Maximo priority 1..4
            Priority: evt.Priority is int p ? p - 415200000 + 1 : null,
            EstimatedCost: evt.EstimatedCost,
            CorrelationId: evt.CorrelationId.ToString());

        MaximoResult result = await maximo.CreateWorkOrderAsync(request, cancellationToken);

        switch (result.Outcome)
        {
            case MaximoOutcome.Rejected:
                logger.LogError("Maximo rejected WO {WoNumber}: {Detail}", evt.WoNumber, result.Detail);
                await messageActions.DeadLetterMessageAsync(message,
                    deadLetterReason: "MaximoRejected",
                    deadLetterErrorDescription: Truncate(result.Detail, 1000),
                    cancellationToken: cancellationToken);
                return;

            case MaximoOutcome.Transient:
                // Do not complete. Throwing records a failed invocation in App Insights; Service Bus
                // redelivers the message (DeliveryCount + 1) until MaxDeliveryCount, then dead-letters it.
                throw new MaximoUnavailableException(
                    $"Transient Maximo failure for {evt.WoNumber} (delivery {message.DeliveryCount}): {result.Detail}");
        }

        logger.LogInformation("WO {WoNumber} -> Maximo {Wonum} ({Outcome})", evt.WoNumber, result.Wonum, result.Outcome);

        if (writeBack.IsEnabled && result.Wonum is not null)
        {
            await writeBack.SetMaximoWoNumAsync(evt.WorkOrderId, result.Wonum, evt.CorrelationId, cancellationToken);
        }

        await messageActions.CompleteMessageAsync(message, cancellationToken);
    }

    private static string Truncate(string value, int max) => value.Length <= max ? value : value[..max];
}

public sealed class MaximoUnavailableException(string message) : Exception(message);
