using System.Text;
using WinUtility.Engine.Core.Ipc.Framing;

namespace WinUtility.Tests;

/// <summary>
/// Framing is the layer where a bug is invisible until it corrupts a session under load, so it is
/// tested against split reads, coalesced reads, unknown headers, and hostile lengths rather than
/// only the happy path.
/// </summary>
public class FramingTests
{
    [Fact]
    public async Task RoundTripsASingleFrame()
    {
        using var stream = new MemoryStream();
        await using var writer = new FrameWriter(stream);
        await writer.WriteFrameAsync("""{"jsonrpc":"2.0"}"""u8.ToArray(), CancellationToken.None);

        stream.Position = 0;
        using var reader = new FrameReader(stream);
        byte[]? payload = await reader.ReadFrameAsync(CancellationToken.None);

        Assert.NotNull(payload);
        Assert.Equal("""{"jsonrpc":"2.0"}""", Encoding.UTF8.GetString(payload));
    }

    [Fact]
    public async Task ReadsSeveralFramesDeliveredInOneChunk()
    {
        byte[] buffer = Concat(Frame("""{"id":1}"""), Frame("""{"id":2}"""), Frame("""{"id":3}"""));

        using var stream = new MemoryStream(buffer);
        using var reader = new FrameReader(stream);

        Assert.Equal("""{"id":1}""", await ReadTextAsync(reader));
        Assert.Equal("""{"id":2}""", await ReadTextAsync(reader));
        Assert.Equal("""{"id":3}""", await ReadTextAsync(reader));
        Assert.Null(await reader.ReadFrameAsync(CancellationToken.None));
    }

    [Fact]
    public async Task ReassemblesAFrameSplitAcrossEveryPossibleBoundary()
    {
        byte[] frame = Frame("""{"method":"engine.ping","params":{"nonce":"abc"}}""");

        // A stream that yields one byte per read is the worst case a real pipe can produce, and
        // the case a naive "parse each chunk" decoder fails.
        using var stream = new DripStream(frame, bytesPerRead: 1);
        using var reader = new FrameReader(stream);

        Assert.Equal("""{"method":"engine.ping","params":{"nonce":"abc"}}""", await ReadTextAsync(reader));
    }

    [Fact]
    public async Task IgnoresUnknownHeaders()
    {
        byte[] frame = Encoding.UTF8.GetBytes(
            "Content-Length: 9\r\nX-Future-Header: whatever\r\nContent-Type: application/json\r\n\r\n{\"ok\":1}\u0020");

        using var stream = new MemoryStream(frame);
        using var reader = new FrameReader(stream);

        Assert.Equal("{\"ok\":1} ", await ReadTextAsync(reader));
    }

    [Fact]
    public async Task AcceptsCaseInsensitiveHeaderNames()
    {
        byte[] frame = Encoding.UTF8.GetBytes("content-LENGTH: 2\r\n\r\n{}");

        using var stream = new MemoryStream(frame);
        using var reader = new FrameReader(stream);

        Assert.Equal("{}", await ReadTextAsync(reader));
    }

    [Fact]
    public async Task ReturnsNullOnCleanEndOfStream()
    {
        using var stream = new MemoryStream([]);
        using var reader = new FrameReader(stream);

        Assert.Null(await reader.ReadFrameAsync(CancellationToken.None));
    }

    [Fact]
    public async Task RejectsAMissingContentLength()
    {
        using var stream = new MemoryStream(Encoding.UTF8.GetBytes("Content-Type: application/json\r\n\r\n{}"));
        using var reader = new FrameReader(stream);

        FrameProtocolException error = await Assert.ThrowsAsync<FrameProtocolException>(
            async () => await reader.ReadFrameAsync(CancellationToken.None));

        Assert.Contains("Content-Length", error.Message, StringComparison.Ordinal);
    }

    [Fact]
    public async Task RejectsANonNumericContentLength()
    {
        using var stream = new MemoryStream(Encoding.UTF8.GetBytes("Content-Length: banana\r\n\r\n{}"));
        using var reader = new FrameReader(stream);

        await Assert.ThrowsAsync<FrameProtocolException>(
            async () => await reader.ReadFrameAsync(CancellationToken.None));
    }

    [Fact]
    public async Task RejectsAPayloadLargerThanTheProtocolLimit()
    {
        long tooBig = FrameConstants.MaxPayloadBytes + 1L;
        using var stream = new MemoryStream(Encoding.UTF8.GetBytes($"Content-Length: {tooBig}\r\n\r\n"));
        using var reader = new FrameReader(stream);

        FrameProtocolException error = await Assert.ThrowsAsync<FrameProtocolException>(
            async () => await reader.ReadFrameAsync(CancellationToken.None));

        Assert.Contains("limit", error.Message, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public async Task RejectsATruncatedPayload()
    {
        using var stream = new MemoryStream(Encoding.UTF8.GetBytes("Content-Length: 20\r\n\r\n{\"short\":1}"));
        using var reader = new FrameReader(stream);

        FrameProtocolException error = await Assert.ThrowsAsync<FrameProtocolException>(
            async () => await reader.ReadFrameAsync(CancellationToken.None));

        Assert.Contains("Truncated", error.Message, StringComparison.Ordinal);
    }

    [Fact]
    public async Task RejectsAHeaderBlockThatNeverTerminates()
    {
        byte[] endless = Encoding.ASCII.GetBytes(new string('x', FrameConstants.MaxHeaderBytes + 64));

        using var stream = new MemoryStream(endless);
        using var reader = new FrameReader(stream);

        await Assert.ThrowsAsync<FrameProtocolException>(
            async () => await reader.ReadFrameAsync(CancellationToken.None));
    }

    [Fact]
    public async Task HandlesPayloadsLargerThanTheInitialBuffer()
    {
        string big = new('a', 512 * 1024);
        string json = $$"""{"payload":"{{big}}"}""";

        using var stream = new MemoryStream(Frame(json));
        using var reader = new FrameReader(stream, initialBufferSize: 512);

        Assert.Equal(json, await ReadTextAsync(reader));
    }

    [Fact]
    public async Task PreservesMultiByteCharacters()
    {
        const string Json = """{"path":"C:\\Users\\日本語\\Ordner ü\\📁"}""";

        using var stream = new MemoryStream(Frame(Json));
        using var reader = new FrameReader(stream);

        Assert.Equal(Json, await ReadTextAsync(reader));
    }

    [Fact]
    public async Task WriterRefusesAnOversizePayload()
    {
        using var stream = new MemoryStream();
        await using var writer = new FrameWriter(stream);

        await Assert.ThrowsAsync<FrameProtocolException>(
            async () => await writer.WriteFrameAsync(
                new byte[FrameConstants.MaxPayloadBytes + 1],
                CancellationToken.None));
    }

    [Fact]
    public async Task ConcurrentWritesAreNeverInterleaved()
    {
        using var stream = new MemoryStream();
        await using var writer = new FrameWriter(stream);

        // Each payload is distinctive; if the writer let two frames interleave, the reader would
        // see a corrupt length or mixed content.
        await Task.WhenAll(
            Enumerable.Range(0, 64).Select(i =>
                writer.WriteFrameAsync(
                    Encoding.UTF8.GetBytes($$"""{"id":{{i}},"filler":"{{new string((char)('a' + (i % 26)), 200)}}"}"""),
                    CancellationToken.None).AsTask()));

        stream.Position = 0;
        using var reader = new FrameReader(stream);

        var seen = new HashSet<int>();
        for (int i = 0; i < 64; i++)
        {
            string text = await ReadTextAsync(reader);
            using var document = System.Text.Json.JsonDocument.Parse(text);
            Assert.True(seen.Add(document.RootElement.GetProperty("id").GetInt32()));
        }

        Assert.Equal(64, seen.Count);
    }

    private static async Task<string> ReadTextAsync(FrameReader reader)
    {
        byte[]? payload = await reader.ReadFrameAsync(CancellationToken.None);
        Assert.NotNull(payload);
        return Encoding.UTF8.GetString(payload);
    }

    private static byte[] Frame(string payload)
    {
        byte[] body = Encoding.UTF8.GetBytes(payload);
        byte[] header = Encoding.ASCII.GetBytes($"Content-Length: {body.Length}\r\n\r\n");
        return Concat(header, body);
    }

    private static byte[] Concat(params byte[][] parts)
    {
        byte[] result = new byte[parts.Sum(p => p.Length)];
        int offset = 0;
        foreach (byte[] part in parts)
        {
            part.CopyTo(result, offset);
            offset += part.Length;
        }

        return result;
    }

    /// <summary>A stream that returns a fixed, small number of bytes per read.</summary>
    private sealed class DripStream(byte[] content, int bytesPerRead) : Stream
    {
        private int _position;

        public override bool CanRead => true;

        public override bool CanSeek => false;

        public override bool CanWrite => false;

        public override long Length => content.Length;

        public override long Position
        {
            get => _position;
            set => throw new NotSupportedException();
        }

        public override int Read(byte[] buffer, int offset, int count)
            => Read(buffer.AsSpan(offset, count));

        public override int Read(Span<byte> buffer)
        {
            int available = Math.Min(Math.Min(bytesPerRead, buffer.Length), content.Length - _position);
            if (available <= 0)
            {
                return 0;
            }

            content.AsSpan(_position, available).CopyTo(buffer);
            _position += available;
            return available;
        }

        public override ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken = default)
            => ValueTask.FromResult(Read(buffer.Span));

        public override void Flush()
        {
        }

        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();

        public override void SetLength(long value) => throw new NotSupportedException();

        public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();
    }
}
