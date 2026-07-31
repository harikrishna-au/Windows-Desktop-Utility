using System.Text.Json.Serialization;

namespace WinUtility.Engine.Modules.Files;

public sealed class PrepareDeleteParams
{
    [JsonPropertyName("paths")]
    public IReadOnlyList<string>? Paths { get; init; }
}

public sealed class PrepareDeleteResult
{
    [JsonPropertyName("files")]
    public required IReadOnlyList<PreparedFileDto> Files { get; init; }

    [JsonPropertyName("readyCount")]
    public required int ReadyCount { get; init; }

    [JsonPropertyName("blockedCount")]
    public required int BlockedCount { get; init; }
}

public sealed class PreparedFileDto
{
    [JsonPropertyName("path")]
    public required string Path { get; init; }

    [JsonPropertyName("sizeBytes")]
    public required long SizeBytes { get; init; }

    [JsonPropertyName("accessible")]
    public required bool Accessible { get; init; }

    [JsonPropertyName("lockHolder")]
    public string? LockHolder { get; init; }

    [JsonPropertyName("error")]
    public string? Error { get; init; }
}

public sealed class ExecuteSecureDeleteParams
{
    [JsonPropertyName("paths")]
    public IReadOnlyList<string>? Paths { get; init; }

    /// <summary>
    /// Must be true. There is no single-action path to execution — the UI confirmation sets this.
    /// </summary>
    [JsonPropertyName("confirmed")]
    public bool? Confirmed { get; init; }
}

public sealed class ExecuteSecureDeleteResult
{
    [JsonPropertyName("outcomes")]
    public required IReadOnlyList<DeleteOutcomeDto> Outcomes { get; init; }

    [JsonPropertyName("succeeded")]
    public required int Succeeded { get; init; }

    [JsonPropertyName("failed")]
    public required int Failed { get; init; }
}

public sealed class DeleteOutcomeDto
{
    [JsonPropertyName("path")]
    public required string Path { get; init; }

    [JsonPropertyName("succeeded")]
    public required bool Succeeded { get; init; }

    [JsonPropertyName("error")]
    public string? Error { get; init; }

    [JsonPropertyName("passesCompleted")]
    public required int PassesCompleted { get; init; }
}

public sealed class DeletionProgressEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = "DeletionProgress";

    [JsonPropertyName("path")]
    public required string Path { get; init; }

    [JsonPropertyName("pass")]
    public required int Pass { get; init; }

    [JsonPropertyName("totalPasses")]
    public required int TotalPasses { get; init; }
}

public sealed class DeletionCompleteEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = "DeletionComplete";

    [JsonPropertyName("succeeded")]
    public required int Succeeded { get; init; }

    [JsonPropertyName("failed")]
    public required int Failed { get; init; }
}
