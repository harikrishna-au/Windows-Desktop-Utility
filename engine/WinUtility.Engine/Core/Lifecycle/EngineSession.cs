using System.Diagnostics;
using WinUtility.Engine.Core.Contracts;

namespace WinUtility.Engine.Core.Lifecycle;

public enum SessionState
{
    /// <summary>Transport is attached, handshake not yet completed. Only <c>engine.handshake</c> is allowed.</summary>
    Connected,

    /// <summary>Handshake succeeded; the full method surface is open.</summary>
    Ready,

    /// <summary>Shutdown has been accepted; new requests are refused with <c>-32008</c>.</summary>
    ShuttingDown,
}

/// <summary>
/// State for the one client session this engine serves. Owns the handshake state machine, which
/// is what makes "no operation without a negotiated contract version" enforceable in one place
/// instead of in every handler.
/// </summary>
public sealed class EngineSession
{
    private long _requestsHandled;
    private int _activeRequests;

    public EngineSession(string transportKind, string endpoint, DateTimeOffset processStartUtc, Stopwatch uptime)
    {
        TransportKind = transportKind;
        Endpoint = endpoint;
        ProcessStartUtc = processStartUtc;
        Uptime = uptime;
    }

    public string TransportKind { get; }

    public string Endpoint { get; }

    public DateTimeOffset ProcessStartUtc { get; }

    public Stopwatch Uptime { get; }

    public SessionState State { get; private set; } = SessionState.Connected;

    public string NegotiatedContractVersion { get; private set; } = ContractVersion.Current;

    public string? ClientName { get; private set; }

    public string? ClientVersion { get; private set; }

    public int? ClientProcessId { get; private set; }

    public IReadOnlyList<string> ClientCapabilities { get; private set; } = [];

    public long RequestsHandled => Interlocked.Read(ref _requestsHandled);

    public int ActiveRequests => Volatile.Read(ref _activeRequests);

    public string StateName => State switch
    {
        SessionState.Connected => "connected",
        SessionState.Ready => "ready",
        _ => "shuttingDown",
    };

    public void CompleteHandshake(
        string negotiatedVersion,
        string? clientName,
        string? clientVersion,
        int? clientProcessId,
        IReadOnlyList<string>? clientCapabilities)
    {
        if (State is not SessionState.Connected)
        {
            throw new InvalidOperationException($"Cannot complete a handshake from state '{StateName}'.");
        }

        NegotiatedContractVersion = negotiatedVersion;
        ClientName = clientName;
        ClientVersion = clientVersion;
        ClientProcessId = clientProcessId;
        ClientCapabilities = clientCapabilities ?? [];
        State = SessionState.Ready;
    }

    public void BeginShutdown() => State = SessionState.ShuttingDown;

    internal void EnterRequest()
    {
        Interlocked.Increment(ref _activeRequests);
        Interlocked.Increment(ref _requestsHandled);
    }

    internal void ExitRequest() => Interlocked.Decrement(ref _activeRequests);
}
