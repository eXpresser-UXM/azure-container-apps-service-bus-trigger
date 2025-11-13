using Azure.Messaging.ServiceBus;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Extensions.Logging;

/// <summary>
/// Azure Function to process Service Bus messages.
/// </summary>
public class ServiceBusReceivedMessageFunctions
{
    private readonly ILogger<ServiceBusReceivedMessageFunctions> _logger;

    public ServiceBusReceivedMessageFunctions(ILogger<ServiceBusReceivedMessageFunctions> logger)
    {
        _logger = logger;
    }

    /// <summary>
    /// Writes log for a message from the Service Bus queue.
    /// </summary>
    /// <param name="message">Service Bus queue message</param>
    [Function(nameof(ServiceBusReceivedMessageFunction))]
    public void ServiceBusReceivedMessageFunction(
        [ServiceBusTrigger("queue", Connection = "ServiceBusConnection")] ServiceBusReceivedMessage message)
    {
        _logger.LogInformation("Message ID: {id}", message.MessageId);
        _logger.LogInformation("Message Body: {body}", message.Body);
        _logger.LogInformation("Message Content-Type: {contentType}", message.ContentType);

        _logger.LogInformation("Messsage processed successfully.");
    }
} 
