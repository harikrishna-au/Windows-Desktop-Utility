using System.Text.Json;
using System.Text.Json.Serialization;

namespace WinUtility.Engine.Core.Contracts;

// Request/response payloads for the engine.* namespace, v1.0.
// Every field name here matches docs/IPC_CONTRACT.md §6 exactly.

public sealed class HandshakeParams
{
    [JsonPropertyName("clientName")]
    public string? ClientName { get; init; }

    [JsonPropertyName("clientVersion")]
    public string? ClientVersion { get; init; }

    [JsonPropertyName("contractVersion")]
    public string? ContractVersion { get; init; }

    [JsonPropertyName("processId")]
    public int? ProcessId { get; init; }

    [JsonPropertyName("capabilities")]
    public IReadOnlyList<string>? Capabilities { get; init; }

    [JsonPropertyName("localeTag")]
    public string? LocaleTag { get; init; }
}

public sealed class HandshakeResult
{
    [JsonPropertyName("engineName")]
    public required string EngineName { get; init; }

    [JsonPropertyName("engineVersion")]
    public required string EngineVersion { get; init; }

    [JsonPropertyName("contractVersion")]
    public required string ContractVersion { get; init; }

    [JsonPropertyName("supportedContractVersions")]
    public required IReadOnlyList<string> SupportedContractVersions { get; init; }

    [JsonPropertyName("processId")]
    public required int ProcessId { get; init; }

    [JsonPropertyName("elevated")]
    public required bool Elevated { get; init; }

    [JsonPropertyName("runtime")]
    public required string Runtime { get; init; }

    [JsonPropertyName("operatingSystem")]
    public required string OperatingSystem { get; init; }

    [JsonPropertyName("architecture")]
    public required string Architecture { get; init; }

    [JsonPropertyName("transport")]
    public required string Transport { get; init; }

    [JsonPropertyName("capabilities")]
    public required IReadOnlyList<string> Capabilities { get; init; }

    [JsonPropertyName("startedAtUtc")]
    public required string StartedAtUtc { get; init; }

    [JsonPropertyName("serverTimeUtc")]
    public required string ServerTimeUtc { get; init; }

    [JsonPropertyName("handshakeMs")]
    public required double HandshakeMs { get; init; }
}

public sealed class PingParams
{
    [JsonPropertyName("nonce")]
    public string? Nonce { get; init; }

    [JsonPropertyName("clientSentAtUnixMs")]
    public long? ClientSentAtUnixMs { get; init; }
}

public sealed class PingResult
{
    [JsonPropertyName("nonce")]
    public required string Nonce { get; init; }

    [JsonPropertyName("serverTimeUnixMs")]
    public required long ServerTimeUnixMs { get; init; }

    [JsonPropertyName("uptimeMs")]
    public required double UptimeMs { get; init; }
}

public sealed class StatusResult
{
    [JsonPropertyName("state")]
    public required string State { get; init; }

    [JsonPropertyName("uptimeMs")]
    public required double UptimeMs { get; init; }

    [JsonPropertyName("processId")]
    public required int ProcessId { get; init; }

    [JsonPropertyName("elevated")]
    public required bool Elevated { get; init; }

    [JsonPropertyName("contractVersion")]
    public required string ContractVersion { get; init; }

    [JsonPropertyName("transport")]
    public required string Transport { get; init; }

    [JsonPropertyName("endpoint")]
    public required string Endpoint { get; init; }

    [JsonPropertyName("activeRequests")]
    public required int ActiveRequests { get; init; }

    [JsonPropertyName("requestsHandled")]
    public required long RequestsHandled { get; init; }

    [JsonPropertyName("managedMemoryBytes")]
    public required long ManagedMemoryBytes { get; init; }

    [JsonPropertyName("workingSetBytes")]
    public required long WorkingSetBytes { get; init; }
}

public sealed class EchoParams
{
    /// <summary>
    /// Not nullable on purpose: a missing property leaves this as
    /// <see cref="JsonValueKind.Undefined"/> while an explicit <c>null</c> arrives as
    /// <see cref="JsonValueKind.Null"/>. That distinction is what lets the engine reject an
    /// omitted payload while still round-tripping a genuine JSON <c>null</c>.
    /// </summary>
    [JsonPropertyName("payload")]
    public JsonElement Payload { get; init; }
}

public sealed class EchoResult
{
    [JsonPropertyName("payload")]
    public required JsonElement Payload { get; init; }

    [JsonPropertyName("payloadBytes")]
    public required int PayloadBytes { get; init; }
}

public sealed class ShutdownParams
{
    [JsonPropertyName("reason")]
    public string? Reason { get; init; }

    [JsonPropertyName("graceMs")]
    public int? GraceMs { get; init; }
}

public sealed class ShutdownResult
{
    [JsonPropertyName("accepted")]
    public required bool Accepted { get; init; }

    [JsonPropertyName("willExitInMs")]
    public required int WillExitInMs { get; init; }
}

public sealed class CancelRequestParams
{
    [JsonPropertyName("id")]
    public JsonElement? Id { get; init; }
}

// Notification payloads (engine.event).

public sealed class EngineReadyEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = EngineEventTypes.EngineReady;

    [JsonPropertyName("engineVersion")]
    public required string EngineVersion { get; init; }

    [JsonPropertyName("contractVersion")]
    public required string ContractVersion { get; init; }

    [JsonPropertyName("processId")]
    public required int ProcessId { get; init; }

    [JsonPropertyName("transport")]
    public required string Transport { get; init; }

    [JsonPropertyName("startupMs")]
    public required double StartupMs { get; init; }
}

public sealed class EngineShuttingDownEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = EngineEventTypes.EngineShuttingDown;

    [JsonPropertyName("reason")]
    public required string Reason { get; init; }

    [JsonPropertyName("exitCode")]
    public required int ExitCode { get; init; }
}

public sealed class LogEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = EngineEventTypes.Log;

    [JsonPropertyName("level")]
    public required string Level { get; init; }

    [JsonPropertyName("message")]
    public required string Message { get; init; }

    [JsonPropertyName("category")]
    public required string Category { get; init; }

    [JsonPropertyName("timestampUtc")]
    public required string TimestampUtc { get; init; }
}

/// <summary>
/// The single line the engine writes to stderr once the transport is listening, so the UI can
/// connect immediately instead of polling. See docs/IPC_CONTRACT.md §10.
/// </summary>
public sealed class ReadyLine
{
    [JsonPropertyName("event")]
    public string Event { get; } = "ready";

    [JsonPropertyName("v")]
    public required string ContractVersion { get; init; }

    [JsonPropertyName("transport")]
    public required string Transport { get; init; }

    [JsonPropertyName("endpoint")]
    public required string Endpoint { get; init; }

    [JsonPropertyName("pid")]
    public required int Pid { get; init; }

    [JsonPropertyName("engineVersion")]
    public required string EngineVersion { get; init; }

    [JsonPropertyName("startupMs")]
    public required double StartupMs { get; init; }
}
