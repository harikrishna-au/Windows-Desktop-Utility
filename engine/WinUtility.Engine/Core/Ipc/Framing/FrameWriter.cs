using System.Globalization;
using System.Text;

namespace WinUtility.Engine.Core.Ipc.Framing;

/// <summary>
/// Writes <c>Content-Length</c> delimited frames to a duplex stream.
/// Writes are serialised through a semaphore: responses and notifications are produced
/// concurrently, and a partially interleaved frame would desynchronise the peer forever.
/// </summary>
public sealed class FrameWriter : IAsyncDisposable
{
    private readonly Stream _stream;
    private readonly SemaphoreSlim _writeLock = new(1, 1);
    private bool _disposed;

    public FrameWriter(Stream stream)
    {
        ArgumentNullException.ThrowIfNull(stream);
        _stream = stream;
    }

    public async ValueTask WriteFrameAsync(ReadOnlyMemory<byte> payload, CancellationToken cancellationToken)
    {
        ObjectDisposedException.ThrowIf(_disposed, this);

        if (payload.Length > FrameConstants.MaxPayloadBytes)
        {
            throw new FrameProtocolException(
                $"Refusing to send a {payload.Length} byte payload; the protocol limit is {FrameConstants.MaxPayloadBytes}.");
        }

        byte[] header = Encoding.ASCII.GetBytes(
            string.Create(
                CultureInfo.InvariantCulture,
                $"{FrameConstants.ContentLengthHeader}: {payload.Length}\r\n{FrameConstants.ContentTypeHeader}: {FrameConstants.ContentTypeValue}\r\n\r\n"));

        // One buffer, one write: keeps the header and payload atomic even on transports
        // that do not coalesce, and halves the syscall count.
        byte[] frame = new byte[header.Length + payload.Length];
        header.CopyTo(frame, 0);
        payload.Span.CopyTo(frame.AsSpan(header.Length));

        await _writeLock.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            await _stream.WriteAsync(frame, cancellationToken).ConfigureAwait(false);
            await _stream.FlushAsync(cancellationToken).ConfigureAwait(false);
        }
        finally
        {
            _writeLock.Release();
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;

        // Drain any in-flight write so the last response is never truncated.
        if (await _writeLock.WaitAsync(TimeSpan.FromSeconds(2)).ConfigureAwait(false))
        {
            _writeLock.Release();
        }

        _writeLock.Dispose();
    }
}
