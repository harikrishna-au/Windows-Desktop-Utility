using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;
using WinUtility.Engine.Core.Lifecycle;

namespace WinUtility.Engine.Modules.Diagnostics;

/// <summary>
/// The <c>engine.*</c> namespace: handshake, liveness, status, echo, and cooperative shutdown.
/// This is the whole v1.0 method surface; later stages add sibling modules that register into the
/// same router without touching this one.
/// </summary>
public sealed class EngineModule
{
    private const int DefaultGraceMs = 2000;
    private const int MaxGraceMs = 30_000;

    private readonly EngineSession _session;
    private readonly string _engineVersion;

    public EngineModule(EngineSession session, string engineVersion)
    {
        ArgumentNullException.ThrowIfNull(session);
        _session = session;
        _engineVersion = engineVersion;
    }

    public void RegisterInto(RpcRouter router)
    {
        ArgumentNullException.ThrowIfNull(router);

        router
            .Register(EngineMethods.Handshake, HandshakeAsync, requiresHandshake: false)
            .Register(EngineMethods.Ping, PingAsync)
            .Register(EngineMethods.GetStatus, GetStatusAsync)
            .Register(EngineMethods.Echo, EchoAsync)
            .Register(EngineMethods.Shutdown, ShutdownAsync);
    }

    private ValueTask<JsonElement> HandshakeAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        if (_session.State is not SessionState.Connected)
        {
            throw JsonRpcException.InvalidState(
                $"The handshake has already completed for this session (state '{_session.StateName}').");
        }

        HandshakeParams request = context.BindParams(EngineJson.Context.HandshakeParams);

        if (string.IsNullOrWhiteSpace(request.ClientName))
        {
            throw JsonRpcException.InvalidParams("'clientName' is required.");
        }

        if (string.IsNullOrWhiteSpace(request.ClientVersion))
        {
            throw JsonRpcException.InvalidParams("'clientVersion' is required.");
        }

        if (!ContractVersion.TryNegotiate(request.ContractVersion, out string? negotiated, out string? failureReason))
        {
            throw new JsonRpcException(
                JsonRpcErrorCodes.UnsupportedContractVersion,
                failureReason,
                detail: $"Requested '{request.ContractVersion ?? "<absent>"}'.",
                supported: ContractVersion.Supported);
        }

        _session.CompleteHandshake(
            negotiated,
            request.ClientName,
            request.ClientVersion,
            request.ProcessId,
            request.Capabilities);

        double handshakeMs = _session.Uptime.Elapsed.TotalMilliseconds;

        context.Logger.Info(
            "handshake",
            string.Create(
                CultureInfo.InvariantCulture,
                $"{request.ClientName} {request.ClientVersion} (pid {request.ProcessId?.ToString(CultureInfo.InvariantCulture) ?? "?"}) negotiated contract v{negotiated} in {handshakeMs:F1} ms."));

        var result = new HandshakeResult
        {
            EngineName = "WinUtility.Engine",
            EngineVersion = _engineVersion,
            ContractVersion = negotiated,
            SupportedContractVersions = ContractVersion.Supported,
            ProcessId = Environment.ProcessId,
            Elevated = Environment.IsPrivilegedProcess,
            Runtime = RuntimeInformation.FrameworkDescription,
            OperatingSystem = RuntimeInformation.OSDescription,
            Architecture = RuntimeInformation.ProcessArchitecture.ToString(),
            Transport = _session.TransportKind,
            Capabilities = EngineCapabilities.All,
            StartedAtUtc = _session.ProcessStartUtc.UtcDateTime.ToString("O", CultureInfo.InvariantCulture),
            ServerTimeUtc = DateTime.UtcNow.ToString("O", CultureInfo.InvariantCulture),
            HandshakeMs = Math.Round(handshakeMs, 2),
        };

        return ValueTask.FromResult(RpcRequestContext.Ok(result, EngineJson.Context.HandshakeResult));
    }

    private ValueTask<JsonElement> PingAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        PingParams request = context.BindParams(EngineJson.Context.PingParams);

        if (string.IsNullOrEmpty(request.Nonce))
        {
            throw JsonRpcException.InvalidParams("'nonce' is required so the client can correlate the reply.");
        }

        var result = new PingResult
        {
            Nonce = request.Nonce,
            ServerTimeUnixMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(),
            UptimeMs = Math.Round(_session.Uptime.Elapsed.TotalMilliseconds, 2),
        };

        return ValueTask.FromResult(RpcRequestContext.Ok(result, EngineJson.Context.PingResult));
    }

    private ValueTask<JsonElement> GetStatusAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        using var process = Process.GetCurrentProcess();

        var result = new StatusResult
        {
            State = _session.StateName,
            UptimeMs = Math.Round(_session.Uptime.Elapsed.TotalMilliseconds, 2),
            ProcessId = Environment.ProcessId,
            Elevated = Environment.IsPrivilegedProcess,
            ContractVersion = _session.NegotiatedContractVersion,
            Transport = _session.TransportKind,
            Endpoint = _session.Endpoint,
            ActiveRequests = _session.ActiveRequests,
            RequestsHandled = _session.RequestsHandled,
            ManagedMemoryBytes = GC.GetTotalMemory(forceFullCollection: false),
            WorkingSetBytes = process.WorkingSet64,
        };

        return ValueTask.FromResult(RpcRequestContext.Ok(result, EngineJson.Context.StatusResult));
    }

    private ValueTask<JsonElement> EchoAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        EchoParams request = context.BindParams(EngineJson.Context.EchoParams);

        if (request.Payload.ValueKind is JsonValueKind.Undefined)
        {
            throw JsonRpcException.InvalidParams(
                "'payload' is required. An explicit null is a valid payload; omitting the property is not.");
        }

        var result = new EchoResult
        {
            Payload = request.Payload,
            PayloadBytes = System.Text.Encoding.UTF8.GetByteCount(request.Payload.GetRawText()),
        };

        return ValueTask.FromResult(RpcRequestContext.Ok(result, EngineJson.Context.EchoResult));
    }

    private ValueTask<JsonElement> ShutdownAsync(RpcRequestContext context, CancellationToken cancellationToken)
    {
        ShutdownParams request = context.BindParams(EngineJson.Context.ShutdownParams);

        int graceMs = Math.Clamp(request.GraceMs ?? DefaultGraceMs, 0, MaxGraceMs);
        string reason = string.IsNullOrWhiteSpace(request.Reason) ? "Client requested shutdown." : request.Reason;

        context.Logger.Info("lifecycle", $"Shutdown accepted: {reason} (grace {graceMs} ms).");
        context.RequestShutdown(reason, graceMs);

        var result = new ShutdownResult { Accepted = true, WillExitInMs = graceMs };
        return ValueTask.FromResult(RpcRequestContext.Ok(result, EngineJson.Context.ShutdownResult));
    }
}
