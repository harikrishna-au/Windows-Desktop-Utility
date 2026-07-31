using System.Diagnostics;
using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.Framing;
using WinUtility.Engine.Core.Ipc.JsonRpc;
using WinUtility.Engine.Core.Lifecycle;
using WinUtility.Engine.Core.Logging;
using WinUtility.Engine.Modules.Diagnostics;

namespace WinUtility.Tests.Infrastructure;

/// <summary>
/// Hosts a real <see cref="JsonRpcServer"/> over an in-memory channel and gives the test a small
/// client for driving it. Deliberately hand-written rather than reusing the production client, so
/// the tests can send deliberately malformed traffic that a well-behaved client never would.
/// </summary>
public sealed class TestRpcHarness : IAsyncDisposable
{
    private readonly InMemoryDuplexChannel _channel = new();
    private readonly EngineLogger _logger = new(LogLevel.None, logFilePath: null);
    private readonly FrameReader _reader;
    private readonly FrameWriter _writer;
    private readonly JsonRpcServer _server;
    private readonly CancellationTokenSource _cancellation = new();
    private readonly Task<ChannelCloseReason> _serving;
    private static readonly JsonSerializerOptions CompactJson = new() { WriteIndented = false };
    private static readonly string[] HandshakeCapabilities = ["notifications"];

    private int _nextId = 1;

    public TestRpcHarness(string transportKind = "pipe")
    {
        Session = new EngineSession(transportKind, "in-memory", DateTimeOffset.UtcNow, Stopwatch.StartNew());

        var router = new RpcRouter();
        new EngineModule(Session, "1.0.0").RegisterInto(router);

        _server = new JsonRpcServer(_channel.ServerStream, router, Session, _logger);
        _reader = new FrameReader(_channel.ClientStream);
        _writer = new FrameWriter(_channel.ClientStream);
        _serving = _server.RunAsync(_cancellation.Token);
    }

    public EngineSession Session { get; }

    public Task<ShutdownSignal> ShutdownRequested => _server.ShutdownRequested;

    public Task<ChannelCloseReason> Serving => _serving;

    public int NextId() => _nextId++;

    /// <summary>Sends a request and waits for the response with the matching id.</summary>
    public async Task<JsonElement> SendRequestAsync(
        string method,
        object? parameters = null,
        int? id = null,
        string jsonRpcVersion = "2.0")
    {
        int requestId = id ?? NextId();
        string paramsJson = parameters is null ? string.Empty : $",\"params\":{Serialize(parameters)}";
        string payload =
            $"{{\"jsonrpc\":\"{jsonRpcVersion}\",\"v\":\"1.0\",\"id\":{requestId},\"method\":\"{method}\"{paramsJson}}}";

        await SendRawAsync(payload).ConfigureAwait(false);
        return await ReadUntilIdAsync(requestId).ConfigureAwait(false);
    }

    public async Task SendNotificationAsync(string method, object? parameters = null)
    {
        string paramsJson = parameters is null ? string.Empty : $",\"params\":{Serialize(parameters)}";
        await SendRawAsync($"{{\"jsonrpc\":\"2.0\",\"v\":\"1.0\",\"method\":\"{method}\"{paramsJson}}}")
            .ConfigureAwait(false);
    }

    /// <summary>Sends an exact payload, including deliberately invalid ones.</summary>
    public ValueTask SendRawAsync(string payload)
        => _writer.WriteFrameAsync(System.Text.Encoding.UTF8.GetBytes(payload), CancellationToken.None);

    /// <summary>Sends raw bytes without framing, for testing framing violations.</summary>
    public Task SendUnframedAsync(string bytes)
        => _channel.ClientStream.WriteAsync(System.Text.Encoding.ASCII.GetBytes(bytes)).AsTask();

    /// <summary>Reads the next frame from the engine, whatever it is.</summary>
    public async Task<JsonElement> ReadFrameAsync(TimeSpan? timeout = null)
    {
        using var cancellation = new CancellationTokenSource(timeout ?? TimeSpan.FromSeconds(10));
        byte[]? frame = await _reader.ReadFrameAsync(cancellation.Token).ConfigureAwait(false)
            ?? throw new InvalidOperationException("The engine closed the channel.");
        return JsonDocument.Parse(frame).RootElement.Clone();
    }

    /// <summary>Skips notifications until the response for <paramref name="id"/> arrives.</summary>
    public async Task<JsonElement> ReadUntilIdAsync(int id, TimeSpan? timeout = null)
    {
        using var deadline = new CancellationTokenSource(timeout ?? TimeSpan.FromSeconds(10));

        while (!deadline.IsCancellationRequested)
        {
            JsonElement message = await ReadFrameAsync(timeout).ConfigureAwait(false);
            if (message.TryGetProperty("id", out JsonElement idElement)
                && idElement.ValueKind is JsonValueKind.Number
                && idElement.GetInt32() == id)
            {
                return message;
            }
        }

        throw new TimeoutException($"No response for request {id}.");
    }

    /// <summary>Reads until an <c>engine.event</c> notification of the given type arrives.</summary>
    public async Task<JsonElement> ReadEventAsync(string type, TimeSpan? timeout = null)
    {
        using var deadline = new CancellationTokenSource(timeout ?? TimeSpan.FromSeconds(10));

        while (!deadline.IsCancellationRequested)
        {
            JsonElement message = await ReadFrameAsync(timeout).ConfigureAwait(false);
            if (message.TryGetProperty("method", out JsonElement method)
                && method.GetString() == EngineMethods.Event
                && message.TryGetProperty("params", out JsonElement parameters)
                && parameters.TryGetProperty("type", out JsonElement eventType)
                && eventType.GetString() == type)
            {
                return parameters;
            }
        }

        throw new TimeoutException($"No '{type}' event arrived.");
    }

    /// <summary>Completes a handshake so a test can get to the interesting part.</summary>
    public async Task<JsonElement> HandshakeAsync(string contractVersion = "1.0")
    {
        JsonElement response = await SendRequestAsync(
            EngineMethods.Handshake,
            new
            {
                clientName = "test-client",
                clientVersion = "1.0.0",
                contractVersion,
                processId = 1234,
                capabilities = HandshakeCapabilities,
            }).ConfigureAwait(false);

        return response;
    }

    public void DisconnectClient() => _channel.CloseClient();

    public async ValueTask DisposeAsync()
    {
        await _cancellation.CancelAsync().ConfigureAwait(false);
        _channel.CloseClient();

        try
        {
            await _serving.WaitAsync(TimeSpan.FromSeconds(5)).ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is TimeoutException or OperationCanceledException)
        {
            // The harness is being torn down; a stuck read loop must not fail the test run.
        }

        await _server.DisposeAsync().ConfigureAwait(false);
        await _writer.DisposeAsync().ConfigureAwait(false);
        _reader.Dispose();
        _channel.Dispose();
        _cancellation.Dispose();
        _logger.Dispose();
    }

    private static string Serialize(object value) => value switch
    {
        string text => text,
        _ => JsonSerializer.Serialize(value, CompactJson),
    };
}
