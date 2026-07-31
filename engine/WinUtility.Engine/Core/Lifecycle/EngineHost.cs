using System.Diagnostics;
using System.Globalization;
using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;
using WinUtility.Engine.Core.Ipc.Transport;
using WinUtility.Engine.Core.Logging;
using WinUtility.Engine.Modules.Diagnostics;
using WinUtility.Engine.Modules.Disk;
using WinUtility.Engine.Modules.Files;
using WinUtility.Engine.Modules.Packages;
using WinUtility.Engine.Modules.SystemOps;

namespace WinUtility.Engine.Core.Lifecycle;

/// <summary>Process exit codes, documented in docs/IPC_CONTRACT.md §10.</summary>
public static class EngineExitCode
{
    public const int Success = 0;
    public const int InvalidCommandLine = 2;
    public const int NoClientConnected = 3;
    public const int TransportFailure = 4;
    public const int FatalError = 5;
}

/// <summary>
/// Owns one engine lifetime: bring up the transport, publish the ready line, accept one client,
/// serve it, then exit cleanly. Keeping this out of <c>Program</c> is what lets the integration
/// tests host an engine in-process.
/// </summary>
public sealed class EngineHost : IAsyncDisposable
{
    private readonly CommandLineOptions _options;
    private readonly EngineLogger _logger;
    private readonly Stopwatch _uptime;
    private readonly DateTimeOffset _startedAtUtc;
    private IDuplexTransport? _transport;
    private JsonRpcServer? _server;

    public EngineHost(CommandLineOptions options, EngineLogger logger, Stopwatch uptime, DateTimeOffset startedAtUtc)
    {
        ArgumentNullException.ThrowIfNull(options);
        ArgumentNullException.ThrowIfNull(logger);
        ArgumentNullException.ThrowIfNull(uptime);

        _options = options;
        _logger = logger;
        _uptime = uptime;
        _startedAtUtc = startedAtUtc;
    }

    public async Task<int> RunAsync(CancellationToken cancellationToken)
    {
        try
        {
            _transport = _options.Transport switch
            {
                TransportKind.Stdio => new StdioTransport(_logger),
                _ => new NamedPipeTransport(_options.PipeName, _logger),
            };
        }
        catch (Exception ex) when (ex is IOException
            or UnauthorizedAccessException
            or PlatformNotSupportedException
            or ArgumentException)
        {
            _logger.Error("lifecycle", "Could not create the IPC transport.", ex);
            return EngineExitCode.TransportFailure;
        }

        PublishReadyLine(_transport);

        Stream stream;
        try
        {
            TimeSpan timeout = _options.IdleTimeoutMs <= 0
                ? Timeout.InfiniteTimeSpan
                : TimeSpan.FromMilliseconds(_options.IdleTimeoutMs);

            stream = await _transport.AcceptAsync(timeout, cancellationToken).ConfigureAwait(false);
        }
        catch (TimeoutException ex)
        {
            _logger.Warn("lifecycle", ex.Message);
            return EngineExitCode.NoClientConnected;
        }
        catch (OperationCanceledException)
        {
            _logger.Info("lifecycle", "Cancelled before a client connected.");
            return EngineExitCode.Success;
        }
        catch (Exception ex) when (ex is IOException or ObjectDisposedException)
        {
            _logger.Error("lifecycle", "Transport failed while waiting for a client.", ex);
            return EngineExitCode.TransportFailure;
        }

        var session = new EngineSession(_transport.Kind, _transport.Endpoint, _startedAtUtc, _uptime);
        var router = new RpcRouter();
        new EngineModule(session, EngineBuildInfo.EngineVersion).RegisterInto(router);
        new DiskModule().RegisterInto(router);
        new FilesModule().RegisterInto(router);
        new PackagesModule().RegisterInto(router);
        new SystemModule().RegisterInto(router);

        _server = new JsonRpcServer(stream, router, session, _logger);

        // Engine-side warnings and errors reach the UI as Log notifications, which is the
        // mechanism behind the "no silent failures" requirement.
        _logger.NotificationSink = (level, category, message) => _server.TrySendEventAsync(
            new LogEvent
            {
                Level = level.ToString().ToLowerInvariant(),
                Message = message,
                Category = category,
                TimestampUtc = DateTime.UtcNow.ToString("O", CultureInfo.InvariantCulture),
            },
            EngineJson.Context.LogEvent);

        await _server.TrySendEventAsync(
                new EngineReadyEvent
                {
                    EngineVersion = EngineBuildInfo.EngineVersion,
                    ContractVersion = ContractVersion.Current,
                    ProcessId = Environment.ProcessId,
                    Transport = _transport.Kind,
                    StartupMs = Math.Round(_uptime.Elapsed.TotalMilliseconds, 2),
                },
                EngineJson.Context.EngineReadyEvent)
            .ConfigureAwait(false);

        _logger.Info(
            "lifecycle",
            string.Create(
                CultureInfo.InvariantCulture,
                $"Ready in {_uptime.Elapsed.TotalMilliseconds:F1} ms; {router.MethodNames.Count} methods on contract v{ContractVersion.Current}."));

        Task<ChannelCloseReason> serving = _server.RunAsync(cancellationToken);
        Task completed = await Task.WhenAny(serving, _server.ShutdownRequested).ConfigureAwait(false);

        if (completed != serving)
        {
            ShutdownSignal signal = await _server.ShutdownRequested.ConfigureAwait(false);
            _logger.Info("lifecycle", $"Closing channel: {signal.Reason}");
            await _transport.CloseAsync().ConfigureAwait(false);
            return EngineExitCode.Success;
        }

        ChannelCloseReason reason = await serving.ConfigureAwait(false);
        _logger.Info("lifecycle", $"Channel closed: {reason}.");

        return reason is ChannelCloseReason.ProtocolError
            ? EngineExitCode.TransportFailure
            : EngineExitCode.Success;
    }

    /// <summary>
    /// Announces the listening endpoint on stderr before accepting, so the UI connects the instant
    /// the pipe exists instead of polling. This removes retry latency from cold start.
    /// </summary>
    private void PublishReadyLine(IDuplexTransport transport)
    {
        var readyLine = new ReadyLine
        {
            ContractVersion = ContractVersion.Current,
            Transport = transport.Kind,
            Endpoint = transport.Endpoint,
            Pid = Environment.ProcessId,
            EngineVersion = EngineBuildInfo.EngineVersion,
            StartupMs = Math.Round(_uptime.Elapsed.TotalMilliseconds, 2),
        };

        string json = JsonSerializer.Serialize(readyLine, EngineJson.Context.ReadyLine);

        Console.Error.WriteLine(json);
        Console.Error.Flush();

        if (string.IsNullOrWhiteSpace(_options.ReadyFilePath))
        {
            return;
        }

        try
        {
            File.WriteAllText(_options.ReadyFilePath, json);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            _logger.Warn("lifecycle", $"Could not write the ready file: {ex.Message}");
        }
    }

    public async ValueTask DisposeAsync()
    {
        _logger.NotificationSink = null;

        if (_server is { } server)
        {
            _server = null;
            await server.DisposeAsync().ConfigureAwait(false);
        }

        if (_transport is { } transport)
        {
            _transport = null;
            await transport.DisposeAsync().ConfigureAwait(false);
        }
    }
}
