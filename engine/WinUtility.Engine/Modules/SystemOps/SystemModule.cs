using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;
using WinUtility.Engine.Modules.Elevation;

namespace WinUtility.Engine.Modules.SystemOps;

public sealed class SystemModule
{
    public void RegisterInto(RpcRouter router)
    {
        ArgumentNullException.ThrowIfNull(router);
        router.Register(EngineMethods.CreateRestorePoint, CreateRestorePointAsync);
    }

    private async ValueTask<JsonElement> CreateRestorePointAsync(
        RpcRequestContext context,
        CancellationToken cancellationToken)
    {
        CreateRestorePointParams request = context.BindParams(EngineJson.Context.CreateRestorePointParams);
        string description = string.IsNullOrWhiteSpace(request.Description)
            ? "Strata — before package removal"
            : request.Description!;

        await ElevationBroker.EnsureElevatedOrThrowAsync(cancellationToken).ConfigureAwait(false);

        CreateRestorePointResult result = await RestorePointService.CreateAsync(
                description,
                async (phase, message, percent) =>
                {
                    await context.NotifyAsync(
                            new RestorePointProgressEvent
                            {
                                Phase = phase,
                                Message = message,
                                Percent = percent,
                            },
                            EngineJson.Context.RestorePointProgressEvent,
                            CancellationToken.None)
                        .ConfigureAwait(false);
                },
                cancellationToken)
            .ConfigureAwait(false);

        return RpcRequestContext.Ok(result, EngineJson.Context.CreateRestorePointResult);
    }
}
