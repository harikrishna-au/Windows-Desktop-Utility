using System.Buffers;
using System.Globalization;
using System.Text;

namespace WinUtility.Engine.Core.Ipc.Framing;

/// <summary>
/// Reads <c>Content-Length</c> delimited frames from a duplex stream.
/// Maintains its own buffer because a single stream read can return a partial header,
/// several headers, or a header plus part of the next frame's payload.
/// </summary>
public sealed class FrameReader : IDisposable
{
    private static readonly byte[] HeaderTerminator = "\r\n\r\n"u8.ToArray();

    private readonly Stream _stream;
    private byte[] _buffer;
    private int _start;
    private int _end;
    private bool _disposed;

    public FrameReader(Stream stream, int initialBufferSize = 8192)
    {
        ArgumentNullException.ThrowIfNull(stream);
        ArgumentOutOfRangeException.ThrowIfLessThan(initialBufferSize, 512);

        _stream = stream;
        _buffer = ArrayPool<byte>.Shared.Rent(initialBufferSize);
    }

    private int BufferedCount => _end - _start;

    /// <summary>
    /// Reads the next frame payload, or returns <c>null</c> when the peer closed the
    /// channel cleanly (EOF on a frame boundary).
    /// </summary>
    /// <exception cref="FrameProtocolException">The peer violated the framing rules.</exception>
    public async ValueTask<byte[]?> ReadFrameAsync(CancellationToken cancellationToken)
    {
        ObjectDisposedException.ThrowIf(_disposed, this);

        int headerLength = await ReadHeaderBlockAsync(cancellationToken).ConfigureAwait(false);
        if (headerLength < 0)
        {
            return null;
        }

        int contentLength = ParseContentLength(
            Encoding.ASCII.GetString(_buffer, _start, headerLength - HeaderTerminator.Length));

        Consume(headerLength);

        await EnsureBufferedAsync(contentLength, cancellationToken).ConfigureAwait(false);
        if (BufferedCount < contentLength)
        {
            throw new FrameProtocolException(
                $"Truncated frame: expected {contentLength} payload bytes, channel closed after {BufferedCount}.");
        }

        byte[] payload = _buffer.AsSpan(_start, contentLength).ToArray();
        Consume(contentLength);
        return payload;
    }

    /// <summary>
    /// Returns the length of the header block including its terminator, or -1 on clean EOF.
    /// </summary>
    private async ValueTask<int> ReadHeaderBlockAsync(CancellationToken cancellationToken)
    {
        int searchFrom = 0;

        while (true)
        {
            int terminatorIndex = _buffer.AsSpan(_start + searchFrom, Math.Max(0, BufferedCount - searchFrom))
                .IndexOf(HeaderTerminator);

            if (terminatorIndex >= 0)
            {
                return searchFrom + terminatorIndex + HeaderTerminator.Length;
            }

            // A terminator can straddle a read boundary, so rewind the search start.
            searchFrom = Math.Max(0, BufferedCount - (HeaderTerminator.Length - 1));

            if (BufferedCount > FrameConstants.MaxHeaderBytes)
            {
                throw new FrameProtocolException(
                    $"Frame header exceeded {FrameConstants.MaxHeaderBytes} bytes without a CRLFCRLF terminator.");
            }

            int read = await FillAsync(cancellationToken).ConfigureAwait(false);
            if (read == 0)
            {
                if (BufferedCount == 0)
                {
                    return -1;
                }

                throw new FrameProtocolException(
                    $"Channel closed mid-header after {BufferedCount} byte(s).");
            }
        }
    }

    private static int ParseContentLength(string headerBlock)
    {
        int? contentLength = null;
        ReadOnlySpan<char> remaining = headerBlock;

        while (!remaining.IsEmpty)
        {
            int breakIndex = remaining.IndexOf("\r\n", StringComparison.Ordinal);
            ReadOnlySpan<char> line;
            if (breakIndex < 0)
            {
                line = remaining.Trim();
                remaining = default;
            }
            else
            {
                line = remaining[..breakIndex].Trim();
                remaining = remaining[(breakIndex + 2)..];
            }

            if (line.IsEmpty)
            {
                continue;
            }

            int colon = line.IndexOf(':');
            if (colon <= 0)
            {
                throw new FrameProtocolException($"Malformed frame header line: '{line}'.");
            }

            ReadOnlySpan<char> name = line[..colon].Trim();
            ReadOnlySpan<char> value = line[(colon + 1)..].Trim();

            // Unknown headers are ignored by design so headers can be added in a MINOR revision.
            if (!name.Equals(FrameConstants.ContentLengthHeader, StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }

            if (!int.TryParse(value, NumberStyles.None, CultureInfo.InvariantCulture, out int parsed))
            {
                throw new FrameProtocolException($"Content-Length '{value}' is not a non-negative integer.");
            }

            contentLength = parsed;
        }

        if (contentLength is null)
        {
            throw new FrameProtocolException("Frame is missing the required Content-Length header.");
        }

        if (contentLength.Value > FrameConstants.MaxPayloadBytes)
        {
            throw new FrameProtocolException(
                $"Content-Length {contentLength.Value} exceeds the {FrameConstants.MaxPayloadBytes} byte limit.");
        }

        return contentLength.Value;
    }

    private async ValueTask EnsureBufferedAsync(int count, CancellationToken cancellationToken)
    {
        while (BufferedCount < count)
        {
            if (await FillAsync(cancellationToken).ConfigureAwait(false) == 0)
            {
                return;
            }
        }
    }

    private async ValueTask<int> FillAsync(CancellationToken cancellationToken)
    {
        Compact();

        if (_end == _buffer.Length)
        {
            Grow();
        }

        int read = await _stream
            .ReadAsync(_buffer.AsMemory(_end, _buffer.Length - _end), cancellationToken)
            .ConfigureAwait(false);

        _end += read;
        return read;
    }

    private void Compact()
    {
        if (_start == 0)
        {
            return;
        }

        if (BufferedCount > 0)
        {
            _buffer.AsSpan(_start, BufferedCount).CopyTo(_buffer);
        }

        _end -= _start;
        _start = 0;
    }

    private void Grow()
    {
        const int Ceiling = FrameConstants.MaxPayloadBytes + FrameConstants.MaxHeaderBytes;

        if (_buffer.Length >= Ceiling)
        {
            throw new FrameProtocolException("Frame buffer cannot grow beyond the protocol limit.");
        }

        int newSize = (int)Math.Min((long)_buffer.Length * 2, Ceiling);
        byte[] larger = ArrayPool<byte>.Shared.Rent(newSize);
        _buffer.AsSpan(0, _end).CopyTo(larger);
        ArrayPool<byte>.Shared.Return(_buffer);
        _buffer = larger;
    }

    private void Consume(int count)
    {
        _start += count;
        if (_start == _end)
        {
            _start = 0;
            _end = 0;
        }
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;
        ArrayPool<byte>.Shared.Return(_buffer);
        _buffer = [];
    }
}
