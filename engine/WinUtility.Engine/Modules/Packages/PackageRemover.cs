using System.Diagnostics;
using System.Runtime.InteropServices;
using WinUtility.Engine.Core.Ipc.JsonRpc;

namespace WinUtility.Engine.Modules.Packages;

/// <summary>
/// Complete removal: all users, deprovision from the image, disable reinstatement tasks.
/// Requires an elevated process on Windows.
/// </summary>
public sealed class PackageRemover
{
    public static async Task<RemoveCompletelyResult> RemoveAsync(
        string packageId,
        Func<string, string, Task> onProgress,
        CancellationToken cancellationToken)
    {
        if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            throw JsonRpcException.InvalidState("Package removal requires Windows.");
        }

        if (!Environment.IsPrivilegedProcess)
        {
            throw new JsonRpcException(
                JsonRpcErrorCodes.ElevationRequired,
                "Complete package removal must run in an elevated engine instance.");
        }

        var steps = new List<RemovalStepDto>();
        string family = packageId.Contains('_', StringComparison.Ordinal)
            ? packageId[..packageId.IndexOf('_', StringComparison.Ordinal)]
            : packageId;

        await onProgress("removeUsers", "Removing the package for all existing users.").ConfigureAwait(false);
        bool removedUsers = await RunAsync(
                $"Get-AppxPackage -AllUsers -Name '{family}*' | Remove-AppxPackage -AllUsers",
                cancellationToken)
            .ConfigureAwait(false);
        steps.Add(new RemovalStepDto
        {
            Name = "removeForAllUsers",
            Succeeded = removedUsers,
            Detail = removedUsers ? "Removed for all users." : "Remove-AppxPackage -AllUsers failed.",
        });

        await onProgress("deprovision", "Deprovisioning the package from the system image.").ConfigureAwait(false);
        bool deprovisioned = await RunAsync(
                $"Get-AppxProvisionedPackage -Online | Where-Object {{ $_.DisplayName -like '{family}*' -or $_.PackageName -like '{family}*' }} | Remove-AppxProvisionedPackage -Online",
                cancellationToken)
            .ConfigureAwait(false);
        steps.Add(new RemovalStepDto
        {
            Name = "deprovision",
            Succeeded = deprovisioned,
            Detail = deprovisioned ? "Removed from the provisioned image." : "Deprovision failed.",
        });

        await onProgress("disableReinstatement", "Disabling scheduled tasks that reinstate the package.").ConfigureAwait(false);
        bool disabled = await RunAsync(
                $"Get-ScheduledTask | Where-Object {{ $_.TaskName -like '*{family}*' }} | Disable-ScheduledTask",
                cancellationToken)
            .ConfigureAwait(false);
        steps.Add(new RemovalStepDto
        {
            Name = "disableReinstatement",
            Succeeded = disabled,
            Detail = disabled ? "Matching scheduled tasks disabled (if any)." : "Could not disable reinstatement tasks.",
        });

        return new RemoveCompletelyResult
        {
            PackageId = packageId,
            RemovedForUsers = removedUsers,
            Deprovisioned = deprovisioned,
            ReinstatementDisabled = disabled,
            Steps = steps,
        };
    }

    private static async Task<bool> RunAsync(string command, CancellationToken cancellationToken)
    {
        try
        {
            using var process = Process.Start(new ProcessStartInfo
            {
                FileName = "powershell.exe",
                Arguments = "-NoProfile -NonInteractive -Command " + command,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true,
            });
            if (process is null)
            {
                return false;
            }

            await process.WaitForExitAsync(cancellationToken).ConfigureAwait(false);
            return process.ExitCode == 0;
        }
        catch
        {
            return false;
        }
    }
}
