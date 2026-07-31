using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace WinUtility.Engine.Modules.Packages;

/// <summary>
/// Enumerates AppX/MSIX packages on Windows via PowerShell. Off Windows this type is never
/// constructed — <see cref="PackagesModule"/> selects the fixture enumerator instead.
/// </summary>
public sealed class WindowsPackageEnumerator : IPackageEnumerator
{
    public async Task<IReadOnlyList<PackageRecord>> EnumerateAsync(CancellationToken cancellationToken)
    {
        if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            return await new FixturePackageEnumerator().EnumerateAsync(cancellationToken).ConfigureAwait(false);
        }

        // Present packages for the current user.
        List<PackageRecord> perUser = await QueryAsync(
                "Get-AppxPackage | Select-Object Name, PackageFullName, Publisher, Version | ConvertTo-Json -Compress",
                InstallScope.PerUser,
                cancellationToken)
            .ConfigureAwait(false);

        // Provisioned packages in the system image (affects new profiles).
        List<PackageRecord> provisioned = await QueryAsync(
                "Get-AppxProvisionedPackage -Online | Select-Object DisplayName, PackageName, PublisherId | ConvertTo-Json -Compress",
                InstallScope.Provisioned,
                cancellationToken)
            .ConfigureAwait(false);

        return MergeScopes(perUser, provisioned);
    }

    private static async Task<List<PackageRecord>> QueryAsync(
        string command,
        InstallScope scope,
        CancellationToken cancellationToken)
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
                return [];
            }

            string json = await process.StandardOutput.ReadToEndAsync(cancellationToken).ConfigureAwait(false);
            await process.WaitForExitAsync(cancellationToken).ConfigureAwait(false);
            if (process.ExitCode != 0 || string.IsNullOrWhiteSpace(json))
            {
                return [];
            }

            return Parse(json, scope);
        }
        catch (Exception)
        {
            return [];
        }
    }

    private static List<PackageRecord> Parse(string json, InstallScope scope)
    {
        using JsonDocument doc = JsonDocument.Parse(json);
        var list = new List<PackageRecord>();
        if (doc.RootElement.ValueKind == JsonValueKind.Array)
        {
            foreach (JsonElement el in doc.RootElement.EnumerateArray())
            {
                Add(list, el, scope);
            }
        }
        else if (doc.RootElement.ValueKind == JsonValueKind.Object)
        {
            Add(list, doc.RootElement, scope);
        }

        return list;
    }

    private static void Add(List<PackageRecord> list, JsonElement el, InstallScope scope)
    {
        string? id = el.TryGetProperty("PackageFullName", out JsonElement pfn) ? pfn.GetString()
            : el.TryGetProperty("PackageName", out JsonElement pn) ? pn.GetString()
            : el.TryGetProperty("Name", out JsonElement n) ? n.GetString()
            : null;
        if (string.IsNullOrWhiteSpace(id))
        {
            return;
        }

        string display = el.TryGetProperty("DisplayName", out JsonElement dn) && dn.GetString() is { Length: > 0 } d
            ? d
            : el.TryGetProperty("Name", out JsonElement name) && name.GetString() is { Length: > 0 } nm
                ? nm
                : id;

        list.Add(new PackageRecord
        {
            PackageId = id,
            DisplayName = display,
            Description = null,
            InstallScope = scope,
            Publisher = el.TryGetProperty("Publisher", out JsonElement pub) ? pub.GetString()
                : el.TryGetProperty("PublisherId", out JsonElement pid) ? pid.GetString() : null,
            Version = el.TryGetProperty("Version", out JsonElement ver) ? ver.ToString() : null,
        });
    }

    private static List<PackageRecord> MergeScopes(
        List<PackageRecord> perUser,
        List<PackageRecord> provisioned)
    {
        var byFamily = new Dictionary<string, PackageRecord>(StringComparer.OrdinalIgnoreCase);

        static string Family(string packageId)
        {
            int under = packageId.IndexOf('_', StringComparison.Ordinal);
            return under > 0 ? packageId[..under] : packageId;
        }

        foreach (PackageRecord p in perUser)
        {
            byFamily[Family(p.PackageId)] = p;
        }

        foreach (PackageRecord p in provisioned)
        {
            string family = Family(p.PackageId);
            if (byFamily.TryGetValue(family, out PackageRecord? existing))
            {
                byFamily[family] = new PackageRecord
                {
                    PackageId = existing.PackageId,
                    DisplayName = existing.DisplayName,
                    Description = existing.Description,
                    InstallScope = InstallScope.Both,
                    Publisher = existing.Publisher ?? p.Publisher,
                    Version = existing.Version,
                };
            }
            else
            {
                byFamily[family] = p;
            }
        }

        return byFamily.Values.OrderBy(p => p.DisplayName, StringComparer.OrdinalIgnoreCase).ToList();
    }
}
