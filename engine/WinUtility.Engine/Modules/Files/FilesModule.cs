using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;

namespace WinUtility.Engine.Modules.Files;

public sealed class FilesModule
{
    public void RegisterInto(RpcRouter router)
    {
        ArgumentNullException.ThrowIfNull(router);
        router
            .Register(EngineMethods.PrepareDelete, PrepareDeleteAsync)
            .Register(EngineMethods.ExecuteSecureDelete, ExecuteSecureDeleteAsync);
    }

    private ValueTask<JsonElement> PrepareDeleteAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        PrepareDeleteParams request = context.BindParams(EngineJson.Context.PrepareDeleteParams);
        if (request.Paths is null || request.Paths.Count == 0)
        {
            throw JsonRpcException.InvalidParams("'paths' must contain at least one path.");
        }

        IReadOnlyList<PreparedFile> prepared = SecureDeleteService.Prepare(request.Paths);
        var files = prepared.Select(p => new PreparedFileDto
        {
            Path = p.Path,
            SizeBytes = p.SizeBytes,
            Accessible = p.Accessible,
            LockHolder = p.LockHolder,
            Error = p.Error,
        }).ToList();

        return ValueTask.FromResult(RpcRequestContext.Ok(
            new PrepareDeleteResult
            {
                Files = files,
                ReadyCount = files.Count(f => f.Accessible),
                BlockedCount = files.Count(f => !f.Accessible),
            },
            EngineJson.Context.PrepareDeleteResult));
    }

    private async ValueTask<JsonElement> ExecuteSecureDeleteAsync(
        RpcRequestContext context,
        CancellationToken cancellationToken)
    {
        ExecuteSecureDeleteParams request = context.BindParams(EngineJson.Context.ExecuteSecureDeleteParams);
        if (request.Confirmed != true)
        {
            throw JsonRpcException.InvalidParams(
                "'confirmed' must be true. Secure delete requires an explicit confirmation step.");
        }

        if (request.Paths is null || request.Paths.Count == 0)
        {
            throw JsonRpcException.InvalidParams("'paths' must contain at least one path.");
        }

        // Only overwrite files that prepare said were accessible; blocked paths stay in the result.
        IReadOnlyList<PreparedFile> prepared = SecureDeleteService.Prepare(request.Paths);
        var ready = prepared.Where(p => p.Accessible).Select(p => p.Path).ToList();
        var blocked = prepared.Where(p => !p.Accessible)
            .Select(p => new DeleteOutcomeDto
            {
                Path = p.Path,
                Succeeded = false,
                Error = p.LockHolder is null
                    ? p.Error ?? "Not accessible."
                    : $"{p.Error} Held by {p.LockHolder}.",
                PassesCompleted = 0,
            })
            .ToList();

        IReadOnlyList<DeleteFileOutcome> executed = await SecureDeleteService.ExecuteAsync(
                ready,
                onProgress: (path, pass, total) =>
                {
                    context.NotifyAsync(
                        new DeletionProgressEvent { Path = path, Pass = pass, TotalPasses = total },
                        EngineJson.Context.DeletionProgressEvent,
                        CancellationToken.None).AsTask().GetAwaiter().GetResult();
                },
                cancellationToken)
            .ConfigureAwait(false);

        var outcomes = blocked.Concat(executed.Select(o => new DeleteOutcomeDto
        {
            Path = o.Path,
            Succeeded = o.Succeeded,
            Error = o.Error,
            PassesCompleted = o.PassesCompleted,
        })).ToList();

        int succeeded = outcomes.Count(o => o.Succeeded);
        int failed = outcomes.Count - succeeded;

        await context.NotifyAsync(
                new DeletionCompleteEvent { Succeeded = succeeded, Failed = failed },
                EngineJson.Context.DeletionCompleteEvent,
                cancellationToken)
            .ConfigureAwait(false);

        return RpcRequestContext.Ok(
            new ExecuteSecureDeleteResult { Outcomes = outcomes, Succeeded = succeeded, Failed = failed },
            EngineJson.Context.ExecuteSecureDeleteResult);
    }
}
