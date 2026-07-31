using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Security.Cryptography;

namespace WinUtility.Engine.Modules.Files;

public sealed record PreparedFile(
    string Path,
    long SizeBytes,
    bool Accessible,
    string? LockHolder,
    string? Error);

public sealed record DeleteFileOutcome(
    string Path,
    bool Succeeded,
    string? Error,
    int PassesCompleted);

/// <summary>
/// Multi-pass overwrite then unlink. Locked files are reported with a holder name when the OS
/// can provide one — never silently skipped.
/// </summary>
public sealed class SecureDeleteService
{
    private static readonly byte[] PassPatterns = [0x00, 0xFF];

    public static IReadOnlyList<PreparedFile> Prepare(IEnumerable<string> paths)
    {
        var result = new List<PreparedFile>();
        foreach (string raw in paths.Distinct(StringComparer.OrdinalIgnoreCase))
        {
            string path = Path.GetFullPath(raw);
            if (!File.Exists(path))
            {
                result.Add(new PreparedFile(path, 0, false, null, "File not found."));
                continue;
            }

            try
            {
                var info = new FileInfo(path);
                using FileStream stream = new(
                    path,
                    FileMode.Open,
                    FileAccess.ReadWrite,
                    FileShare.None);
                result.Add(new PreparedFile(path, info.Length, true, null, null));
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                result.Add(new PreparedFile(path, 0, false, FindLockHolder(path), ex.Message));
            }
        }

        return result;
    }

    public static async Task<IReadOnlyList<DeleteFileOutcome>> ExecuteAsync(
        IEnumerable<string> paths,
        Action<string, int, int> onProgress,
        CancellationToken cancellationToken)
    {
        var outcomes = new List<DeleteFileOutcome>();
        foreach (string raw in paths)
        {
            cancellationToken.ThrowIfCancellationRequested();
            string path = Path.GetFullPath(raw);
            try
            {
                int passes = await OverwriteAndDeleteAsync(path, onProgress, cancellationToken).ConfigureAwait(false);
                outcomes.Add(new DeleteFileOutcome(path, true, null, passes));
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or DirectoryNotFoundException)
            {
                outcomes.Add(new DeleteFileOutcome(path, false, ex.Message, 0));
            }
        }

        return outcomes;
    }

    private static async Task<int> OverwriteAndDeleteAsync(
        string path,
        Action<string, int, int> onProgress,
        CancellationToken cancellationToken)
    {
        var info = new FileInfo(path);
        long length = info.Length;
        const int bufferSize = 1024 * 1024;
        byte[] buffer = new byte[bufferSize];
        int passes = PassPatterns.Length + 1;

        await using (var stream = new FileStream(
            path,
            FileMode.Open,
            FileAccess.Write,
            FileShare.None,
            bufferSize,
            FileOptions.SequentialScan))
        {
            for (int pass = 0; pass < PassPatterns.Length; pass++)
            {
                cancellationToken.ThrowIfCancellationRequested();
                Array.Fill(buffer, PassPatterns[pass]);
                stream.Position = 0;
                long remaining = length;
                while (remaining > 0)
                {
                    int chunk = (int)Math.Min(buffer.Length, remaining);
                    await stream.WriteAsync(buffer.AsMemory(0, chunk), cancellationToken).ConfigureAwait(false);
                    remaining -= chunk;
                }

                await stream.FlushAsync(cancellationToken).ConfigureAwait(false);
                onProgress(path, pass + 1, passes);
            }

            // Final random pass.
            stream.Position = 0;
            long left = length;
            while (left > 0)
            {
                cancellationToken.ThrowIfCancellationRequested();
                int chunk = (int)Math.Min(buffer.Length, left);
                RandomNumberGenerator.Fill(buffer.AsSpan(0, chunk));
                await stream.WriteAsync(buffer.AsMemory(0, chunk), cancellationToken).ConfigureAwait(false);
                left -= chunk;
            }

            await stream.FlushAsync(cancellationToken).ConfigureAwait(false);
            onProgress(path, passes, passes);
        }

        File.Delete(path);
        return passes;
    }

    private static string? FindLockHolder(string path)
    {
        if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            return null;
        }

        try
        {
            using var process = Process.Start(new ProcessStartInfo
            {
                FileName = "lsof",
                Arguments = $"-t \"{path}\"",
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true,
            });
            if (process is null)
            {
                return null;
            }

            string output = process.StandardOutput.ReadToEnd().Trim();
            process.WaitForExit(2000);
            if (string.IsNullOrWhiteSpace(output))
            {
                return null;
            }

            string pid = output.Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)[0];
            try
            {
                using var holder = Process.GetProcessById(int.Parse(pid, System.Globalization.CultureInfo.InvariantCulture));
                return holder.ProcessName;
            }
            catch
            {
                return "pid " + pid;
            }
        }
        catch
        {
            return null;
        }
    }
}
