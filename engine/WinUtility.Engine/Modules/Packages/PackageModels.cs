using System.Text.Json.Serialization;

namespace WinUtility.Engine.Modules.Packages;

public enum InstallScope
{
    PerUser,
    Provisioned,
    Both,
}

public sealed class PackageRecord
{
    public required string PackageId { get; init; }
    public required string DisplayName { get; init; }
    public string? Description { get; init; }
    public required InstallScope InstallScope { get; init; }
    public string? Publisher { get; init; }
    public string? Version { get; init; }
}

public sealed class EnumeratePackagesResult
{
    [JsonPropertyName("packages")]
    public required IReadOnlyList<PackageDto> Packages { get; init; }
}

public sealed class PackageDto
{
    [JsonPropertyName("packageId")]
    public required string PackageId { get; init; }

    [JsonPropertyName("displayName")]
    public required string DisplayName { get; init; }

    [JsonPropertyName("description")]
    public string? Description { get; init; }

    [JsonPropertyName("installScope")]
    public required string InstallScope { get; init; }

    [JsonPropertyName("publisher")]
    public string? Publisher { get; init; }

    [JsonPropertyName("version")]
    public string? Version { get; init; }
}

public sealed class RemoveCompletelyParams
{
    [JsonPropertyName("packageId")]
    public string? PackageId { get; init; }

    [JsonPropertyName("restorePointCreated")]
    public bool? RestorePointCreated { get; init; }
}

public sealed class RemoveCompletelyResult
{
    [JsonPropertyName("packageId")]
    public required string PackageId { get; init; }

    [JsonPropertyName("removedForUsers")]
    public required bool RemovedForUsers { get; init; }

    [JsonPropertyName("deprovisioned")]
    public required bool Deprovisioned { get; init; }

    [JsonPropertyName("reinstatementDisabled")]
    public required bool ReinstatementDisabled { get; init; }

    [JsonPropertyName("steps")]
    public required IReadOnlyList<RemovalStepDto> Steps { get; init; }
}

public sealed class RemovalStepDto
{
    [JsonPropertyName("name")]
    public required string Name { get; init; }

    [JsonPropertyName("succeeded")]
    public required bool Succeeded { get; init; }

    [JsonPropertyName("detail")]
    public string? Detail { get; init; }
}

public sealed class RemovalProgressEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = "RemovalProgress";

    [JsonPropertyName("packageId")]
    public required string PackageId { get; init; }

    [JsonPropertyName("step")]
    public required string Step { get; init; }

    [JsonPropertyName("message")]
    public required string Message { get; init; }
}

public sealed class RemovalCompleteEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = "RemovalComplete";

    [JsonPropertyName("packageId")]
    public required string PackageId { get; init; }

    [JsonPropertyName("succeeded")]
    public required bool Succeeded { get; init; }
}
