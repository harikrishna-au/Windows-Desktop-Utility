namespace WinUtility.Engine.Core.Ipc.Transport;

/// <summary>
/// Presents a separate read stream and write stream as one duplex stream, so the framing layer
/// does not need to know whether it is talking to a pipe or to a stdin/stdout pair.
/// </summary>
public sealed class DuplexStream : Stream
{
    private readonly Stream _readSide;
    private readonly Stream _writeSide;
    private readonly bool _ownsStreams;

    public DuplexStream(Stream readSide, Stream writeSide, bool ownsStreams = true)
    {
        ArgumentNullException.ThrowIfNull(readSide);
        ArgumentNullException.ThrowIfNull(writeSide);

        _readSide = readSide;
        _writeSide = writeSide;
        _ownsStreams = ownsStreams;
    }

    public override bool CanRead => true;

    public override bool CanWrite => true;

    public override bool CanSeek => false;

    public override long Length => throw new NotSupportedException();

    public override long Position
    {
        get => throw new NotSupportedException();
        set => throw new NotSupportedException();
    }

    public override int Read(byte[] buffer, int offset, int count) => _readSide.Read(buffer, offset, count);

    public override int Read(Span<byte> buffer) => _readSide.Read(buffer);

    public override ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken = default)
        => _readSide.ReadAsync(buffer, cancellationToken);

    public override Task<int> ReadAsync(byte[] buffer, int offset, int count, CancellationToken cancellationToken)
        => _readSide.ReadAsync(buffer, offset, count, cancellationToken);

    public override void Write(byte[] buffer, int offset, int count) => _writeSide.Write(buffer, offset, count);

    public override void Write(ReadOnlySpan<byte> buffer) => _writeSide.Write(buffer);

    public override ValueTask WriteAsync(ReadOnlyMemory<byte> buffer, CancellationToken cancellationToken = default)
        => _writeSide.WriteAsync(buffer, cancellationToken);

    public override Task WriteAsync(byte[] buffer, int offset, int count, CancellationToken cancellationToken)
        => _writeSide.WriteAsync(buffer, offset, count, cancellationToken);

    public override void Flush() => _writeSide.Flush();

    public override Task FlushAsync(CancellationToken cancellationToken) => _writeSide.FlushAsync(cancellationToken);

    public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();

    public override void SetLength(long value) => throw new NotSupportedException();

    protected override void Dispose(bool disposing)
    {
        if (disposing && _ownsStreams)
        {
            _readSide.Dispose();
            _writeSide.Dispose();
        }

        base.Dispose(disposing);
    }
}
