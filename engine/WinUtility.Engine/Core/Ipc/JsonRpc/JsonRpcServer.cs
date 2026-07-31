using System.Collections.Concurrent;
using System.Globalization;
using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.Framing;
using WinUtility.Engine.Core.Lifecycle;
using WinUtility.Engine.Core.Logging;

namespace WinUtility.Engine.Core.Ipc.JsonRpc;

/// <summary>Why the engine is stopping, and how long it may take.</summary>
public sealed record ShutdownSignal(string Reason, int GraceMs);

/// <summary>
/// The JSON-RPC 2.0 server: reads frames, validates envelopes, dispatches to the router, and
/// writes exactly one response per request.
/// </summary>
/// <remarks>
/// Requests are dispatched without blocking the read loop, so a heartbeat <c>engine.ping</c> is
/// answered while a long operation is running. That property is what stages 3 to 7 depend on for
/// progress streaming and cancellation, so it is built in from v1.0 rather than retrofitted.
/// </remarks>
public sealed class JsonRpcServer : IAsyncDisposable
{
    private readonly FrameReader _reader;
    private readonly FrameWriter _writer;
    private readonly RpcRouter _router;
    private readonly EngineSession _session;
    private readonly EngineLogger _logger;
    private readonly ConcurrentDictionary<string, CancellationTokenSource> _inFlight = new(StringComparer.Ordinal);
    private readonly ConcurrentDictionary<Task, byte> _dispatchTasks = new();
    private readonly TaskCompletionSource<ShutdownSignal> _shutdownRequested =
        new(TaskCreationOptions.RunContinuationsAsynchronously);

    private ShutdownSignal? _pendingShutdown;
    private bool _disposed;

    public JsonRpcServer(Stream stream, RpcRouter router, EngineSession session, EngineLogger logger)
    {
        ArgumentNullException.ThrowIfNull(stream);
        ArgumentNullException.ThrowIfNull(router);
        ArgumentNullException.ThrowIfNull(session);
        ArgumentNullException.ThrowIfNull(logger);

        _reader = new FrameReader(stream);
        _writer = new FrameWriter(stream);
        _router = router;
        _session = session;
        _logger = logger;
    }

    /// <summary>Completes when a handler accepted <c>engine.shutdown</c>.</summary>
    public Task<ShutdownSignal> ShutdownRequested => _shutdownRequested.Task;

    /// <summary>
    /// Pumps the channel until the client disconnects, the token is cancelled, or the peer
    /// commits a framing violation.
    /// </summary>
    /// <returns>Why the loop ended, for the host to turn into an exit code.</returns>
    public async Task<ChannelCloseReason> RunAsync(CancellationToken cancellationToken)
    {
        try
        {
            while (!cancellationToken.IsCancellationRequested)
            {
                byte[]? frame = await _reader.ReadFrameAsync(cancellationToken).ConfigureAwait(false);
                if (frame is null)
                {
                    _logger.Info("jsonrpc", "Client closed the channel.");
                    return ChannelCloseReason.ClientDisconnected;
                }

                await HandleFrameAsync(frame, cancellationToken).ConfigureAwait(false);
            }

            return ChannelCloseReason.Cancelled;
        }
        catch (OperationCanceledException)
        {
            return ChannelCloseReason.Cancelled;
        }
        catch (FrameProtocolException ex)
        {
            _logger.Error("jsonrpc", "Framing violation; closing the channel.", ex);
            await TrySendErrorAsync(null, JsonRpcErrorCodes.ParseError, ex.Message, null, CancellationToken.None)
                .ConfigureAwait(false);
            return ChannelCloseReason.ProtocolError;
        }
        catch (Exception ex) when (ex is IOException or ObjectDisposedException)
        {
            // A pipe torn down mid-read is an expected way for a session to end, not a crash.
            _logger.Info("jsonrpc", $"Channel ended: {ex.GetType().Name}: {ex.Message}");
            return ChannelCloseReason.ClientDisconnected;
        }
        finally
        {
            await DrainDispatchesAsync().ConfigureAwait(false);
        }
    }

    private async ValueTask HandleFrameAsync(byte[] frame, CancellationToken cancellationToken)
    {
        JsonRpcIncoming? message;
        try
        {
            message = JsonSerializer.Deserialize(frame, EngineJson.Context.JsonRpcIncoming);
        }
        catch (JsonException ex)
        {
            _logger.Warn("jsonrpc", $"Unparseable payload rejected: {ex.Message}");
            await TrySendErrorAsync(null, JsonRpcErrorCodes.ParseError, "Payload is not valid JSON.", ex.Message, cancellationToken)
                .ConfigureAwait(false);
            return;
        }

        if (message is null)
        {
            await TrySendErrorAsync(null, JsonRpcErrorCodes.InvalidRequest, "Payload is empty.", null, cancellationToken)
                .ConfigureAwait(false);
            return;
        }

        if (!string.Equals(message.JsonRpc, JsonRpcVersion.V2, StringComparison.Ordinal))
        {
            await TrySendErrorAsync(
                    message.Id,
                    JsonRpcErrorCodes.InvalidRequest,
                    $"Expected 'jsonrpc' to be '{JsonRpcVersion.V2}'.",
                    $"Received '{message.JsonRpc ?? "<absent>"}'.",
                    cancellationToken)
                .ConfigureAwait(false);
            return;
        }

        if (string.IsNullOrWhiteSpace(message.Method))
        {
            await TrySendErrorAsync(
                    message.Id,
                    JsonRpcErrorCodes.InvalidRequest,
                    "Envelope is missing the 'method' member.",
                    null,
                    cancellationToken)
                .ConfigureAwait(false);
            return;
        }

        if (message.IsNotification)
        {
            HandleNotification(message);
            return;
        }

        // Dispatch off the read loop so the channel stays responsive during long operations.
        Task dispatch = Task.Run(() => DispatchRequestAsync(message, cancellationToken).AsTask(), CancellationToken.None);
        _dispatchTasks[dispatch] = 0;
        _ = dispatch.ContinueWith(
            static (completed, state) => ((ConcurrentDictionary<Task, byte>)state!).TryRemove(completed, out _),
            _dispatchTasks,
            CancellationToken.None,
            TaskContinuationOptions.ExecuteSynchronously,
            TaskScheduler.Default);
    }

    private void HandleNotification(JsonRpcIncoming message)
    {
        if (string.Equals(message.Method, EngineMethods.CancelRequest, StringComparison.Ordinal))
        {
            string? id = message.Params is { } p && p.ValueKind is JsonValueKind.Object
                && p.TryGetProperty("id", out JsonElement idElement)
                    ? IdKey(idElement)
                    : null;

            if (id is not null && _inFlight.TryGetValue(id, out CancellationTokenSource? cts))
            {
                _logger.Debug("jsonrpc", $"Cancelling in-flight request {id}.");
                cts.Cancel();
            }

            return;
        }

        // Unknown notifications are ignored by contract, so a newer UI can emit new
        // notifications against an older engine without breaking the session.
        _logger.Debug("jsonrpc", $"Ignoring unknown notification '{message.Method}'.");
    }

    private async ValueTask DispatchRequestAsync(JsonRpcIncoming message, CancellationToken cancellationToken)
    {
        string method = message.Method!;
        string idKey = IdKey(message.Id!.Value);

        using var requestScope = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        _inFlight[idKey] = requestScope;
        _session.EnterRequest();

        long startTicks = Environment.TickCount64;

        try
        {
            if (_session.State is SessionState.ShuttingDown)
            {
                throw new JsonRpcException(
                    JsonRpcErrorCodes.ShuttingDown,
                    "The engine is shutting down and is not accepting new requests.");
            }

            if (!_router.TryResolve(method, out RpcMethod resolved))
            {
                throw new JsonRpcException(
                    JsonRpcErrorCodes.MethodNotFound,
                    $"Method '{method}' is not implemented by contract version {ContractVersion.Current}.");
            }

            if (resolved.RequiresHandshake && _session.State is not SessionState.Ready)
            {
                throw JsonRpcException.EngineNotReady(method);
            }

            var context = new RpcRequestContext(
                method,
                message.Params,
                _session,
                _logger,
                SendNotificationAsync,
                (reason, graceMs) => _pendingShutdown = new ShutdownSignal(reason, graceMs));

            JsonElement result = await resolved.Handler(context, requestScope.Token).ConfigureAwait(false);

            await SendAsync(
                    new JsonRpcResponse { Id = message.Id, Result = result, ContractVersion = _session.NegotiatedContractVersion },
                    cancellationToken)
                .ConfigureAwait(false);

            _logger.Debug(
                "jsonrpc",
                string.Create(CultureInfo.InvariantCulture, $"{method} → ok in {Environment.TickCount64 - startTicks} ms."));
        }
        catch (OperationCanceledException) when (requestScope.IsCancellationRequested)
        {
            await TrySendErrorAsync(
                    message.Id,
                    JsonRpcErrorCodes.OperationCancelled,
                    $"'{method}' was cancelled.",
                    null,
                    CancellationToken.None)
                .ConfigureAwait(false);
        }
        catch (JsonRpcException ex)
        {
            _logger.Debug("jsonrpc", $"{method} → {JsonRpcErrorCodes.NameOf(ex.Code)}: {ex.Message}");
            await TrySendErrorAsync(message.Id, ex.Code, ex.Message, ex.Detail, CancellationToken.None, ex.Supported)
                .ConfigureAwait(false);
        }
        catch (Exception ex)
        {
            // Nothing is swallowed: the client always receives a structured error, and the full
            // exception lands in the engine log.
            _logger.Error("jsonrpc", $"Unhandled exception in '{method}'.", ex);
            await TrySendErrorAsync(
                    message.Id,
                    JsonRpcErrorCodes.InternalError,
                    $"'{method}' failed: {ex.Message}",
                    ex.ToString(),
                    CancellationToken.None,
                    exceptionType: ex.GetType().FullName)
                .ConfigureAwait(false);
        }
        finally
        {
            _inFlight.TryRemove(idKey, out _);
            _session.ExitRequest();
            await CompletePendingShutdownAsync().ConfigureAwait(false);
        }
    }

    /// <summary>
    /// Runs after the response to <c>engine.shutdown</c> has been flushed, so the client is
    /// guaranteed to see its reply before the channel closes.
    /// </summary>
    private async ValueTask CompletePendingShutdownAsync()
    {
        if (Interlocked.Exchange(ref _pendingShutdown, null) is not { } signal)
        {
            return;
        }

        _session.BeginShutdown();

        await TrySendEventAsync(
                new EngineShuttingDownEvent { Reason = signal.Reason, ExitCode = 0 },
                EngineJson.Context.EngineShuttingDownEvent)
            .ConfigureAwait(false);

        _shutdownRequested.TrySetResult(signal);
    }

    public ValueTask SendNotificationAsync(string method, JsonElement parameters, CancellationToken cancellationToken)
    {
        var notification = new JsonRpcNotification
        {
            Method = method,
            Params = parameters,
            ContractVersion = _session.NegotiatedContractVersion,
        };

        return WriteAsync(
            JsonSerializer.SerializeToUtf8Bytes(notification, EngineJson.Context.JsonRpcNotification),
            cancellationToken);
    }

    /// <summary>Sends an <c>engine.event</c> notification, swallowing a dead channel.</summary>
    public async ValueTask TrySendEventAsync<T>(
        T payload,
        System.Text.Json.Serialization.Metadata.JsonTypeInfo<T> typeInfo)
    {
        try
        {
            await SendNotificationAsync(
                    EngineMethods.Event,
                    JsonSerializer.SerializeToElement(payload, typeInfo),
                    CancellationToken.None)
                .ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is IOException or ObjectDisposedException or FrameProtocolException)
        {
            _logger.Debug("jsonrpc", $"Could not deliver notification: {ex.Message}");
        }
    }

    private ValueTask SendAsync(JsonRpcResponse response, CancellationToken cancellationToken)
        => WriteAsync(
            JsonSerializer.SerializeToUtf8Bytes(response, EngineJson.Context.JsonRpcResponse),
            cancellationToken);

    private async ValueTask TrySendErrorAsync(
        JsonElement? id,
        int code,
        string message,
        string? detail,
        CancellationToken cancellationToken,
        IReadOnlyList<string>? supported = null,
        string? exceptionType = null)
    {
        var data = new JsonRpcErrorData
        {
            ErrorName = JsonRpcErrorCodes.NameOf(code),
            Method = null,
            Detail = detail,
            ExceptionType = exceptionType,
            Supported = supported,
        };

        var response = new JsonRpcResponse
        {
            Id = id,
            ContractVersion = _session.NegotiatedContractVersion,
            Error = new JsonRpcError
            {
                Code = code,
                Message = message,
                Data = JsonSerializer.SerializeToElement(data, EngineJson.Context.JsonRpcErrorData),
            },
        };

        try
        {
            await SendAsync(response, cancellationToken).ConfigureAwait(false);
        }
        catch (Exception ex) when (ex is IOException or ObjectDisposedException or OperationCanceledException)
        {
            _logger.Debug("jsonrpc", $"Could not deliver error {code}: {ex.Message}");
        }
    }

    private ValueTask WriteAsync(byte[] payload, CancellationToken cancellationToken)
        => _writer.WriteFrameAsync(payload, cancellationToken);

    private async Task DrainDispatchesAsync()
    {
        Task[] pending = [.. _dispatchTasks.Keys];
        if (pending.Length == 0)
        {
            return;
        }

        // Bounded wait: a hung handler must not prevent the process from exiting.
        await Task.WhenAny(Task.WhenAll(pending), Task.Delay(TimeSpan.FromSeconds(2))).ConfigureAwait(false);
    }

    /// <summary>
    /// Stable dictionary key for a request id that preserves the JSON-RPC distinction between the
    /// number <c>1</c> and the string <c>"1"</c>.
    /// </summary>
    private static string IdKey(JsonElement id) => id.ValueKind switch
    {
        JsonValueKind.Number => "n:" + id.GetRawText(),
        JsonValueKind.String => "s:" + id.GetString(),
        _ => "o:" + id.GetRawText(),
    };

    public async ValueTask DisposeAsync()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;

        foreach (CancellationTokenSource cts in _inFlight.Values)
        {
            try
            {
                cts.Cancel();
            }
            catch (ObjectDisposedException)
            {
                // The dispatch scope already completed and disposed it.
            }
        }

        _inFlight.Clear();
        _reader.Dispose();
        await _writer.DisposeAsync().ConfigureAwait(false);
    }
}

public enum ChannelCloseReason
{
    ClientDisconnected,
    ShutdownRequested,
    Cancelled,
    ProtocolError,
}
