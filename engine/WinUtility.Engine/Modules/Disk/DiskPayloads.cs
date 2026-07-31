using System.Text.Json.Serialization;

namespace WinUtility.Engine.Modules.Disk;

public sealed class EnumerateVolumesResult
{
    [JsonPropertyName("volumes")]
    public required IReadOnlyList<VolumeInfoDto> Volumes { get; init; }
}

public sealed class VolumeInfoDto
{
    [JsonPropertyName("id")]
    public required string Id { get; init; }

    [JsonPropertyName("path")]
    public required string Path { get; init; }

    [JsonPropertyName("label")]
    public required string Label { get; init; }

    [JsonPropertyName("totalBytes")]
    public required long TotalBytes { get; init; }

    [JsonPropertyName("freeBytes")]
    public required long FreeBytes { get; init; }

    [JsonPropertyName("format")]
    public required string Format { get; init; }
}

public sealed class StartScanParams
{
    [JsonPropertyName("path")]
    public string? Path { get; init; }
}

public sealed class StartScanResult
{
    [JsonPropertyName("scanId")]
    public required string ScanId { get; init; }

    [JsonPropertyName("rootNodeId")]
    public required string RootNodeId { get; init; }
}

public sealed class CancelScanParams
{
    [JsonPropertyName("scanId")]
    public string? ScanId { get; init; }
}

public sealed class CancelScanResult
{
    [JsonPropertyName("cancelled")]
    public required bool Cancelled { get; init; }
}

public sealed class GetChildrenParams
{
    [JsonPropertyName("scanId")]
    public string? ScanId { get; init; }

    [JsonPropertyName("parentId")]
    public string? ParentId { get; init; }

    [JsonPropertyName("offset")]
    public int? Offset { get; init; }

    [JsonPropertyName("limit")]
    public int? Limit { get; init; }

    [JsonPropertyName("sortBy")]
    public string? SortBy { get; init; }

    [JsonPropertyName("descending")]
    public bool? Descending { get; init; }
}

public sealed class GetChildrenResult
{
    [JsonPropertyName("parentId")]
    public required string ParentId { get; init; }

    [JsonPropertyName("totalChildren")]
    public required int TotalChildren { get; init; }

    [JsonPropertyName("offset")]
    public required int Offset { get; init; }

    [JsonPropertyName("children")]
    public required IReadOnlyList<ScanNodeDto> Children { get; init; }
}

public sealed class ScanNodeDto
{
    [JsonPropertyName("id")]
    public required string Id { get; init; }

    [JsonPropertyName("parentId")]
    public string? ParentId { get; init; }

    [JsonPropertyName("name")]
    public required string Name { get; init; }

    [JsonPropertyName("path")]
    public required string Path { get; init; }

    [JsonPropertyName("isDirectory")]
    public required bool IsDirectory { get; init; }

    [JsonPropertyName("allocatedBytes")]
    public required long AllocatedBytes { get; init; }

    [JsonPropertyName("fileCount")]
    public required long FileCount { get; init; }

    [JsonPropertyName("childCount")]
    public required int ChildCount { get; init; }
}

public sealed class GetScanStatusParams
{
    [JsonPropertyName("scanId")]
    public string? ScanId { get; init; }
}

public sealed class GetScanStatusResult
{
    [JsonPropertyName("scanId")]
    public required string ScanId { get; init; }

    [JsonPropertyName("state")]
    public required string State { get; init; }

    [JsonPropertyName("rootNodeId")]
    public string? RootNodeId { get; init; }

    [JsonPropertyName("nodesIndexed")]
    public required int NodesIndexed { get; init; }

    [JsonPropertyName("allocatedBytes")]
    public required long AllocatedBytes { get; init; }

    [JsonPropertyName("error")]
    public string? Error { get; init; }
}

public sealed class ScanProgressEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = "ScanProgress";

    [JsonPropertyName("scanId")]
    public required string ScanId { get; init; }

    [JsonPropertyName("nodesIndexed")]
    public required int NodesIndexed { get; init; }

    [JsonPropertyName("allocatedBytes")]
    public required long AllocatedBytes { get; init; }

    [JsonPropertyName("currentPath")]
    public string? CurrentPath { get; init; }
}

public sealed class ScanCompleteEvent
{
    [JsonPropertyName("type")]
    public string Type { get; } = "ScanComplete";

    [JsonPropertyName("scanId")]
    public required string ScanId { get; init; }

    [JsonPropertyName("cancelled")]
    public required bool Cancelled { get; init; }

    [JsonPropertyName("nodesIndexed")]
    public required int NodesIndexed { get; init; }

    [JsonPropertyName("allocatedBytes")]
    public required long AllocatedBytes { get; init; }

    [JsonPropertyName("error")]
    public string? Error { get; init; }
}
