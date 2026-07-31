using System.Text.Json;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;
using WinUtility.Engine.Core.Lifecycle;
using WinUtility.Tests.Infrastructure;

namespace WinUtility.Tests;

/// <summary>
/// Drives the real server over an in-memory channel. These cases are the executable form of the
/// conformance checklist in docs/IPC_CONTRACT.md §11.
/// </summary>
public class JsonRpcServerTests
{
    // The EngineReady notification is emitted by EngineHost when a client attaches, so it is
    // covered end to end against the real engine binary in
    // flutter_ui/test/integration/ipc_conformance_test.dart rather than faked here.

    [Fact]
    public async Task CompletesAHandshakeAndReportsItsIdentity()
    {
        await using var harness = new TestRpcHarness();

        JsonElement response = await harness.HandshakeAsync();
        JsonElement result = response.GetProperty("result");

        Assert.Equal("2.0", response.GetProperty("jsonrpc").GetString());
        Assert.Equal("1.0", response.GetProperty("v").GetString());
        Assert.Equal("WinUtility.Engine", result.GetProperty("engineName").GetString());
        Assert.Equal("1.0", result.GetProperty("contractVersion").GetString());
        Assert.Contains("1.0", result.GetProperty("supportedContractVersions")
            .EnumerateArray().Select(v => v.GetString()));
        Assert.False(result.GetProperty("elevated").GetBoolean());
        Assert.Equal(SessionState.Ready, harness.Session.State);
    }

    [Fact]
    public async Task RefusesEveryMethodBeforeTheHandshake()
    {
        await using var harness = new TestRpcHarness();

        foreach (string method in new[]
        {
            EngineMethods.Ping,
            EngineMethods.GetStatus,
            EngineMethods.Echo,
            EngineMethods.Shutdown,
        })
        {
            JsonElement response = await harness.SendRequestAsync(method, new { nonce = "n" });
            Assert.Equal(
                JsonRpcErrorCodes.EngineNotReady,
                response.GetProperty("error").GetProperty("code").GetInt32());
        }
    }

    [Fact]
    public async Task RefusesASecondHandshake()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        JsonElement response = await harness.HandshakeAsync();

        Assert.Equal(
            JsonRpcErrorCodes.InvalidState,
            response.GetProperty("error").GetProperty("code").GetInt32());
    }

    [Fact]
    public async Task RejectsAnUnsupportedContractVersionAndSaysWhatItSupports()
    {
        await using var harness = new TestRpcHarness();

        JsonElement response = await harness.HandshakeAsync(contractVersion: "2.0");
        JsonElement error = response.GetProperty("error");

        Assert.Equal(JsonRpcErrorCodes.UnsupportedContractVersion, error.GetProperty("code").GetInt32());
        Assert.Equal(
            "UnsupportedContractVersion",
            error.GetProperty("data").GetProperty("errorName").GetString());
        Assert.Contains(
            "1.0",
            error.GetProperty("data").GetProperty("supported").EnumerateArray().Select(v => v.GetString()));
    }

    [Theory]
    [InlineData("clientVersion")]
    [InlineData("clientName")]
    public async Task RejectsAHandshakeMissingARequiredField(string omitted)
    {
        await using var harness = new TestRpcHarness();

        var parameters = new Dictionary<string, object?>
        {
            ["clientName"] = "test-client",
            ["clientVersion"] = "1.0.0",
            ["contractVersion"] = "1.0",
        };
        parameters.Remove(omitted);

        JsonElement response = await harness.SendRequestAsync(EngineMethods.Handshake, parameters);

        Assert.Equal(
            JsonRpcErrorCodes.InvalidParams,
            response.GetProperty("error").GetProperty("code").GetInt32());
    }

    [Fact]
    public async Task PingEchoesTheNonceAndReportsUptime()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        JsonElement result = (await harness.SendRequestAsync(EngineMethods.Ping, new { nonce = "abc-123" }))
            .GetProperty("result");

        Assert.Equal("abc-123", result.GetProperty("nonce").GetString());
        Assert.True(result.GetProperty("uptimeMs").GetDouble() >= 0);
        Assert.True(result.GetProperty("serverTimeUnixMs").GetInt64() > 0);
    }

    [Fact]
    public async Task PingWithoutANonceIsInvalidParams()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        JsonElement response = await harness.SendRequestAsync(EngineMethods.Ping, new { });

        Assert.Equal(
            JsonRpcErrorCodes.InvalidParams,
            response.GetProperty("error").GetProperty("code").GetInt32());
    }

    [Fact]
    public async Task StatusReportsTheNegotiatedSession()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        JsonElement result = (await harness.SendRequestAsync(EngineMethods.GetStatus)).GetProperty("result");

        Assert.Equal("ready", result.GetProperty("state").GetString());
        Assert.Equal("1.0", result.GetProperty("contractVersion").GetString());
        Assert.Equal("pipe", result.GetProperty("transport").GetString());
        Assert.True(result.GetProperty("requestsHandled").GetInt64() >= 2);
        Assert.True(result.GetProperty("workingSetBytes").GetInt64() > 0);
    }

    [Theory]
    [InlineData("""{"nested":{"deep":[1,2,{"x":null}]}}""")]
    [InlineData("""{"unicode":"C:\\Users\\日本語\\📁","escaped":"line\nbreak\ttab\"quote"}""")]
    [InlineData("""[1,2,3,"four",null,true,-0.5,1e10]""")]
    [InlineData("\"a plain string\"")]
    [InlineData("null")]
    [InlineData("12345")]
    public async Task EchoRoundTripsArbitraryJsonWithoutLoss(string payloadJson)
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        int id = harness.NextId();
        await harness.SendRawAsync(
            $$$"""{"jsonrpc":"2.0","v":"1.0","id":{{{id}}},"method":"engine.echo","params":{"payload":{{{payloadJson}}}}}""");

        JsonElement result = (await harness.ReadUntilIdAsync(id)).GetProperty("result");

        // Compared after normalising both sides through the same writer: the contract guarantees
        // the payload's *value* survives, not a particular choice of escape sequences.
        using var expected = JsonDocument.Parse(payloadJson);
        Assert.Equal(
            JsonSerializer.Serialize(expected.RootElement),
            JsonSerializer.Serialize(result.GetProperty("payload")));
    }

    [Fact]
    public async Task NonAsciiTextTravelsAsUtf8RatherThanEscapeSequences()
    {
        // File paths are the engine's main payload from stage 3 onwards, and escaping every
        // non-ASCII character to \uXXXX would triple the bytes for a CJK or accented path.
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        int id = harness.NextId();
        await harness.SendRawAsync(
            $$$"""{"jsonrpc":"2.0","v":"1.0","id":{{{id}}},"method":"engine.echo","params":{"payload":"C:\\Benutzer\\日本語"}}""");

        JsonElement response = await harness.ReadUntilIdAsync(id);
        string rawText = response.GetProperty("result").GetProperty("payload").GetRawText();

        Assert.Contains("日本語", rawText, StringComparison.Ordinal);
        Assert.DoesNotContain("\\u", rawText, StringComparison.Ordinal);
    }

    [Fact]
    public async Task EchoRejectsAnOmittedPayloadButAcceptsAnExplicitNull()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        JsonElement omitted = await harness.SendRequestAsync(EngineMethods.Echo, new { });
        Assert.Equal(
            JsonRpcErrorCodes.InvalidParams,
            omitted.GetProperty("error").GetProperty("code").GetInt32());

        int id = harness.NextId();
        await harness.SendRawAsync(
            $$$"""{"jsonrpc":"2.0","v":"1.0","id":{{{id}}},"method":"engine.echo","params":{"payload":null}}""");

        JsonElement explicitNull = await harness.ReadUntilIdAsync(id);
        Assert.Equal(
            JsonValueKind.Null,
            explicitNull.GetProperty("result").GetProperty("payload").ValueKind);
    }

    [Fact]
    public async Task UnknownMethodsAreMethodNotFound()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        // Must not collide with registered disk.*/packages.*/files.* methods.
        JsonElement response = await harness.SendRequestAsync("future.featureX", new { });
        JsonElement error = response.GetProperty("error");

        Assert.Equal(JsonRpcErrorCodes.MethodNotFound, error.GetProperty("code").GetInt32());
        Assert.Contains("future.featureX", error.GetProperty("message").GetString()!, StringComparison.Ordinal);
    }

    [Fact]
    public async Task RejectsAnEnvelopeWithTheWrongJsonRpcVersion()
    {
        await using var harness = new TestRpcHarness();

        JsonElement response = await harness.SendRequestAsync(
            EngineMethods.Handshake,
            new { clientName = "x", clientVersion = "1.0.0", contractVersion = "1.0" },
            jsonRpcVersion: "1.0");

        Assert.Equal(
            JsonRpcErrorCodes.InvalidRequest,
            response.GetProperty("error").GetProperty("code").GetInt32());
    }

    [Fact]
    public async Task RejectsAnEnvelopeWithoutAMethod()
    {
        await using var harness = new TestRpcHarness();
        await harness.SendRawAsync("""{"jsonrpc":"2.0","v":"1.0","id":99}""");

        JsonElement response = await harness.ReadUntilIdAsync(99);

        Assert.Equal(
            JsonRpcErrorCodes.InvalidRequest,
            response.GetProperty("error").GetProperty("code").GetInt32());
    }

    [Fact]
    public async Task RejectsAPayloadThatIsNotJson()
    {
        await using var harness = new TestRpcHarness();
        await harness.SendRawAsync("this is not json");

        JsonElement response = await harness.ReadFrameAsync();

        Assert.Equal(
            JsonRpcErrorCodes.ParseError,
            response.GetProperty("error").GetProperty("code").GetInt32());
        Assert.Equal(JsonValueKind.Null, response.GetProperty("id").ValueKind);
    }

    [Fact]
    public async Task RejectsPositionalParameters()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        int id = harness.NextId();
        await harness.SendRawAsync(
            $$"""{"jsonrpc":"2.0","v":"1.0","id":{{id}},"method":"engine.ping","params":["nonce"]}""");

        JsonElement response = await harness.ReadUntilIdAsync(id);

        Assert.Equal(
            JsonRpcErrorCodes.InvalidParams,
            response.GetProperty("error").GetProperty("code").GetInt32());
    }

    [Fact]
    public async Task PreservesStringRequestIdsExactly()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        await harness.SendRawAsync(
            """{"jsonrpc":"2.0","v":"1.0","id":"req-7","method":"engine.ping","params":{"nonce":"n"}}""");

        JsonElement response = await harness.ReadFrameAsync();

        Assert.Equal(JsonValueKind.String, response.GetProperty("id").ValueKind);
        Assert.Equal("req-7", response.GetProperty("id").GetString());
    }

    [Fact]
    public async Task IgnoresUnknownEnvelopeMembersAndUnknownNotifications()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        // A newer client may add envelope members and emit notifications this engine has never
        // heard of; both must be tolerated rather than breaking the session.
        await harness.SendNotificationAsync("client.somethingNew", new { anything = true });
        await harness.SendRawAsync(
            """{"jsonrpc":"2.0","v":"1.0","id":4242,"method":"engine.ping","params":{"nonce":"n"},"futureMember":{"a":1}}""");

        JsonElement response = await harness.ReadUntilIdAsync(4242);
        Assert.Equal("n", response.GetProperty("result").GetProperty("nonce").GetString());
    }

    [Fact]
    public async Task ShutdownRepliesBeforeClosingAndSignalsTheHost()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        JsonElement response = await harness.SendRequestAsync(
            EngineMethods.Shutdown,
            new { reason = "test", graceMs = 100 });

        Assert.True(response.GetProperty("result").GetProperty("accepted").GetBoolean());
        Assert.Equal(100, response.GetProperty("result").GetProperty("willExitInMs").GetInt32());

        JsonElement shuttingDown = await harness.ReadEventAsync(EngineEventTypes.EngineShuttingDown);
        Assert.Equal("test", shuttingDown.GetProperty("reason").GetString());

        ShutdownSignal signal = await harness.ShutdownRequested.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.Equal("test", signal.Reason);
        Assert.Equal(SessionState.ShuttingDown, harness.Session.State);
    }

    [Fact]
    public async Task ClampsAnAbsurdShutdownGrace()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        JsonElement response = await harness.SendRequestAsync(
            EngineMethods.Shutdown,
            new { reason = "test", graceMs = 10_000_000 });

        Assert.Equal(30_000, response.GetProperty("result").GetProperty("willExitInMs").GetInt32());
    }

    [Fact]
    public async Task RefusesNewRequestsWhileShuttingDown()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();
        await harness.SendRequestAsync(EngineMethods.Shutdown, new { reason = "test", graceMs = 0 });
        await harness.ShutdownRequested.WaitAsync(TimeSpan.FromSeconds(5));

        JsonElement response = await harness.SendRequestAsync(EngineMethods.Ping, new { nonce = "n" });

        Assert.Equal(
            JsonRpcErrorCodes.ShuttingDown,
            response.GetProperty("error").GetProperty("code").GetInt32());
    }

    [Fact]
    public async Task ClientDisconnectEndsTheLoopCleanly()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        harness.DisconnectClient();

        ChannelCloseReason reason = await harness.Serving.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.Equal(ChannelCloseReason.ClientDisconnected, reason);
    }

    [Fact]
    public async Task AFramingViolationClosesTheChannelWithAParseError()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        await harness.SendUnframedAsync("Content-Length: not-a-number\r\n\r\n{}");

        JsonElement response = await harness.ReadFrameAsync();
        Assert.Equal(
            JsonRpcErrorCodes.ParseError,
            response.GetProperty("error").GetProperty("code").GetInt32());

        ChannelCloseReason reason = await harness.Serving.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.Equal(ChannelCloseReason.ProtocolError, reason);
    }

    [Fact]
    public async Task NotificationsNeverReceiveAResponse()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        // Send two notifications, then one request. If notifications were answered, the next
        // frames on the wire would be their responses rather than the request's.
        await harness.SendNotificationAsync(EngineMethods.CancelRequest, new { id = 1 });
        await harness.SendNotificationAsync("client.unknownNotification", new { anything = true });

        int id = harness.NextId();
        await harness.SendRawAsync(
            $$$"""{"jsonrpc":"2.0","v":"1.0","id":{{{id}}},"method":"engine.ping","params":{"nonce":"after"}}""");

        JsonElement next = await harness.ReadFrameAsync();
        Assert.Equal(id, next.GetProperty("id").GetInt32());
        Assert.Equal("after", next.GetProperty("result").GetProperty("nonce").GetString());
    }

    [Fact]
    public async Task ServesConcurrentRequestsWithoutHeadOfLineBlocking()
    {
        await using var harness = new TestRpcHarness();
        await harness.HandshakeAsync();

        const int Count = 25;
        var ids = new List<int>(Count);
        for (int i = 0; i < Count; i++)
        {
            int id = harness.NextId();
            ids.Add(id);
            await harness.SendRawAsync(
                $$$"""{"jsonrpc":"2.0","v":"1.0","id":{{{id}}},"method":"engine.ping","params":{"nonce":"n{{{i}}}"}}""");
        }

        var answered = new HashSet<int>();
        while (answered.Count < Count)
        {
            JsonElement message = await harness.ReadFrameAsync();
            if (message.TryGetProperty("id", out JsonElement id) && id.ValueKind is JsonValueKind.Number)
            {
                answered.Add(id.GetInt32());
            }
        }

        Assert.Equal(ids.OrderBy(i => i), answered.OrderBy(i => i));
    }
}
