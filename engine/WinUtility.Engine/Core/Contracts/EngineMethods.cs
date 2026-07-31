namespace WinUtility.Engine.Core.Contracts;

/// <summary>
/// Method names as string constants so the engine, the tests and the Dart client cannot
/// drift apart through a typo.
/// </summary>
public static class EngineMethods
{
    public const string Handshake = "engine.handshake";
    public const string Ping = "engine.ping";
    public const string GetStatus = "engine.getStatus";
    public const string Echo = "engine.echo";
    public const string Shutdown = "engine.shutdown";

    public const string EnumerateVolumes = "disk.enumerateVolumes";
    public const string StartScan = "disk.startScan";
    public const string CancelScan = "disk.cancelScan";
    public const string GetChildren = "disk.getChildren";
    public const string GetScanStatus = "disk.getScanStatus";

    public const string PrepareDelete = "files.prepareDelete";
    public const string ExecuteSecureDelete = "files.executeSecureDelete";

    public const string EnumeratePackages = "packages.enumerate";
    public const string RemovePackageCompletely = "packages.removeCompletely";

    public const string CreateRestorePoint = "system.createRestorePoint";

    /// <summary>Single server-to-client notification method; the payload's <c>type</c> discriminates.</summary>
    public const string Event = "engine.event";

    /// <summary>Reserved protocol control notification.</summary>
    public const string CancelRequest = "$/cancelRequest";
}

public static class EngineEventTypes
{
    public const string EngineReady = "EngineReady";
    public const string EngineShuttingDown = "EngineShuttingDown";
    public const string Log = "Log";
    public const string ScanProgress = "ScanProgress";
    public const string ScanComplete = "ScanComplete";
    public const string DeletionProgress = "DeletionProgress";
    public const string DeletionComplete = "DeletionComplete";
    public const string RemovalProgress = "RemovalProgress";
    public const string RemovalComplete = "RemovalComplete";
    public const string RestorePointProgress = "RestorePointProgress";
}

public static class EngineCapabilities
{
    public static readonly IReadOnlyList<string> All =
    [
        EngineMethods.Ping,
        EngineMethods.GetStatus,
        EngineMethods.Echo,
        EngineMethods.Shutdown,
        EngineMethods.EnumerateVolumes,
        EngineMethods.StartScan,
        EngineMethods.CancelScan,
        EngineMethods.GetChildren,
        EngineMethods.PrepareDelete,
        EngineMethods.ExecuteSecureDelete,
        EngineMethods.EnumeratePackages,
        EngineMethods.RemovePackageCompletely,
        EngineMethods.CreateRestorePoint,
        "notifications",
        "cancellation",
        "disk.pagedTree",
    ];
}
