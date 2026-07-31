using System.Globalization;
using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;

namespace WinUtility.Engine.Modules.Disk;

/// <summary>
/// <c>disk.*</c> — volume enumeration and paged tree scanning. The full tree stays in this process;
/// the UI asks for children of one node at a time.
/// </summary>
public sealed class DiskModule
{
    private readonly object _gate = new();
    private ScanSession? _active;

    public void RegisterInto(RpcRouter router)
    {
        ArgumentNullException.ThrowIfNull(router);
        router
            .Register(EngineMethods.EnumerateVolumes, EnumerateVolumesAsync)
            .Register(EngineMethods.StartScan, StartScanAsync)
            .Register(EngineMethods.CancelScan, CancelScanAsync)
            .Register(EngineMethods.GetChildren, GetChildrenAsync)
            .Register(EngineMethods.GetScanStatus, GetScanStatusAsync);
    }

    private ValueTask<JsonElement> EnumerateVolumesAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        var volumes = new List<VolumeInfoDto>();
        foreach (DriveInfo drive in DriveInfo.GetDrives())
        {
            cancellationToken.ThrowIfCancellationRequested();
            try
            {
                if (!drive.IsReady)
                {
                    continue;
                }

                volumes.Add(new VolumeInfoDto
                {
                    Id = drive.Name,
                    Path = drive.RootDirectory.FullName,
                    Label = string.IsNullOrWhiteSpace(drive.VolumeLabel) ? drive.Name : drive.VolumeLabel,
                    TotalBytes = drive.TotalSize,
                    FreeBytes = drive.TotalFreeSpace,
                    Format = drive.DriveFormat,
                });
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                // Skip volumes the unelevated process cannot read.
            }
        }

        return ValueTask.FromResult(
            RpcRequestContext.Ok(new EnumerateVolumesResult { Volumes = volumes }, EngineJson.Context.EnumerateVolumesResult));
    }

    private ValueTask<JsonElement> StartScanAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        StartScanParams request = context.BindParams(EngineJson.Context.StartScanParams);
        if (string.IsNullOrWhiteSpace(request.Path))
        {
            throw JsonRpcException.InvalidParams("'path' is required.");
        }

        string path = Path.GetFullPath(request.Path);
        if (!Directory.Exists(path))
        {
            throw new JsonRpcException(JsonRpcErrorCodes.PathNotFound, $"Directory not found: {path}");
        }

        lock (_gate)
        {
            if (_active is { State: ScanState.Running })
            {
                throw new JsonRpcException(
                    JsonRpcErrorCodes.OperationInProgress,
                    "A scan is already running. Cancel it before starting another.");
            }
        }

        var tree = new ScanTree();
        ScanNode root = tree.CreateRoot(path);
        string scanId = "scan-" + Guid.NewGuid().ToString("N", CultureInfo.InvariantCulture)[..12];
        var linked = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        var session = new ScanSession(scanId, tree, root.Id, linked);

        lock (_gate)
        {
            _active = session;
        }

        // Walk in the background relative to the RPC reply: startScan returns immediately so the
        // UI can subscribe to progress and page children while the walk continues.
        _ = Task.Run(() => RunWalkAsync(context, session), CancellationToken.None);

        return ValueTask.FromResult(RpcRequestContext.Ok(
            new StartScanResult { ScanId = scanId, RootNodeId = root.Id },
            EngineJson.Context.StartScanResult));
    }

    private static async Task RunWalkAsync(RpcRequestContext context, ScanSession session)
    {
        try
        {
            await DirectoryWalker.WalkAsync(
                    session.Tree,
                    session.Tree.Root!,
                    onProgress: (nodes, bytes, current) =>
                    {
                        session.NodesIndexed = nodes;
                        context.NotifyAsync(
                            new ScanProgressEvent
                            {
                                ScanId = session.ScanId,
                                NodesIndexed = nodes,
                                AllocatedBytes = bytes,
                                CurrentPath = current,
                            },
                            EngineJson.Context.ScanProgressEvent,
                            CancellationToken.None).AsTask().GetAwaiter().GetResult();
                    },
                    session.Cts.Token)
                .ConfigureAwait(false);

            session.State = ScanState.Completed;
            await context.NotifyAsync(
                    new ScanCompleteEvent
                    {
                        ScanId = session.ScanId,
                        Cancelled = false,
                        NodesIndexed = session.Tree.NodeCount,
                        AllocatedBytes = session.Tree.TotalAllocatedBytes,
                    },
                    EngineJson.Context.ScanCompleteEvent,
                    CancellationToken.None)
                .ConfigureAwait(false);
        }
        catch (OperationCanceledException)
        {
            session.State = ScanState.Cancelled;
            await context.NotifyAsync(
                    new ScanCompleteEvent
                    {
                        ScanId = session.ScanId,
                        Cancelled = true,
                        NodesIndexed = session.Tree.NodeCount,
                        AllocatedBytes = session.Tree.TotalAllocatedBytes,
                    },
                    EngineJson.Context.ScanCompleteEvent,
                    CancellationToken.None)
                .ConfigureAwait(false);
        }
        catch (Exception ex)
        {
            session.State = ScanState.Failed;
            session.Error = ex.Message;
            await context.NotifyAsync(
                    new ScanCompleteEvent
                    {
                        ScanId = session.ScanId,
                        Cancelled = false,
                        NodesIndexed = session.Tree.NodeCount,
                        AllocatedBytes = session.Tree.TotalAllocatedBytes,
                        Error = ex.Message,
                    },
                    EngineJson.Context.ScanCompleteEvent,
                    CancellationToken.None)
                .ConfigureAwait(false);
        }
    }

    private ValueTask<JsonElement> CancelScanAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        CancelScanParams request = context.BindParams(EngineJson.Context.CancelScanParams);
        lock (_gate)
        {
            if (_active is null || (!string.IsNullOrWhiteSpace(request.ScanId) && _active.ScanId != request.ScanId))
            {
                return ValueTask.FromResult(
                    RpcRequestContext.Ok(new CancelScanResult { Cancelled = false }, EngineJson.Context.CancelScanResult));
            }

            _active.Cts.Cancel();
        }

        return ValueTask.FromResult(
            RpcRequestContext.Ok(new CancelScanResult { Cancelled = true }, EngineJson.Context.CancelScanResult));
    }

    private ValueTask<JsonElement> GetChildrenAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        GetChildrenParams request = context.BindParams(EngineJson.Context.GetChildrenParams);
        ScanSession session = RequireSession(request.ScanId);
        if (string.IsNullOrWhiteSpace(request.ParentId))
        {
            throw JsonRpcException.InvalidParams("'parentId' is required.");
        }

        if (!session.Tree.TryGet(request.ParentId, out ScanNode? parent) || parent is null)
        {
            throw new JsonRpcException(JsonRpcErrorCodes.PathNotFound, $"Unknown node '{request.ParentId}'.");
        }

        int offset = Math.Max(0, request.Offset ?? 0);
        int limit = request.Limit ?? 100;
        string sortBy = string.IsNullOrWhiteSpace(request.SortBy) ? "size" : request.SortBy;
        bool descending = request.Descending ?? true;

        IReadOnlyList<ScanNode> page = session.Tree.GetChildren(request.ParentId, offset, limit, sortBy, descending);
        var children = page.Select(n => new ScanNodeDto
        {
            Id = n.Id,
            ParentId = n.ParentId,
            Name = n.Name,
            Path = n.Path,
            IsDirectory = n.IsDirectory,
            AllocatedBytes = n.AllocatedBytes,
            FileCount = n.FileCount,
            ChildCount = n.Children.Count,
        }).ToList();

        return ValueTask.FromResult(RpcRequestContext.Ok(
            new GetChildrenResult
            {
                ParentId = request.ParentId,
                TotalChildren = parent.Children.Count,
                Offset = offset,
                Children = children,
            },
            EngineJson.Context.GetChildrenResult));
    }

    private ValueTask<JsonElement> GetScanStatusAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        GetScanStatusParams request = context.BindParams(EngineJson.Context.GetScanStatusParams);
        ScanSession session = RequireSession(request.ScanId);
        return ValueTask.FromResult(RpcRequestContext.Ok(
            new GetScanStatusResult
            {
                ScanId = session.ScanId,
                State = session.State.ToString().ToLowerInvariant(),
                RootNodeId = session.RootNodeId,
                NodesIndexed = session.Tree.NodeCount,
                AllocatedBytes = session.Tree.TotalAllocatedBytes,
                Error = session.Error,
            },
            EngineJson.Context.GetScanStatusResult));
    }

    private ScanSession RequireSession(string? scanId)
    {
        lock (_gate)
        {
            if (_active is null)
            {
                throw JsonRpcException.InvalidState("No scan is active.");
            }

            if (!string.IsNullOrWhiteSpace(scanId) && _active.ScanId != scanId)
            {
                throw JsonRpcException.InvalidState($"Unknown scanId '{scanId}'.");
            }

            return _active;
        }
    }

    private enum ScanState
    {
        Running,
        Completed,
        Cancelled,
        Failed,
    }

    private sealed class ScanSession
    {
        public ScanSession(string scanId, ScanTree tree, string rootNodeId, CancellationTokenSource cts)
        {
            ScanId = scanId;
            Tree = tree;
            RootNodeId = rootNodeId;
            Cts = cts;
            State = ScanState.Running;
        }

        public string ScanId { get; }
        public ScanTree Tree { get; }
        public string RootNodeId { get; }
        public CancellationTokenSource Cts { get; }
        public ScanState State { get; set; }
        public int NodesIndexed { get; set; }
        public string? Error { get; set; }
    }
}
