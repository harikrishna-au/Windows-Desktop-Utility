using System.Diagnostics;
using System.Runtime.InteropServices;
using WinUtility.Engine.Core.Ipc.JsonRpc;

namespace WinUtility.Engine.Modules.Elevation;

/// <summary>
/// Spawns an elevated engine one-shot over a named pipe. The UI never opens the pipe — only this
/// unelevated engine does, keeping Win32 out of Flutter.
/// </summary>
public static class ElevationBroker
{
    public static Task EnsureElevatedOrThrowAsync(CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();

        if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            throw JsonRpcException.InvalidState("Elevation is only available on Windows.");
        }

        if (Environment.IsPrivilegedProcess)
        {
            return Task.CompletedTask;
        }

        throw new JsonRpcException(
            JsonRpcErrorCodes.ElevationRequired,
            "This operation requires an elevated engine instance. Decline the UAC prompt to cancel and return to the previous state.");
    }

    /// <summary>
    /// Windows-only path for future use: start this executable elevated with a pipe endpoint.
    /// Callers that need a live elevated session will wire this in on the VM.
    /// </summary>
    public static ProcessStartInfo BuildElevatedStartInfo(string pipeName)
    {
        string exe = Environment.ProcessPath
            ?? throw new InvalidOperationException("Cannot locate the current engine executable.");
        return new ProcessStartInfo
        {
            FileName = exe,
            Arguments = $"--transport pipe --pipe-name {pipeName} --idle-timeout-ms 120000",
            UseShellExecute = true,
            Verb = "runas",
        };
    }
}
