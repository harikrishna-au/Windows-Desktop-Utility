using WinUtility.Engine.Modules.Disk;

namespace WinUtility.Tests;

public sealed class DiskScanTests
{
    [Fact]
    public async Task WalkBuildsATreeAndGetChildrenReturnsABoundedPage()
    {
        string root = CreateFixtureTree();
        try
        {
            var tree = new ScanTree();
            ScanNode rootNode = tree.CreateRoot(root);
            await DirectoryWalker.WalkAsync(tree, rootNode, (_, _, _) => { }, CancellationToken.None);

            Assert.True(tree.NodeCount > 3);
            IReadOnlyList<ScanNode> page = tree.GetChildren(rootNode.Id, offset: 0, limit: 2, sortBy: "size", descending: true);
            Assert.True(page.Count <= 2);
            Assert.DoesNotContain(page, n => n.Id == rootNode.Id);

            // Paging must never return more than the limit — serialising the full tree is a fail.
            IReadOnlyList<ScanNode> oversized = tree.GetChildren(rootNode.Id, 0, 10_000, "size", true);
            Assert.True(oversized.Count <= 500);
        }
        finally
        {
            Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task CancelStopsTheWalk()
    {
        string root = CreateDeepFixture();
        try
        {
            var tree = new ScanTree();
            ScanNode rootNode = tree.CreateRoot(root);
            using var cts = new CancellationTokenSource();

            // Cancel from the first progress tick (every 250 entries). CancelAfter(ms) races the
            // walk on a fast disk and sometimes finishes before the timer fires.
            await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
                DirectoryWalker.WalkAsync(
                    tree,
                    rootNode,
                    (visited, _, _) =>
                    {
                        if (visited >= 250)
                        {
                            cts.Cancel();
                        }
                    },
                    cts.Token));

            // Deep fixture has 800+ files; a cancelled walk must stop short of the full tree.
            Assert.True(tree.NodeCount < 800);
        }
        finally
        {
            try { Directory.Delete(root, recursive: true); } catch { /* best effort */ }
        }
    }

    private static string CreateFixtureTree()
    {
        string root = Path.Combine(Path.GetTempPath(), "wu-scan-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(Path.Combine(root, "a"));
        Directory.CreateDirectory(Path.Combine(root, "b", "nested"));
        File.WriteAllText(Path.Combine(root, "a", "one.txt"), new string('x', 1024));
        File.WriteAllText(Path.Combine(root, "b", "two.txt"), new string('y', 4096));
        File.WriteAllText(Path.Combine(root, "b", "nested", "three.txt"), "z");
        return root;
    }

    private static string CreateDeepFixture()
    {
        string root = Path.Combine(Path.GetTempPath(), "wu-deep-" + Guid.NewGuid().ToString("N"));
        string current = root;
        for (int i = 0; i < 40; i++)
        {
            current = Path.Combine(current, $"d{i}");
            Directory.CreateDirectory(current);
            for (int j = 0; j < 20; j++)
            {
                File.WriteAllText(Path.Combine(current, $"f{j}.bin"), new string('a', 256));
            }
        }

        return root;
    }
}
