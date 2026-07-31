namespace WinUtility.Engine.Modules.Packages;

/// <summary>
/// Deterministic packages for non-Windows hosts and unit tests. Display names are user-facing;
/// package IDs stay out of the primary list UI.
/// </summary>
public sealed class FixturePackageEnumerator : IPackageEnumerator
{
    public Task<IReadOnlyList<PackageRecord>> EnumerateAsync(CancellationToken cancellationToken)
    {
        IReadOnlyList<PackageRecord> packages =
        [
            new()
            {
                PackageId = "Microsoft.MicrosoftSolitaireCollection_8wekyb3d8bbwe",
                DisplayName = "Solitaire",
                Description = "Classic card games from Microsoft.",
                InstallScope = InstallScope.Both,
                Publisher = "Microsoft Corporation",
                Version = "4.22.0.0",
            },
            new()
            {
                PackageId = "Clipchamp.Clipchamp_yxz26nhyzhsrt",
                DisplayName = "Clipchamp",
                Description = "Video editor bundled with Windows.",
                InstallScope = InstallScope.Both,
                Publisher = "Microsoft Corporation",
                Version = "3.1.0.0",
            },
            new()
            {
                PackageId = "Microsoft.BingNews_8wekyb3d8bbwe",
                DisplayName = "News",
                Description = "News and weather headlines.",
                InstallScope = InstallScope.Provisioned,
                Publisher = "Microsoft Corporation",
                Version = "1.0.0.0",
            },
            new()
            {
                PackageId = "Microsoft.WindowsCalculator_8wekyb3d8bbwe",
                DisplayName = "Calculator",
                Description = "Perform calculations and conversions.",
                InstallScope = InstallScope.Both,
                Publisher = "Microsoft Corporation",
                Version = "11.0.0.0",
            },
            new()
            {
                PackageId = "Microsoft.ZuneMusic_8wekyb3d8bbwe",
                DisplayName = "Media Player",
                Description = "Play audio and video files.",
                InstallScope = InstallScope.PerUser,
                Publisher = "Microsoft Corporation",
                Version = "11.0.0.0",
            },
            new()
            {
                PackageId = "Microsoft.BingWeather_8wekyb3d8bbwe",
                DisplayName = "Weather",
                Description = "Local forecasts and maps.",
                InstallScope = InstallScope.Provisioned,
                Publisher = "Microsoft Corporation",
                Version = "4.53.0.0",
            },
            new()
            {
                PackageId = "Microsoft.Todos_8wekyb3d8bbwe",
                DisplayName = "To Do",
                Description = "Task lists synced across devices.",
                InstallScope = InstallScope.PerUser,
                Publisher = "Microsoft Corporation",
                Version = "2.114.0.0",
            },
            new()
            {
                PackageId = "Microsoft.MicrosoftStickyNotes_8wekyb3d8bbwe",
                DisplayName = "Sticky Notes",
                Description = "Quick notes on the desktop.",
                InstallScope = InstallScope.PerUser,
                Publisher = "Microsoft Corporation",
                Version = "6.0.0.0",
            },
        ];

        return Task.FromResult(packages);
    }
}
