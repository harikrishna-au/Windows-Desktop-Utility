using WinUtility.Engine.Core.Logging;

namespace WinUtility.Engine.Core.Ipc.Transport;

/// <summary>
/// JSON-RPC over the engine's own stdin/stdout.
/// </summary>
/// <remarks>
/// Used by CI (no pipe namespace assumptions), by the conformance harness, and by the
/// short-lived elevated engine instances of stages 6 and 7, where the parent cannot hand a pipe
/// name across the UAC boundary. Because stdout is the data channel here, all diagnostics go to
/// stderr; see <see cref="EngineLogger"/>.
/// </remarks>
public sealed class StdioTransport : IDuplexTransport
{
    private readonly EngineLogger _logger;
    private DuplexStream? _stream;
    private bool _disposed;

    public StdioTransport(EngineLogger logger)
    {
        ArgumentNullException.ThrowIfNull(logger);
        _logger = logger;
    }

    public string Kind => "stdio";

    public string Endpoint => "stdio";

    public bool IsConnected => _stream is not null;

    public Task<Stream> AcceptAsync(TimeSpan timeout, CancellationToken cancellationToken)
    {
        ObjectDisposedException.ThrowIf(_disposed, this);

        // The parent process is the peer by construction, so there is nothing to wait for.
        _stream = new DuplexStream(Console.OpenStandardInput(), Console.OpenStandardOutput());
        _logger.Info("transport", "Attached to stdin/stdout.");
        return Task.FromResult<Stream>(_stream);
    }

    public ValueTask CloseAsync()
    {
        try
        {
            _stream?.Flush();
        }
        catch (Exception ex) when (ex is IOException or ObjectDisposedException)
        {
            // The parent has already closed the handles.
        }

        return ValueTask.CompletedTask;
    }

    public ValueTask DisposeAsync()
    {
        if (_disposed)
        {
            return ValueTask.CompletedTask;
        }

        _disposed = true;
        _stream?.Dispose();
        _stream = null;
        return ValueTask.CompletedTask;
    }
}
