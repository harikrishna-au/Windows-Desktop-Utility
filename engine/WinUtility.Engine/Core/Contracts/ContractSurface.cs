using System.Text.Json;
using System.Text.Json.Serialization;
using WinUtility.Engine.Core.Ipc.Framing;
using WinUtility.Engine.Core.Ipc.JsonRpc;

namespace WinUtility.Engine.Core.Contracts;

/// <summary>
/// Machine-readable description of what this build actually implements, emitted by
/// <c>--print-contract</c>.
/// </summary>
/// <remarks>
/// Its purpose is to make contract drift detectable: the Dart conformance test asks the engine
/// binary for this document and compares it against the client's own constants, so a method
/// renamed on one side fails the build instead of failing in front of a user.
/// </remarks>
public sealed class ContractSurfaceDocument
{
    [JsonPropertyName("engineName")]
    public required string EngineName { get; init; }

    [JsonPropertyName("engineVersion")]
    public required string EngineVersion { get; init; }

    [JsonPropertyName("contractVersion")]
    public required string ContractVersion { get; init; }

    [JsonPropertyName("supportedContractVersions")]
    public required IReadOnlyList<string> SupportedContractVersions { get; init; }

    [JsonPropertyName("transports")]
    public required IReadOnlyList<string> Transports { get; init; }

    [JsonPropertyName("maxPayloadBytes")]
    public required int MaxPayloadBytes { get; init; }

    [JsonPropertyName("methods")]
    public required IReadOnlyList<string> Methods { get; init; }

    [JsonPropertyName("notificationMethod")]
    public required string NotificationMethod { get; init; }

    [JsonPropertyName("eventTypes")]
    public required IReadOnlyList<string> EventTypes { get; init; }

    [JsonPropertyName("capabilities")]
    public required IReadOnlyList<string> Capabilities { get; init; }

    [JsonPropertyName("errorCodes")]
    public required IReadOnlyList<int> ErrorCodes { get; init; }
}

public static class ContractSurface
{
    public static readonly IReadOnlyList<string> Methods =
    [
        EngineMethods.Handshake,
        EngineMethods.Ping,
        EngineMethods.GetStatus,
        EngineMethods.Echo,
        EngineMethods.Shutdown,
        EngineMethods.EnumerateVolumes,
        EngineMethods.StartScan,
        EngineMethods.CancelScan,
        EngineMethods.GetChildren,
        EngineMethods.GetScanStatus,
        EngineMethods.PrepareDelete,
        EngineMethods.ExecuteSecureDelete,
        EngineMethods.EnumeratePackages,
        EngineMethods.RemovePackageCompletely,
        EngineMethods.CreateRestorePoint,
    ];

    public static readonly IReadOnlyList<string> EventTypes =
    [
        EngineEventTypes.EngineReady,
        EngineEventTypes.EngineShuttingDown,
        EngineEventTypes.Log,
        EngineEventTypes.ScanProgress,
        EngineEventTypes.ScanComplete,
        EngineEventTypes.DeletionProgress,
        EngineEventTypes.DeletionComplete,
        EngineEventTypes.RemovalProgress,
        EngineEventTypes.RemovalComplete,
        EngineEventTypes.RestorePointProgress,
    ];

    public static readonly IReadOnlyList<int> ErrorCodes =
    [
        JsonRpcErrorCodes.ParseError,
        JsonRpcErrorCodes.InvalidRequest,
        JsonRpcErrorCodes.MethodNotFound,
        JsonRpcErrorCodes.InvalidParams,
        JsonRpcErrorCodes.InternalError,
        JsonRpcErrorCodes.EngineNotReady,
        JsonRpcErrorCodes.UnsupportedContractVersion,
        JsonRpcErrorCodes.OperationCancelled,
        JsonRpcErrorCodes.ElevationRequired,
        JsonRpcErrorCodes.AccessDenied,
        JsonRpcErrorCodes.PathNotFound,
        JsonRpcErrorCodes.OperationInProgress,
        JsonRpcErrorCodes.Timeout,
        JsonRpcErrorCodes.ShuttingDown,
        JsonRpcErrorCodes.InvalidState,
    ];

    public static ContractSurfaceDocument Create() => new()
    {
        EngineName = EngineBuildInfo.EngineName,
        EngineVersion = EngineBuildInfo.EngineVersion,
        ContractVersion = Contracts.ContractVersion.Current,
        SupportedContractVersions = Contracts.ContractVersion.Supported,
        Transports = ["pipe", "stdio"],
        MaxPayloadBytes = FrameConstants.MaxPayloadBytes,
        Methods = Methods,
        NotificationMethod = EngineMethods.Event,
        EventTypes = EventTypes,
        Capabilities = EngineCapabilities.All,
        ErrorCodes = ErrorCodes,
    };

    public static string ToJson()
        => JsonSerializer.Serialize(Create(), EngineJson.Context.ContractSurfaceDocument);
}
