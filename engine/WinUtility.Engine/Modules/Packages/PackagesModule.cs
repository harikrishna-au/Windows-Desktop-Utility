using System.Runtime.InteropServices;
using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;
using WinUtility.Engine.Modules.Elevation;

namespace WinUtility.Engine.Modules.Packages;

public sealed class PackagesModule
{
    private readonly IPackageEnumerator _enumerator;
    public PackagesModule(IPackageEnumerator? enumerator = null)
    {
        _enumerator = enumerator ?? (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)
            ? new WindowsPackageEnumerator()
            : new FixturePackageEnumerator());
    }

    public void RegisterInto(RpcRouter router)
    {
        ArgumentNullException.ThrowIfNull(router);
        router
            .Register(EngineMethods.EnumeratePackages, EnumerateAsync)
            .Register(EngineMethods.RemovePackageCompletely, RemoveCompletelyAsync);
    }

    private async ValueTask<JsonElement> EnumerateAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        IReadOnlyList<PackageRecord> records = await _enumerator.EnumerateAsync(cancellationToken).ConfigureAwait(false);
        var packages = records.Select(r => new PackageDto
        {
            PackageId = r.PackageId,
            DisplayName = r.DisplayName,
            Description = r.Description,
            InstallScope = ScopeName(r.InstallScope),
            Publisher = r.Publisher,
            Version = r.Version,
        }).ToList();

        return RpcRequestContext.Ok(
            new EnumeratePackagesResult { Packages = packages },
            EngineJson.Context.EnumeratePackagesResult);
    }

    private async ValueTask<JsonElement> RemoveCompletelyAsync(
        RpcRequestContext context,
        CancellationToken cancellationToken)
    {
        RemoveCompletelyParams request = context.BindParams(EngineJson.Context.RemoveCompletelyParams);
        if (string.IsNullOrWhiteSpace(request.PackageId))
        {
            throw JsonRpcException.InvalidParams("'packageId' is required.");
        }

        // T5 hard gate: removal does not proceed without a restore point.
        if (request.RestorePointCreated != true)
        {
            throw JsonRpcException.InvalidState(
                "A System Restore Point must be created successfully before removal. Removal is blocked.");
        }

        await ElevationBroker.EnsureElevatedOrThrowAsync(cancellationToken).ConfigureAwait(false);

        RemoveCompletelyResult result = await PackageRemover.RemoveAsync(
                request.PackageId,
                async (step, message) =>
                {
                    await context.NotifyAsync(
                            new RemovalProgressEvent
                            {
                                PackageId = request.PackageId!,
                                Step = step,
                                Message = message,
                            },
                            EngineJson.Context.RemovalProgressEvent,
                            CancellationToken.None)
                        .ConfigureAwait(false);
                },
                cancellationToken)
            .ConfigureAwait(false);

        bool ok = result.RemovedForUsers && result.Deprovisioned;
        await context.NotifyAsync(
                new RemovalCompleteEvent
                {
                    PackageId = request.PackageId!,
                    Succeeded = ok,
                },
                EngineJson.Context.RemovalCompleteEvent,
                cancellationToken)
            .ConfigureAwait(false);

        return RpcRequestContext.Ok(result, EngineJson.Context.RemoveCompletelyResult);
    }

    private static string ScopeName(InstallScope scope) => scope switch
    {
        InstallScope.PerUser => "perUser",
        InstallScope.Provisioned => "provisioned",
        InstallScope.Both => "both",
        _ => "perUser",
    };
}
