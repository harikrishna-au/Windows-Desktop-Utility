using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Lifecycle;
using WinUtility.Engine.Core.Logging;

namespace WinUtility.Engine.Core.Ipc.JsonRpc;

/// <summary>
/// Everything a method handler is allowed to touch. Handlers receive this instead of the server
/// itself, which keeps modules (disk scanning, packages, file operations) unable to interfere
/// with framing or with each other.
/// </summary>
public sealed class RpcRequestContext
{
    private readonly Func<string, JsonElement, CancellationToken, ValueTask> _notify;
    private readonly Action<string, int> _requestShutdown;

    internal RpcRequestContext(
        string method,
        JsonElement? parameters,
        EngineSession session,
        EngineLogger logger,
        Func<string, JsonElement, CancellationToken, ValueTask> notify,
        Action<string, int> requestShutdown)
    {
        Method = method;
        Parameters = parameters;
        Session = session;
        Logger = logger;
        _notify = notify;
        _requestShutdown = requestShutdown;
    }

    public string Method { get; }

    public JsonElement? Parameters { get; }

    public EngineSession Session { get; }

    public EngineLogger Logger { get; }

    /// <summary>
    /// Binds <c>params</c> to a payload type using the source-generated context.
    /// Absent params bind to an empty object so handlers with all-optional parameters do not
    /// need a null check.
    /// </summary>
    public T BindParams<T>(System.Text.Json.Serialization.Metadata.JsonTypeInfo<T> typeInfo)
        where T : class
    {
        if (Parameters is not { } element || element.ValueKind is JsonValueKind.Null or JsonValueKind.Undefined)
        {
            return JsonSerializer.Deserialize("{}", typeInfo)
                ?? throw JsonRpcException.InvalidParams($"'{Method}' requires a params object.");
        }

        if (element.ValueKind is JsonValueKind.Array)
        {
            throw JsonRpcException.InvalidParams(
                $"'{Method}' expects params to be an object; positional arrays are not part of this contract.");
        }

        if (element.ValueKind is not JsonValueKind.Object)
        {
            throw JsonRpcException.InvalidParams($"'{Method}' expects params to be an object.");
        }

        try
        {
            return JsonSerializer.Deserialize(element, typeInfo)
                ?? throw JsonRpcException.InvalidParams($"'{Method}' received an empty params object.");
        }
        catch (JsonException ex)
        {
            throw JsonRpcException.InvalidParams($"'{Method}' params could not be parsed.", ex.Message);
        }
    }

    /// <summary>Serialises a typed result into the element the server puts on the wire.</summary>
    public static JsonElement Ok<T>(T value, System.Text.Json.Serialization.Metadata.JsonTypeInfo<T> typeInfo)
        => JsonSerializer.SerializeToElement(value, typeInfo);

    /// <summary>Sends an <c>engine.event</c> notification to the client.</summary>
    public ValueTask NotifyAsync<T>(
        T payload,
        System.Text.Json.Serialization.Metadata.JsonTypeInfo<T> typeInfo,
        CancellationToken cancellationToken)
        => _notify(EngineMethods.Event, JsonSerializer.SerializeToElement(payload, typeInfo), cancellationToken);

    /// <summary>
    /// Asks the host to shut down after this response has been flushed. The response always wins
    /// the race, so the client sees a successful reply rather than a dropped channel.
    /// </summary>
    public void RequestShutdown(string reason, int graceMs) => _requestShutdown(reason, graceMs);
}
