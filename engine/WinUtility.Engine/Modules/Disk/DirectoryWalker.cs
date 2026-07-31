namespace WinUtility.Engine.Modules.Disk;

/// <summary>
/// Unelevated recursive walk. Satisfies §2.3 (scanning must not require elevation). Slower than
/// reading the NTFS MFT directly, which is the documented T2 trade-off.
/// </summary>
public sealed class DirectoryWalker
{
    public static async Task WalkAsync(
        ScanTree tree,
        ScanNode directory,
        Action<int, long, string?> onProgress,
        CancellationToken cancellationToken)
    {
        var stack = new Stack<ScanNode>();
        stack.Push(directory);
        int visited = 0;

        while (stack.Count > 0)
        {
            cancellationToken.ThrowIfCancellationRequested();
            ScanNode current = stack.Pop();

            IEnumerable<FileSystemInfo> entries;
            try
            {
                var info = new DirectoryInfo(current.Path);
                entries = info.EnumerateFileSystemInfos("*", new EnumerationOptions
                {
                    IgnoreInaccessible = true,
                    RecurseSubdirectories = false,
                    AttributesToSkip = FileAttributes.ReparsePoint,
                });
            }
            catch (Exception ex) when (ex is UnauthorizedAccessException or DirectoryNotFoundException or IOException)
            {
                current.ChildrenComplete = true;
                continue;
            }

            var childDirs = new List<ScanNode>();
            foreach (FileSystemInfo entry in entries)
            {
                cancellationToken.ThrowIfCancellationRequested();
                visited++;

                if (entry is DirectoryInfo)
                {
                    ScanNode child = tree.AddChild(current, entry.Name, entry.FullName, isDirectory: true, allocatedBytes: 0);
                    childDirs.Add(child);
                }
                else if (entry is FileInfo file)
                {
                    long size = SafeAllocatedBytes(file);
                    tree.AddChild(current, file.Name, file.FullName, isDirectory: false, allocatedBytes: size);
                }

                if (visited % 250 == 0)
                {
                    onProgress(visited, tree.TotalAllocatedBytes, current.Path);
                    // Yield so heartbeats and cancel can run on the same process.
                    await Task.Yield();
                }
            }

            // Depth-first: push children in reverse so the first child is walked first.
            for (int i = childDirs.Count - 1; i >= 0; i--)
            {
                stack.Push(childDirs[i]);
            }

            // Roll up leaves immediately; parents roll up when their subtree finishes via a second pass.
            if (childDirs.Count == 0)
            {
                ScanTree.Rollup(current);
            }
        }

        RollupAll(tree);
        onProgress(visited, tree.TotalAllocatedBytes, directory.Path);
    }

    private static void RollupAll(ScanTree tree)
    {
        if (tree.Root is null)
        {
            return;
        }

        void Visit(ScanNode node)
        {
            if (!node.IsDirectory)
            {
                return;
            }

            foreach (ScanNode child in node.Children)
            {
                Visit(child);
            }

            ScanTree.Rollup(node);
        }

        Visit(tree.Root);
    }

    private static long SafeAllocatedBytes(FileInfo file)
    {
        try
        {
            return file.Length;
        }
        catch (Exception ex) when (ex is UnauthorizedAccessException or IOException)
        {
            return 0;
        }
    }
}
