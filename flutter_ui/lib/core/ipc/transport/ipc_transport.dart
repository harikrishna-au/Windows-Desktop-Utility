import 'dart:async';
import 'dart:typed_data';

/// A byte-oriented, bidirectional channel to the engine.
///
/// There is one production implementation, `StdioTransport`, so the interface exists for a
/// narrower reason than pluggability: it lets the unit tests substitute an in-memory engine and
/// cover everything above this line (framing, request correlation, handshake, heartbeat, error
/// mapping, disconnect handling) without spawning a process or touching the operating system.
/// Failure modes that are hard to provoke against a real engine are trivial to provoke against a
/// fake one, and those are the paths that matter most.
abstract interface class IpcTransport {
  /// `stdio`, matching the handshake's `transport` field.
  String get kind;

  /// Human-readable endpoint for diagnostics.
  String get endpoint;

  bool get isConnected;

  /// Opens the channel. Throws [IpcTransportException] on failure.
  Future<void> connect();

  /// Raw bytes from the engine, in arrival order. Closing the channel closes this stream.
  Stream<Uint8List> get incoming;

  /// Writes one complete frame. Implementations must not interleave concurrent writes.
  Future<void> send(Uint8List frame);

  Future<void> close();
}

/// Serialises writes so that concurrent [IpcTransport.send] calls cannot interleave.
///
/// This is not an optimisation. The UI fires requests concurrently — a heartbeat overlapping a
/// scan, or a screen issuing several calls at once — and two writers sharing an `IOSink` will
/// either interleave halves of two frames on the wire or, on Dart's `Socket`, throw
/// `StreamSink is bound to a stream` when one `flush()` starts while another is in progress.
/// Both failures look like a dead engine to the layer above, so the queue belongs here rather
/// than being every caller's problem.
class FrameWriteQueue {
  Future<void> _tail = Future<void>.value();

  /// Runs [write] after every previously queued write has finished.
  Future<void> enqueue(Future<void> Function() write) {
    // The chain must not break on failure: one rejected write still has to let the next one
    // run, otherwise a single error would wedge the channel permanently.
    final Future<void> queued = _tail.then((_) => write(), onError: (Object _) => write());
    _tail = queued.catchError((Object _) {});
    return queued;
  }

  /// Completes once everything queued so far has been written.
  Future<void> drain() => _tail;
}

/// Raised when a transport cannot be opened or fails mid-session.
class IpcTransportException implements Exception {
  const IpcTransportException(this.message, {this.endpoint, this.osErrorCode});

  final String message;
  final String? endpoint;
  final int? osErrorCode;

  @override
  String toString() {
    final StringBuffer buffer = StringBuffer('IpcTransportException: $message');
    if (endpoint != null) {
      buffer.write(' [endpoint: $endpoint]');
    }
    if (osErrorCode != null) {
      buffer.write(' [os error: $osErrorCode]');
    }
    return buffer.toString();
  }
}
