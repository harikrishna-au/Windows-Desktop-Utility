using System.Text.Json;
using System.Text.Json.Serialization;
using WinUtility.Engine.Core.Ipc.JsonRpc;
using WinUtility.Engine.Modules.Disk;
using WinUtility.Engine.Modules.Files;
using WinUtility.Engine.Modules.Packages;
using WinUtility.Engine.Modules.SystemOps;

namespace WinUtility.Engine.Core.Contracts;

/// <summary>
/// Source-generated serialisation metadata for every type that crosses the IPC boundary.
/// Reflection-based serialisation is disabled in the csproj, so a payload type that is not
/// listed here fails to compile rather than throwing once NativeAOT has trimmed the metadata.
/// </summary>
[JsonSourceGenerationOptions(
    GenerationMode = JsonSourceGenerationMode.Default,
    DefaultIgnoreCondition = JsonIgnoreCondition.Never,
    NumberHandling = JsonNumberHandling.Strict,
    PropertyNamingPolicy = JsonKnownNamingPolicy.Unspecified,
    WriteIndented = false)]
[JsonSerializable(typeof(JsonRpcIncoming))]
[JsonSerializable(typeof(JsonRpcResponse))]
[JsonSerializable(typeof(JsonRpcNotification))]
[JsonSerializable(typeof(JsonRpcError))]
[JsonSerializable(typeof(JsonRpcErrorData))]
[JsonSerializable(typeof(HandshakeParams))]
[JsonSerializable(typeof(HandshakeResult))]
[JsonSerializable(typeof(PingParams))]
[JsonSerializable(typeof(PingResult))]
[JsonSerializable(typeof(StatusResult))]
[JsonSerializable(typeof(EchoParams))]
[JsonSerializable(typeof(EchoResult))]
[JsonSerializable(typeof(ShutdownParams))]
[JsonSerializable(typeof(ShutdownResult))]
[JsonSerializable(typeof(CancelRequestParams))]
[JsonSerializable(typeof(EngineReadyEvent))]
[JsonSerializable(typeof(EngineShuttingDownEvent))]
[JsonSerializable(typeof(LogEvent))]
[JsonSerializable(typeof(ReadyLine))]
[JsonSerializable(typeof(ContractSurfaceDocument))]
[JsonSerializable(typeof(EnumerateVolumesResult))]
[JsonSerializable(typeof(VolumeInfoDto))]
[JsonSerializable(typeof(StartScanParams))]
[JsonSerializable(typeof(StartScanResult))]
[JsonSerializable(typeof(CancelScanParams))]
[JsonSerializable(typeof(CancelScanResult))]
[JsonSerializable(typeof(GetChildrenParams))]
[JsonSerializable(typeof(GetChildrenResult))]
[JsonSerializable(typeof(ScanNodeDto))]
[JsonSerializable(typeof(GetScanStatusParams))]
[JsonSerializable(typeof(GetScanStatusResult))]
[JsonSerializable(typeof(ScanProgressEvent))]
[JsonSerializable(typeof(ScanCompleteEvent))]
[JsonSerializable(typeof(PrepareDeleteParams))]
[JsonSerializable(typeof(PrepareDeleteResult))]
[JsonSerializable(typeof(PreparedFileDto))]
[JsonSerializable(typeof(ExecuteSecureDeleteParams))]
[JsonSerializable(typeof(ExecuteSecureDeleteResult))]
[JsonSerializable(typeof(DeleteOutcomeDto))]
[JsonSerializable(typeof(DeletionProgressEvent))]
[JsonSerializable(typeof(DeletionCompleteEvent))]
[JsonSerializable(typeof(EnumeratePackagesResult))]
[JsonSerializable(typeof(PackageDto))]
[JsonSerializable(typeof(RemoveCompletelyParams))]
[JsonSerializable(typeof(RemoveCompletelyResult))]
[JsonSerializable(typeof(RemovalStepDto))]
[JsonSerializable(typeof(RemovalProgressEvent))]
[JsonSerializable(typeof(RemovalCompleteEvent))]
[JsonSerializable(typeof(CreateRestorePointParams))]
[JsonSerializable(typeof(CreateRestorePointResult))]
[JsonSerializable(typeof(RestorePointProgressEvent))]
[JsonSerializable(typeof(JsonElement))]
public sealed partial class EngineJsonContext : JsonSerializerContext
{
}
