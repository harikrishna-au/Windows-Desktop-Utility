using System.Text.Json.Serialization;

namespace WinUtility.Engine.Modules.SystemOps;

public sealed class CreateRestorePointParams
{
    [JsonPropertyName("description")]
    public string? Description { get; init; }
}

public sealed class CreateRestorePointResult
{
    [JsonPropertyName("created")]
    public required bool Created { get; init; }

    [JsonPropertyName("sequenceNumber")]
    public int? SequenceNumber { get; init; }

    [JsonPropertyName("message")]
    public required string Message { get; init; }
}

public sealed class RestorePointProgressEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = "RestorePointProgress";

    [JsonPropertyName("phase")]
    public required string Phase { get; init; }

    [JsonPropertyName("message")]
    public required string Message { get; init; }

    [JsonPropertyName("percent")]
    public int? Percent { get; init; }
}
