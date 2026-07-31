using System.Globalization;

namespace WinUtility.Engine.Core.Logging;

public enum LogLevel
{
    Trace,
    Debug,
    Information,
    Warning,
    Error,
    None,
}

/// <summary>
/// Diagnostics sink for the engine.
/// </summary>
/// <remarks>
/// Logs go to <b>stderr</b> and optionally to a file, never to stdout. In stdio transport mode
/// stdout is the IPC channel, so a stray <c>Console.WriteLine</c> would corrupt the protocol.
/// stderr also carries the ready line, which is why the ready line is emitted before any log.
/// </remarks>
public sealed class EngineLogger : IDisposable
{
    private readonly LogLevel _minimumLevel;
    private readonly TextWriter _console;
    private readonly StreamWriter? _file;
    private readonly object _gate = new();
    private bool _disposed;

    public EngineLogger(LogLevel minimumLevel, string? logFilePath)
    {
        _minimumLevel = minimumLevel;
        _console = Console.Error;

        if (string.IsNullOrWhiteSpace(logFilePath))
        {
            return;
        }

        try
        {
            string? directory = Path.GetDirectoryName(Path.GetFullPath(logFilePath));
            if (!string.IsNullOrEmpty(directory))
            {
                Directory.CreateDirectory(directory);
            }

            _file = new StreamWriter(
                new FileStream(logFilePath, FileMode.Append, FileAccess.Write, FileShare.ReadWrite))
            {
                AutoFlush = true,
            };
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException)
        {
            // A missing log file must never prevent the engine from serving requests.
            _console.WriteLine($"[warn ] logging       Could not open log file '{logFilePath}': {ex.Message}");
        }
    }

    /// <summary>
    /// Set by the host once a session exists, so warnings and errors also reach the UI as
    /// <c>Log</c> notifications. This is how "no silent failures" is enforced end to end.
    /// </summary>
    public Func<LogLevel, string, string, ValueTask>? NotificationSink { get; set; }

    public void Trace(string category, string message) => Write(LogLevel.Trace, category, message);

    public void Debug(string category, string message) => Write(LogLevel.Debug, category, message);

    public void Info(string category, string message) => Write(LogLevel.Information, category, message);

    public void Warn(string category, string message) => Write(LogLevel.Warning, category, message);

    public void Error(string category, string message, Exception? exception = null)
        => Write(LogLevel.Error, category, exception is null ? message : $"{message} :: {exception}");

    private void Write(LogLevel level, string category, string message)
    {
        if (level < _minimumLevel || _disposed)
        {
            return;
        }

        string line = string.Create(
            CultureInfo.InvariantCulture,
            $"{DateTime.UtcNow:yyyy-MM-ddTHH:mm:ss.fffZ} [{Abbreviate(level)}] {category,-14} {message}");

        lock (_gate)
        {
            _console.WriteLine(line);
            _console.Flush();
            _file?.WriteLine(line);
        }

        if (level >= LogLevel.Warning && NotificationSink is { } sink)
        {
            // Fire and forget: a blocked UI must never stall engine work.
            _ = ForwardAsync(sink, level, category, message);
        }
    }

    private static async Task ForwardAsync(
        Func<LogLevel, string, string, ValueTask> sink,
        LogLevel level,
        string category,
        string message)
    {
        try
        {
            await sink(level, category, message).ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is IOException or ObjectDisposedException or OperationCanceledException)
        {
            // The channel is already gone; the stderr copy above is the durable record.
        }
    }

    public static LogLevel ParseLevel(string? value) => value?.ToLowerInvariant() switch
    {
        "trace" => LogLevel.Trace,
        "debug" => LogLevel.Debug,
        "info" or "information" => LogLevel.Information,
        "warn" or "warning" => LogLevel.Warning,
        "error" => LogLevel.Error,
        "none" or "off" => LogLevel.None,
        _ => LogLevel.Information,
    };

    private static string Abbreviate(LogLevel level) => level switch
    {
        LogLevel.Trace => "trace",
        LogLevel.Debug => "debug",
        LogLevel.Information => "info ",
        LogLevel.Warning => "warn ",
        LogLevel.Error => "error",
        _ => "     ",
    };

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;
        lock (_gate)
        {
            _file?.Flush();
            _file?.Dispose();
        }
    }
}
