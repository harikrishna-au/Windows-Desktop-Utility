import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'ipc_transport.dart';

/// Framed JSON-RPC over the engine's stdin and stdout. The only channel the UI process opens.
///
/// The pipe pair comes from `Process.start`, so the UI never names, creates, or opens a kernel
/// object itself — which is what keeps the Windows API out of this process entirely.
///
/// Stdout is therefore a binary data channel and not a log. The engine writes every diagnostic to
/// stderr, and a stray `Console.WriteLine` on the engine side would corrupt the stream rather than
/// merely look untidy; the framing layer reports that as a protocol violation instead of trying to
/// resynchronise.
class StdioTransport implements IpcTransport {
  StdioTransport(this._process);

  final Process _process;
  final FrameWriteQueue _writes = FrameWriteQueue();

  StreamController<Uint8List>? _incoming;
  StreamSubscription<List<int>>? _subscription;
  bool _connected = false;

  @override
  String get kind => 'stdio';

  @override
  String get endpoint => 'stdio (pid ${_process.pid})';

  @override
  bool get isConnected => _connected;

  @override
  Stream<Uint8List> get incoming => _incoming?.stream ?? const Stream<Uint8List>.empty();

  @override
  Future<void> connect() async {
    if (_connected) {
      return;
    }

    final StreamController<Uint8List> controller = StreamController<Uint8List>();
    _incoming = controller;

    _subscription = _process.stdout.listen(
      (List<int> chunk) => controller.add(Uint8List.fromList(chunk)),
      onError: controller.addError,
      onDone: controller.close,
      cancelOnError: false,
    );

    _connected = true;
  }

  @override
  Future<void> send(Uint8List frame) {
    if (!_connected) {
      throw const IpcTransportException('Cannot send on a closed channel.', endpoint: 'stdio');
    }

    return _writes.enqueue(() async {
      _process.stdin.add(frame);
      await _process.stdin.flush();
    });
  }

  @override
  Future<void> close() async {
    _connected = false;

    await _writes.drain().timeout(const Duration(seconds: 1), onTimeout: () {});

    // Closing stdin is how the engine is told the session is over: it reads EOF and exits. It
    // happens before the stdout subscription is cancelled, because that is the order the engine
    // observes — goodbye, then stop listening.
    //
    // Every part of this is bounded. Teardown must not depend on the engine's cooperation: once
    // the child has exited, the write end of the pipe can report EPIPE through `stdin.done`
    // instead of throwing from `close()`, leaving that future pending forever. A UI that hangs on
    // window close would be a worse bug than the one it is trying to clean up after.
    unawaited(_process.stdin.done.catchError((Object _) => _process.stdin));

    try {
      await _process.stdin.close().timeout(const Duration(seconds: 2));
    } on SocketException {
      // The engine already exited and closed its end.
    } on StateError {
      // stdin was already closed.
    } on TimeoutException {
      // The pipe is not going to acknowledge the close; the process teardown below covers it.
    }

    await _subscription?.cancel();
    _subscription = null;

    final StreamController<Uint8List>? controller = _incoming;
    _incoming = null;
    if (controller != null && !controller.isClosed) {
      // Requested but not awaited. `close()` on a single-subscription controller completes only
      // once a listener has consumed the done event, so awaiting it deadlocks whenever the channel
      // is torn down before anything read from it — which is exactly what happens when startup
      // fails partway through.
      unawaited(controller.close());
    }
  }
}
