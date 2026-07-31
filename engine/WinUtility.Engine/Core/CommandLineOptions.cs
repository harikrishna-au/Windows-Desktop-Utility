using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using WinUtility.Engine.Core.Ipc.Transport;
using WinUtility.Engine.Core.Logging;

namespace WinUtility.Engine.Core;

public enum TransportKind
{
    Pipe,
    Stdio,
}

/// <summary>
/// Command line surface of the engine. Parsed by hand rather than with a package so the
/// NativeAOT binary stays dependency-free and starts in single-digit milliseconds.
/// </summary>
public sealed class CommandLineOptions
{
    public const int DefaultIdleTimeoutMs = 30_000;

    public TransportKind Transport { get; private init; } = TransportKind.Pipe;

    public string PipeName { get; private init; } = string.Empty;

    public LogLevel LogLevel { get; private init; } = LogLevel.Information;

    public string? LogFilePath { get; private init; }

    /// <summary>Optional file that receives the same JSON as the stderr ready line.</summary>
    public string? ReadyFilePath { get; private init; }

    /// <summary>How long to wait for a client before exiting with code 3. Zero means forever.</summary>
    public int IdleTimeoutMs { get; private init; } = DefaultIdleTimeoutMs;

    public bool ShowHelp { get; private init; }

    public bool ShowVersion { get; private init; }

    /// <summary>Dumps the implemented contract surface as JSON and exits; used by the conformance test.</summary>
    public bool PrintContract { get; private init; }

    public static bool TryParse(
        string[] args,
        [NotNullWhen(true)] out CommandLineOptions? options,
        [NotNullWhen(false)] out string? error)
    {
        ArgumentNullException.ThrowIfNull(args);

        options = null;
        error = null;

        TransportKind transport = TransportKind.Pipe;
        string? pipeName = null;
        LogLevel logLevel = LogLevel.Information;
        string? logFile = null;
        string? readyFile = null;
        int idleTimeoutMs = DefaultIdleTimeoutMs;
        bool help = false;
        bool version = false;
        bool printContract = false;

        for (int i = 0; i < args.Length; i++)
        {
            string arg = args[i];

            switch (arg)
            {
                case "--help" or "-h" or "/?":
                    help = true;
                    break;

                case "--version" or "-v":
                    version = true;
                    break;

                case "--print-contract":
                    printContract = true;
                    break;

                case "--transport":
                    if (!TryTakeValue(args, ref i, arg, out string? transportValue, out error))
                    {
                        return false;
                    }

                    switch (transportValue.ToLowerInvariant())
                    {
                        case "pipe":
                            transport = TransportKind.Pipe;
                            break;
                        case "stdio":
                            transport = TransportKind.Stdio;
                            break;
                        default:
                            error = $"Unknown transport '{transportValue}'. Expected 'pipe' or 'stdio'.";
                            return false;
                    }

                    break;

                case "--pipe-name":
                    if (!TryTakeValue(args, ref i, arg, out pipeName, out error))
                    {
                        return false;
                    }

                    break;

                case "--log-level":
                    if (!TryTakeValue(args, ref i, arg, out string? levelValue, out error))
                    {
                        return false;
                    }

                    logLevel = EngineLogger.ParseLevel(levelValue);
                    break;

                case "--log-file":
                    if (!TryTakeValue(args, ref i, arg, out logFile, out error))
                    {
                        return false;
                    }

                    break;

                case "--ready-file":
                    if (!TryTakeValue(args, ref i, arg, out readyFile, out error))
                    {
                        return false;
                    }

                    break;

                case "--idle-timeout-ms":
                    if (!TryTakeValue(args, ref i, arg, out string? timeoutValue, out error))
                    {
                        return false;
                    }

                    if (!int.TryParse(timeoutValue, NumberStyles.None, CultureInfo.InvariantCulture, out idleTimeoutMs))
                    {
                        error = $"--idle-timeout-ms expects a non-negative integer, got '{timeoutValue}'.";
                        return false;
                    }

                    break;

                default:
                    error = $"Unknown argument '{arg}'. Run with --help for the supported options.";
                    return false;
            }
        }

        if (!help && !version && !printContract && transport is TransportKind.Pipe)
        {
            // A caller that forgets --pipe-name still gets a working engine; the generated name is
            // published on the ready line. This keeps manual debugging trivial without weakening
            // the security property, because the name is still cryptographically random.
            pipeName = string.IsNullOrWhiteSpace(pipeName) ? NamedPipeTransport.CreateRandomPipeName() : pipeName;

            if (pipeName.Length > 200 || pipeName.AsSpan().ContainsAny('\\', '/', ':'))
            {
                error = $"--pipe-name '{pipeName}' must be a bare pipe name of at most 200 characters.";
                return false;
            }
        }

        options = new CommandLineOptions
        {
            Transport = transport,
            PipeName = pipeName ?? string.Empty,
            LogLevel = logLevel,
            LogFilePath = logFile,
            ReadyFilePath = readyFile,
            IdleTimeoutMs = idleTimeoutMs,
            ShowHelp = help,
            ShowVersion = version,
            PrintContract = printContract,
        };

        return true;
    }

    private static bool TryTakeValue(
        string[] args,
        ref int index,
        string flag,
        [NotNullWhen(true)] out string? value,
        [NotNullWhen(false)] out string? error)
    {
        if (index + 1 >= args.Length)
        {
            value = null;
            error = $"{flag} requires a value.";
            return false;
        }

        value = args[++index];
        error = null;
        return true;
    }

    public static string HelpText =>
        """
        WinUtility.Engine — headless engine for the Windows Desktop Utility.

        The engine performs every privileged and filesystem operation; the Flutter UI performs
        none. It speaks JSON-RPC 2.0 over a duplex named pipe (see docs/IPC_CONTRACT.md).

        Usage:
          WinUtility.Engine [options]

        Options:
          --transport <pipe|stdio>   Channel to serve. Default: pipe.
          --pipe-name <name>         Bare pipe name. Default: a random WinUtility.Engine.<hex> name.
          --idle-timeout-ms <n>      Exit with code 3 if no client connects. 0 waits forever. Default: 30000.
          --ready-file <path>        Also write the ready line to this file.
          --log-level <level>        trace|debug|info|warn|error|none. Default: info.
          --log-file <path>          Append diagnostics to this file as well as stderr.
          --print-contract           Print the implemented contract surface as JSON and exit.
          --version, -v              Print the engine and contract versions and exit.
          --help, -h                 Print this text and exit.

        Exit codes:
          0  clean shutdown          2  invalid command line      3  no client connected
          4  transport failure       5  fatal error

        Diagnostics always go to stderr, never to stdout, because stdout is the data channel in
        stdio mode.
        """;
}
