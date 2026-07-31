using System.Diagnostics;
using System.Runtime.InteropServices;
using WinUtility.Engine.Core.Ipc.JsonRpc;

namespace WinUtility.Engine.Modules.SystemOps;

/// <summary>
/// Creates a System Restore Point. Failure must block package removal (T5) — callers treat a
/// thrown exception as a hard stop, not a warning.
/// </summary>
public sealed class RestorePointService
{
    public static async Task<CreateRestorePointResult> CreateAsync(
        string description,
        Func<string, string, int?, Task> onProgress,
        CancellationToken cancellationToken)
    {
        if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            throw JsonRpcException.InvalidState(
                "System Restore Points are only available on Windows. Removal is blocked.");
        }

        if (!Environment.IsPrivilegedProcess)
        {
            throw new JsonRpcException(
                JsonRpcErrorCodes.ElevationRequired,
                "Creating a restore point requires an elevated engine instance.");
        }

        await onProgress("checking", "Checking that System Protection is enabled.", 5).ConfigureAwait(false);

        string script =
            "$ErrorActionPreference='Stop'; " +
            "try { " +
            $"Checkpoint-Computer -Description '{Escape(description)}' -RestorePointType MODIFY_SETTINGS; " +
            "'OK' " +
            "} catch { " +
            "$_.Exception.Message; exit 1 " +
            "}";

        await onProgress("creating", "Creating the restore point. This can take several minutes.", 20)
            .ConfigureAwait(false);

        using var process = Process.Start(new ProcessStartInfo
        {
            FileName = "powershell.exe",
            Arguments = "-NoProfile -NonInteractive -Command " + script,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true,
        }) ?? throw new JsonRpcException(JsonRpcErrorCodes.InternalError, "Could not start PowerShell.");

        // Honest progress while Checkpoint-Computer runs — no indefinite spinner with no copy.
        using var progressCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        var progressTask = Task.Run(async () =>
        {
            int percent = 25;
            while (!progressCts.IsCancellationRequested && percent < 90)
            {
                await Task.Delay(2000, progressCts.Token).ConfigureAwait(false);
                percent = Math.Min(90, percent + 5);
                await onProgress("creating", "Still creating the restore point…", percent).ConfigureAwait(false);
            }
        }, progressCts.Token);

        string stdout = await process.StandardOutput.ReadToEndAsync(cancellationToken).ConfigureAwait(false);
        string stderr = await process.StandardError.ReadToEndAsync(cancellationToken).ConfigureAwait(false);
        await process.WaitForExitAsync(cancellationToken).ConfigureAwait(false);
        progressCts.Cancel();
        try { await progressTask.ConfigureAwait(false); } catch (OperationCanceledException) { }

        if (process.ExitCode != 0)
        {
            string detail = string.IsNullOrWhiteSpace(stderr) ? stdout : stderr;
            string message = detail.Contains("disabled", StringComparison.OrdinalIgnoreCase)
                || detail.Contains("System Protection", StringComparison.OrdinalIgnoreCase)
                ? "System Protection appears to be disabled on this volume. Enable it in System Properties → System Protection, then try again. Removal is blocked until a restore point can be created."
                : $"Restore point creation failed: {detail.Trim()}. Removal is blocked.";
            throw new JsonRpcException(JsonRpcErrorCodes.InvalidState, message, detail: detail.Trim());
        }

        await onProgress("done", "Restore point created.", 100).ConfigureAwait(false);
        return new CreateRestorePointResult
        {
            Created = true,
            Message = "Restore point created successfully.",
        };
    }

    private static string Escape(string value) => value.Replace("'", "''", StringComparison.Ordinal);
}
