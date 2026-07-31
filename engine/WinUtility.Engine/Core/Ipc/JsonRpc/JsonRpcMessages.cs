using System.Text.Json;
using System.Text.Json.Serialization;

namespace WinUtility.Engine.Core.Ipc.JsonRpc;

/// <summary>
/// Permitted value of the <c>jsonrpc</c> member.
/// </summary>
public static class JsonRpcVersion
{
    public const string V2 = "2.0";
}

/// <summary>
/// Loose inbound envelope. Every member is nullable so that a malformed frame produces a
/// structured <c>-32600</c> instead of a deserialisation exception, and <c>params</c> stays
/// a raw <see cref="JsonElement"/> so the router can bind it to a method-specific type.
/// </summary>
public sealed class JsonRpcIncoming
{
    [JsonPropertyName("jsonrpc")]
    public string? JsonRpc { get; init; }

    [JsonPropertyName("v")]
    public string? ContractVersion { get; init; }

    [JsonPropertyName("id")]
    public JsonElement? Id { get; init; }

    [JsonPropertyName("method")]
    public string? Method { get; init; }

    [JsonPropertyName("params")]
    public JsonElement? Params { get; init; }

    /// <summary>A request expects a response; a notification does not.</summary>
    [JsonIgnore]
    public bool IsNotification => Id is null or { ValueKind: JsonValueKind.Null };
}

public sealed class JsonRpcResponse
{
    [JsonPropertyName("jsonrpc")]
    public string JsonRpc { get; init; } = JsonRpcVersion.V2;

    [JsonPropertyName("v")]
    public string ContractVersion { get; init; } = Contracts.ContractVersion.Current;

    /// <summary>
    /// Echoed verbatim from the request, preserving JSON number vs string typing.
    /// Null only when responding to an unparseable frame, per JSON-RPC 2.0.
    /// </summary>
    [JsonPropertyName("id")]
    public JsonElement? Id { get; init; }

    [JsonPropertyName("result")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public JsonElement? Result { get; init; }

    [JsonPropertyName("error")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public JsonRpcError? Error { get; init; }
}

public sealed class JsonRpcNotification
{
    [JsonPropertyName("jsonrpc")]
    public string JsonRpc { get; init; } = JsonRpcVersion.V2;

    [JsonPropertyName("v")]
    public string ContractVersion { get; init; } = Contracts.ContractVersion.Current;

    [JsonPropertyName("method")]
    public required string Method { get; init; }

    [JsonPropertyName("params")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public JsonElement? Params { get; init; }
}

public sealed class JsonRpcError
{
    [JsonPropertyName("code")]
    public required int Code { get; init; }

    [JsonPropertyName("message")]
    public required string Message { get; init; }

    [JsonPropertyName("data")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public JsonElement? Data { get; init; }
}

/// <summary>
/// Free-form <c>error.data</c> payload. Kept to string values so it is always safe to render
/// in the UI and always serialisable without reflection.
/// </summary>
public sealed class JsonRpcErrorData
{
    [JsonPropertyName("errorName")]
    public required string ErrorName { get; init; }

    [JsonPropertyName("method")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? Method { get; init; }

    [JsonPropertyName("detail")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? Detail { get; init; }

    [JsonPropertyName("exceptionType")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? ExceptionType { get; init; }

    [JsonPropertyName("supported")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public IReadOnlyList<string>? Supported { get; init; }
}
