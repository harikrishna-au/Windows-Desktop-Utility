using System.Diagnostics;
using System.Globalization;
using WinUtility.Engine.Core;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Lifecycle;
using WinUtility.Engine.Core.Logging;

// Entry point of the headless engine. Every privileged and filesystem operation in the product
// lives behind this process; the Flutter UI never touches the Windows API.
//
// The stopwatch starts on the first line so that the startup number reported on the ready line and
// in the handshake is the real cost of the process, not a number measured after warm-up.
Stopwatch uptime = Stopwatch.StartNew();
DateTimeOffset startedAtUtc = DateTimeOffset.UtcNow;

if (!CommandLineOptions.TryParse(args, out CommandLineOptions? options, out string? parseError))
{
    Console.Error.WriteLine($"error: {parseError}");
    Console.Error.WriteLine();
    Console.Error.WriteLine(CommandLineOptions.HelpText);
    return EngineExitCode.InvalidCommandLine;
}

if (options.ShowHelp)
{
    Console.Error.WriteLine(CommandLineOptions.HelpText);
    return EngineExitCode.Success;
}

if (options.ShowVersion)
{
    Console.Error.WriteLine(
        string.Create(
            CultureInfo.InvariantCulture,
            $"WinUtility.Engine {EngineBuildInfo.EngineVersion} (IPC contract v{ContractVersion.Current})"));
    return EngineExitCode.Success;
}

if (options.PrintContract)
{
    Console.Error.WriteLine(ContractSurface.ToJson());
    return EngineExitCode.Success;
}

using var logger = new EngineLogger(options.LogLevel, options.LogFilePath);
using var lifetime = new CancellationTokenSource();

// Ctrl+C and SIGTERM must unwind the same path as engine.shutdown so that a supervised or
// manually launched engine never leaves an orphaned pipe behind.
Console.CancelKeyPress += (_, eventArgs) =>
{
    eventArgs.Cancel = true;
    logger.Info("lifecycle", "Ctrl+C received; shutting down.");
    Cancel(lifetime);
};

AppDomain.CurrentDomain.ProcessExit += (_, _) => Cancel(lifetime);

await using var host = new EngineHost(options, logger, uptime, startedAtUtc);

try
{
    int exitCode = await host.RunAsync(lifetime.Token).ConfigureAwait(false);
    logger.Info(
        "lifecycle",
        string.Create(CultureInfo.InvariantCulture, $"Exiting with code {exitCode} after {uptime.Elapsed.TotalSeconds:F2} s."));
    return exitCode;
}
catch (Exception ex)
{
    // Last line of defence: a fatal fault is logged with full detail and mapped to exit code 5,
    // never to a silent crash the UI cannot explain to the user.
    logger.Error("lifecycle", "Fatal error; the engine is terminating.", ex);
    return EngineExitCode.FatalError;
}

static void Cancel(CancellationTokenSource source)
{
    try
    {
        source.Cancel();
    }
    catch (ObjectDisposedException)
    {
        // Already shutting down.
    }
}
