using System.IO.Pipes;
using System.Security.Cryptography;
using WinUtility.Engine.Core.Logging;

namespace WinUtility.Engine.Core.Ipc.Transport;

/// <summary>
/// Production transport: a duplex named pipe with a single server instance.
/// </summary>
/// <remarks>
/// <para>
/// Deliberately <b>not</b> a TCP loopback socket. A localhost socket is reachable by every
/// process and every user on the machine and shows up in firewall prompts; a named pipe is
/// addressable by name only, and its DACL restricts it to the creating user.
/// </para>
/// <para>
/// The pipe name is supplied by the UI and contains 128 bits of cryptographic randomness per
/// launch, so a malicious process cannot pre-create a pipe with a predictable name and
/// impersonate the engine. <see cref="PipeOptions.CurrentUserOnly"/> applies an owner-only
/// DACL on Windows and 0600 permissions on the Unix socket file that backs named pipes on
/// non-Windows hosts, which is what lets the same code run in CI on macOS and Linux.
/// </para>
/// </remarks>
public sealed class NamedPipeTransport : IDuplexTransport
{
    /// <summary>Pipe names are prefixed so they are recognisable in Sysinternals' pipe listings.</summary>
    public const string NamePrefix = "WinUtility.Engine.";

    /// <summary>
    /// Short prefix used on non-Windows hosts. There, .NET backs a named pipe with a Unix domain
    /// socket whose full path must fit in <c>sockaddr_un.sun_path</c> (104 bytes on macOS), and the
    /// temp directory alone consumes about half of that budget.
    /// </summary>
    public const string UnixNamePrefix = "wue.";

    /// <summary>Conservative <c>sun_path</c> budget: macOS allows 104 bytes including the terminator.</summary>
    private const int MaxUnixSocketPathBytes = 103;

    private readonly EngineLogger _logger;
    private NamedPipeServerStream? _server;
    private bool _disposed;

    public NamedPipeTransport(string pipeName, EngineLogger logger)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(pipeName);
        ArgumentNullException.ThrowIfNull(logger);

        PipeName = pipeName;
        _logger = logger;

        ValidateEndpointLength(pipeName);

        _server = new NamedPipeServerStream(
            pipeName,
            PipeDirection.InOut,
            maxNumberOfServerInstances: 1,
            PipeTransmissionMode.Byte,
            PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly,
            inBufferSize: 64 * 1024,
            outBufferSize: 64 * 1024);
    }

    public string PipeName { get; }

    public string Kind => "pipe";

    public string Endpoint => ResolveEndpoint(PipeName);

    public bool IsConnected => _server?.IsConnected ?? false;

    /// <summary>
    /// Generates an unguessable, per-launch pipe name carrying 128 bits of entropy.
    /// </summary>
    public static string CreateRandomPipeName()
        => (OperatingSystem.IsWindows() ? NamePrefix : UnixNamePrefix)
            + Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant();

    /// <summary>
    /// Rejects a pipe name whose resolved Unix socket path would exceed <c>sun_path</c>, so the
    /// caller gets an actionable transport error instead of an argument exception from deep inside
    /// the socket layer.
    /// </summary>
    private static void ValidateEndpointLength(string pipeName)
    {
        if (OperatingSystem.IsWindows())
        {
            return;
        }

        string endpoint = ResolveEndpoint(pipeName);
        int byteLength = System.Text.Encoding.UTF8.GetByteCount(endpoint);
        if (byteLength <= MaxUnixSocketPathBytes)
        {
            return;
        }

        throw new IOException(
            $"Pipe name '{pipeName}' resolves to a {byteLength} byte socket path, which exceeds the "
            + $"{MaxUnixSocketPathBytes} byte limit for Unix domain sockets. Use a shorter name, or set "
            + "TMPDIR to a shorter directory. Windows hosts are unaffected.");
    }

    /// <summary>
    /// Maps a pipe name to the path a client must open. Windows exposes pipes under the
    /// <c>\\.\pipe\</c> namespace; on Unix, .NET backs them with a Unix domain socket under
    /// the temp directory using the <c>CoreFxPipe_</c> prefix.
    /// </summary>
    public static string ResolveEndpoint(string pipeName)
        => OperatingSystem.IsWindows()
            ? $@"\\.\pipe\{pipeName}"
            : Path.Combine(Path.GetTempPath(), "CoreFxPipe_" + pipeName);

    public async Task<Stream> AcceptAsync(TimeSpan timeout, CancellationToken cancellationToken)
    {
        ObjectDisposedException.ThrowIf(_disposed, this);
        NamedPipeServerStream server = _server
            ?? throw new InvalidOperationException("The pipe server has already been consumed.");

        _logger.Debug("transport", $"Listening on {Endpoint} (timeout {timeout.TotalMilliseconds:F0} ms).");

        using var timeoutSource = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        if (timeout > TimeSpan.Zero && timeout != Timeout.InfiniteTimeSpan)
        {
            timeoutSource.CancelAfter(timeout);
        }

        try
        {
            await server.WaitForConnectionAsync(timeoutSource.Token).ConfigureAwait(false);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            throw new TimeoutException(
                $"No client connected to {Endpoint} within {timeout.TotalMilliseconds:F0} ms.");
        }

        _logger.Info("transport", $"Client connected on {Endpoint}.");
        return server;
    }

    public ValueTask CloseAsync()
    {
        NamedPipeServerStream? server = _server;
        if (server is null)
        {
            return ValueTask.CompletedTask;
        }

        try
        {
            if (server.IsConnected)
            {
                server.Disconnect();
            }
        }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or ObjectDisposedException)
        {
            // The peer may already be gone; disconnecting is best-effort.
        }

        return ValueTask.CompletedTask;
    }

    public async ValueTask DisposeAsync()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;

        if (_server is { } server)
        {
            _server = null;
            await server.DisposeAsync().ConfigureAwait(false);
        }
    }
}
