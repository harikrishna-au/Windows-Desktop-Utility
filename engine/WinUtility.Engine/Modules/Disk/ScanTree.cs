namespace WinUtility.Engine.Modules.Disk;

/// <summary>
/// In-memory tree for one scan. Queried by level; never serialised whole.
/// </summary>
public sealed class ScanTree
{
    private readonly Dictionary<string, ScanNode> _byId = new(StringComparer.Ordinal);
    private long _nextId = 1;

    public ScanNode? Root { get; private set; }

    public int NodeCount => _byId.Count;

    public long TotalAllocatedBytes => Root?.AllocatedBytes ?? 0;

    public ScanNode CreateRoot(string path)
    {
        var root = new ScanNode
        {
            Id = "n0",
            ParentId = null,
            Name = path.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar),
            Path = path,
            IsDirectory = true,
        };
        _byId[root.Id] = root;
        Root = root;
        return root;
    }

    public ScanNode AddChild(ScanNode parent, string name, string path, bool isDirectory, long allocatedBytes)
    {
        var node = new ScanNode
        {
            Id = "n" + Interlocked.Increment(ref _nextId).ToString(System.Globalization.CultureInfo.InvariantCulture),
            ParentId = parent.Id,
            Name = name,
            Path = path,
            IsDirectory = isDirectory,
            AllocatedBytes = allocatedBytes,
            FileCount = isDirectory ? 0 : 1,
        };
        parent.Children.Add(node);
        _byId[node.Id] = node;
        return node;
    }

    public bool TryGet(string id, out ScanNode? node) => _byId.TryGetValue(id, out node);

    public IReadOnlyList<ScanNode> GetChildren(
        string parentId,
        int offset,
        int limit,
        string sortBy,
        bool descending)
    {
        if (!_byId.TryGetValue(parentId, out ScanNode? parent))
        {
            return [];
        }

        IEnumerable<ScanNode> query = parent.Children;
        query = sortBy switch
        {
            "name" => descending
                ? query.OrderByDescending(n => n.Name, StringComparer.OrdinalIgnoreCase)
                : query.OrderBy(n => n.Name, StringComparer.OrdinalIgnoreCase),
            _ => descending
                ? query.OrderByDescending(n => n.AllocatedBytes).ThenBy(n => n.Name, StringComparer.OrdinalIgnoreCase)
                : query.OrderBy(n => n.AllocatedBytes).ThenBy(n => n.Name, StringComparer.OrdinalIgnoreCase),
        };

        return query.Skip(Math.Max(0, offset)).Take(Math.Clamp(limit, 1, 500)).ToList();
    }

    /// <summary>
    /// Rolls allocated sizes up the tree. Called after a directory's children are fully walked.
    /// </summary>
    public static void Rollup(ScanNode directory)
    {
        long bytes = 0;
        long files = 0;
        long dirs = 0;
        foreach (ScanNode child in directory.Children)
        {
            bytes += child.AllocatedBytes;
            files += child.FileCount;
            dirs += child.IsDirectory ? 1 + child.DirectoryCount : 0;
        }

        directory.AllocatedBytes = bytes;
        directory.FileCount = files;
        directory.DirectoryCount = dirs;
        directory.ChildrenComplete = true;
    }
}
