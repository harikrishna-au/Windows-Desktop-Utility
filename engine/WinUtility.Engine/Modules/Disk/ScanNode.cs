namespace WinUtility.Engine.Modules.Disk;

/// <summary>
/// One entry in the in-engine scan tree. The UI never receives a full tree — only pages of
/// children for a single parent — so this structure can hold a million nodes without crossing IPC.
/// </summary>
public sealed class ScanNode
{
    public required string Id { get; init; }

    public string? ParentId { get; init; }

    public required string Name { get; init; }

    public required string Path { get; init; }

    public required bool IsDirectory { get; init; }

    /// <summary>On-disk allocation in bytes. Folders sum their descendants as the walk finishes.</summary>
    public long AllocatedBytes { get; set; }

    public long FileCount { get; set; }

    public long DirectoryCount { get; set; }

    public List<ScanNode> Children { get; } = [];

    public bool ChildrenComplete { get; set; }
}
