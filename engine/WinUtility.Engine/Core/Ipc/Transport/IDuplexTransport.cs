namespace WinUtility.Engine.Core.Ipc.Transport;

/// <summary>
/// A byte-oriented, bidirectional channel to exactly one client.
/// The JSON-RPC server is written against this interface so the framing and dispatch layers
/// are identical for named pipes and stdio, and so the tests can drive the real server over an
/// in-memory pair.
/// </summary>
public interface IDuplexTransport : IAsyncDisposable
{
    /// <summary>Wire name reported in the handshake: <c>pipe</c> or <c>stdio</c>.</summary>
    string Kind { get; }

    /// <summary>Human-readable endpoint, e.g. <c>\\.\pipe\WinUtility.Engine.ab12…</c>.</summary>
    string Endpoint { get; }

    bool IsConnected { get; }

    /// <summary>
    /// Blocks until a client is attached. For stdio this returns immediately because the
    /// parent process is the client by construction.
    /// </summary>
    /// <exception cref="TimeoutException">No client attached within the idle timeout.</exception>
    Task<Stream> AcceptAsync(TimeSpan timeout, CancellationToken cancellationToken);

    /// <summary>Closes the channel without tearing down the process.</summary>
    ValueTask CloseAsync();
}
