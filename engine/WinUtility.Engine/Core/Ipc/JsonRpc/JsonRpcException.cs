namespace WinUtility.Engine.Core.Ipc.JsonRpc;

/// <summary>
/// A handler failure that maps to a specific contract error code. Anything else thrown by a
/// handler becomes <c>-32603 InternalError</c>, so throwing this type is how a module opts
/// into a precise, documented, client-actionable failure.
/// </summary>
public sealed class JsonRpcException : Exception
{
    public JsonRpcException(
        int code,
        string message,
        string? detail = null,
        IReadOnlyList<string>? supported = null,
        Exception? innerException = null)
        : base(message, innerException)
    {
        Code = code;
        Detail = detail;
        Supported = supported;
    }

    public int Code { get; }

    public string? Detail { get; }

    public IReadOnlyList<string>? Supported { get; }

    public static JsonRpcException InvalidParams(string message, string? detail = null)
        => new(JsonRpcErrorCodes.InvalidParams, message, detail);

    public static JsonRpcException EngineNotReady(string method)
        => new(
            JsonRpcErrorCodes.EngineNotReady,
            $"'{method}' requires a completed handshake. Call 'engine.handshake' first.",
            detail: "The session is connected but not yet ready.");

    public static JsonRpcException InvalidState(string message)
        => new(JsonRpcErrorCodes.InvalidState, message);
}
