using System.Threading.Channels;
using WinUtility.Engine.Core.Ipc.Transport;

namespace WinUtility.Tests.Infrastructure;

/// <summary>
/// A pair of connected in-memory streams, used to drive the real <c>JsonRpcServer</c> from a test
/// without creating an operating-system pipe.
/// </summary>
/// <remarks>
/// The point is coverage, not convenience: every layer above the transport — framing, envelope
/// validation, routing, the handshake state machine, error mapping, shutdown ordering — is
/// exercised deterministically and identically to production, with no timing dependence on the OS.
/// </remarks>
public sealed class InMemoryDuplexChannel : IDisposable
{
    private readonly QueueStream _clientToServer = new();
    private readonly QueueStream _serverToClient = new();

    public InMemoryDuplexChannel()
    {
        ServerStream = new DuplexStream(_clientToServer, _serverToClient, ownsStreams: false);
        ClientStream = new DuplexStream(_serverToClient, _clientToServer, ownsStreams: false);
    }

    /// <summary>The end handed to the engine.</summary>
    public Stream ServerStream { get; }

    /// <summary>The end the test drives.</summary>
    public Stream ClientStream { get; }

    /// <summary>Simulates the client vanishing, which the server must see as a clean EOF.</summary>
    public void CloseClient() => _clientToServer.CompleteWriting();

    public void Dispose()
    {
        ServerStream.Dispose();
        ClientStream.Dispose();
        _clientToServer.Dispose();
        _serverToClient.Dispose();
    }

    private sealed class QueueStream : Stream
    {
        private readonly Channel<byte[]> _chunks = Channel.CreateUnbounded<byte[]>();
        private ReadOnlyMemory<byte> _leftover;

        public override bool CanRead => true;

        public override bool CanWrite => true;

        public override bool CanSeek => false;

        public override long Length => throw new NotSupportedException();

        public override long Position
        {
            get => throw new NotSupportedException();
            set => throw new NotSupportedException();
        }

        public void CompleteWriting() => _chunks.Writer.TryComplete();

        public override async ValueTask<int> ReadAsync(
            Memory<byte> buffer,
            CancellationToken cancellationToken = default)
        {
            if (_leftover.IsEmpty)
            {
                try
                {
                    byte[] chunk = await _chunks.Reader.ReadAsync(cancellationToken).ConfigureAwait(false);
                    _leftover = chunk;
                }
                catch (ChannelClosedException)
                {
                    return 0;
                }
            }

            int count = Math.Min(buffer.Length, _leftover.Length);
            _leftover[..count].CopyTo(buffer);
            _leftover = _leftover[count..];
            return count;
        }

        public override ValueTask WriteAsync(
            ReadOnlyMemory<byte> buffer,
            CancellationToken cancellationToken = default)
        {
            _chunks.Writer.TryWrite(buffer.ToArray());
            return ValueTask.CompletedTask;
        }

        public override Task<int> ReadAsync(byte[] buffer, int offset, int count, CancellationToken cancellationToken)
            => ReadAsync(buffer.AsMemory(offset, count), cancellationToken).AsTask();

        public override Task WriteAsync(byte[] buffer, int offset, int count, CancellationToken cancellationToken)
            => WriteAsync(buffer.AsMemory(offset, count), cancellationToken).AsTask();

        public override int Read(byte[] buffer, int offset, int count)
            => ReadAsync(buffer.AsMemory(offset, count), CancellationToken.None).AsTask().GetAwaiter().GetResult();

        public override void Write(byte[] buffer, int offset, int count)
            => WriteAsync(buffer.AsMemory(offset, count), CancellationToken.None).AsTask().GetAwaiter().GetResult();

        public override void Flush()
        {
        }

        public override Task FlushAsync(CancellationToken cancellationToken) => Task.CompletedTask;

        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();

        public override void SetLength(long value) => throw new NotSupportedException();

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                CompleteWriting();
            }

            base.Dispose(disposing);
        }
    }
}
