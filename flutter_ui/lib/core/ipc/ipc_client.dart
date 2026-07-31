import 'dart:async';
import 'dart:convert';
import 'dart:io' show pid;
import 'dart:math';
import 'dart:typed_data';

import 'engine_channel.dart';
import 'engine_process.dart';
import 'frame_codec.dart';
import 'ipc_contract.dart';
import 'transport/ipc_transport.dart';

/// Where the connection is in its lifecycle. Every value maps to a distinct UI state, which is
/// how the interface avoids the generic spinner that hides what is actually happening.
enum IpcConnectionState {
  idle,
  launchingEngine,
  connecting,
  handshaking,
  ready,

  /// Connected, but heartbeats are being missed. The session may still recover.
  unresponsive,

  /// The channel is gone. Recoverable by reconnecting.
  disconnected,

  /// Startup failed outright.
  failed;

  bool get isBusy =>
      this == launchingEngine || this == connecting || this == handshaking;

  bool get canSendRequests => this == ready || this == unresponsive;
}

/// Timings for each phase of cold start, in the order they happen.
///
/// Measured rather than estimated: the Stage 1 budget is "interactive in under three seconds",
/// and this is what the benchmark and the diagnostics panel report.
class ColdStartMetrics {
  const ColdStartMetrics({
    required this.launchMs,
    required this.connectMs,
    required this.handshakeMs,
    required this.engineStartupMs,
    required this.engineHandshakeMs,
  });

  /// Process spawn until the engine's ready line arrived.
  final double launchMs;

  /// Opening the pipe.
  final double connectMs;

  /// `engine.handshake` round trip.
  final double handshakeMs;

  /// Engine-side time from process start to listening, as reported by the engine.
  final double engineStartupMs;

  /// Engine-side time from process start to serving the handshake.
  final double engineHandshakeMs;

  /// Everything the UI waits for before the app is usable.
  double get totalMs => launchMs + connectMs + handshakeMs;

  Map<String, Object?> toJson() => <String, Object?>{
        'launchMs': launchMs,
        'connectMs': connectMs,
        'handshakeMs': handshakeMs,
        'engineStartupMs': engineStartupMs,
        'engineHandshakeMs': engineHandshakeMs,
        'totalMs': totalMs,
      };

  @override
  String toString() =>
      'cold start ${totalMs.toStringAsFixed(1)} ms '
      '(launch ${launchMs.toStringAsFixed(1)}, connect ${connectMs.toStringAsFixed(1)}, '
      'handshake ${handshakeMs.toStringAsFixed(1)})';
}

/// A state transition, carrying the reason so the UI never has to invent an explanation.
class IpcStateChange {
  const IpcStateChange(this.state, {this.detail, this.error});

  final IpcConnectionState state;
  final String? detail;
  final Object? error;
}

/// The UI's single point of contact with the engine.
///
/// Responsibilities: launch and adopt a channel, negotiate the contract, correlate requests
/// with responses, fan out notifications, keep a heartbeat, and turn every failure into a typed
/// error that the interface can act on. It performs no privileged work itself and knows nothing
/// about Windows APIs — that separation is the whole point of the two-process architecture.
class IpcClient {
  IpcClient({
    EngineChannelFactory? channelFactory,
    this.requestTimeout = const Duration(seconds: 30),
    this.heartbeatInterval = const Duration(seconds: 5),
    this.heartbeatTimeout = const Duration(seconds: 2),
    this.missedHeartbeatsBeforeUnresponsive = 3,
  }) : _channelFactory = channelFactory ?? const ProcessEngineChannelFactory();

  final EngineChannelFactory _channelFactory;
  final Duration requestTimeout;
  final Duration heartbeatInterval;
  final Duration heartbeatTimeout;
  final int missedHeartbeatsBeforeUnresponsive;

  final StreamController<IpcStateChange> _stateChanges =
      StreamController<IpcStateChange>.broadcast();
  final StreamController<EngineEvent> _events = StreamController<EngineEvent>.broadcast();
  final StreamController<String> _engineLogs = StreamController<String>.broadcast();
  final Map<int, _PendingRequest> _pending = <int, _PendingRequest>{};
  final FrameDecoder _decoder = FrameDecoder();
  final Random _random = Random();

  EngineChannel? _channel;
  StreamSubscription<Uint8List>? _incomingSubscription;
  StreamSubscription<String>? _logSubscription;
  Timer? _heartbeatTimer;
  int _nextRequestId = 1;
  int _missedHeartbeats = 0;
  bool _disposed = false;

  /// Captured as soon as the engine exits, so a disconnection can be explained with the
  /// engine's own exit code instead of a bare "connection lost".
  int? _engineExitCode;

  IpcConnectionState _state = IpcConnectionState.idle;
  EngineHandshake? _handshake;
  ColdStartMetrics? _metrics;
  String? _lastErrorMessage;

  IpcConnectionState get state => _state;

  /// Result of the negotiated handshake, or null before one succeeds.
  EngineHandshake? get handshake => _handshake;

  ColdStartMetrics? get metrics => _metrics;

  /// Human-readable reason for the most recent failure, for display in the error state.
  String? get lastErrorMessage => _lastErrorMessage;

  String get endpoint => _channel?.transport.endpoint ?? '—';

  int? get enginePid => _channel?.process?.pid;

  Stream<IpcStateChange> get stateChanges => _stateChanges.stream;

  /// `engine.event` notifications, including unknown types, which are forwarded rather than
  /// dropped so a newer engine degrades gracefully against an older UI.
  Stream<EngineEvent> get events => _events.stream;

  /// Diagnostics the engine wrote to stderr.
  Stream<String> get engineLogs => _engineLogs.stream;

  /// Launches the engine, connects, and negotiates the contract.
  Future<EngineHandshake> start() async {
    if (_disposed) {
      throw StateError('This IpcClient has been disposed.');
    }
    if (_state.canSendRequests) {
      return _handshake!;
    }

    final Stopwatch launch = Stopwatch()..start();
    _setState(IpcConnectionState.launchingEngine, detail: 'Starting the engine process');

    final EngineChannel channel;
    try {
      channel = await _channelFactory.open();
    } on Object catch (error) {
      _fail(error);
      rethrow;
    }
    final double launchMs = launch.elapsedMicroseconds / 1000.0;

    _channel = channel;
    _setState(IpcConnectionState.connecting, detail: channel.transport.endpoint);

    final Stopwatch connect = Stopwatch()..start();
    _incomingSubscription = channel.transport.incoming.listen(
      _onBytes,
      onError: (Object error, StackTrace stackTrace) =>
          _handleChannelFailure('Transport error: $error'),
      onDone: () => _handleChannelFailure('The engine closed the channel.'),
      cancelOnError: false,
    );

    _logSubscription = channel.process?.logLines.listen((String line) {
      if (!_engineLogs.isClosed) {
        _engineLogs.add(line);
      }
    });

    _engineExitCode = null;
    unawaited(
      channel.process?.exitCode.then((int code) => _engineExitCode = code) ??
          Future<void>.value(),
    );

    final double connectMs = connect.elapsedMicroseconds / 1000.0;

    _setState(IpcConnectionState.handshaking, detail: 'Negotiating contract v$kContractVersion');
    final Stopwatch handshake = Stopwatch()..start();

    final EngineHandshake result;
    try {
      final Map<String, Object?> raw = await _sendRequest(
        EngineMethods.handshake,
        params: <String, Object?>{
          'clientName': kClientName,
          'clientVersion': kClientVersion,
          'contractVersion': kContractVersion,
          'processId': _currentProcessId(),
          'capabilities': const <String>['notifications', 'cancellation'],
        },
        timeout: const Duration(seconds: 10),
        allowBeforeReady: true,
      );
      result = EngineHandshake.fromJson(raw);
    } on Object catch (error) {
      await _teardown();
      _fail(error);
      rethrow;
    }

    if (result.contractVersion != kContractVersion) {
      // The engine downgraded us. v1.0 has nothing to downgrade to, so this is a hard stop
      // rather than a silent mismatch.
      final Object error = IpcErrorResponse(
        code: IpcErrorCodes.unsupportedContractVersion,
        message:
            'The engine negotiated contract v${result.contractVersion}, but this UI implements '
            'v$kContractVersion.',
        data: <String, Object?>{'supported': result.supportedContractVersions},
        method: EngineMethods.handshake,
      );
      await _teardown();
      _fail(error);
      throw error;
    }

    _handshake = result;
    _metrics = ColdStartMetrics(
      launchMs: launchMs,
      connectMs: connectMs,
      handshakeMs: handshake.elapsedMicroseconds / 1000.0,
      engineStartupMs: channel.readyLine?.startupMs ?? 0,
      engineHandshakeMs: result.handshakeMs,
    );

    _missedHeartbeats = 0;
    _setState(IpcConnectionState.ready, detail: 'Engine ${result.engineVersion} ready');
    _startHeartbeat();

    return result;
  }

  /// Sends a request and returns its `result` object.
  Future<Map<String, Object?>> call(
    String method, {
    Map<String, Object?>? params,
    Duration? timeout,
  }) {
    if (!_state.canSendRequests) {
      throw EngineDisconnectedException(
        'Cannot call $method while the connection is ${_state.name}.',
      );
    }
    return _sendRequest(method, params: params, timeout: timeout ?? requestTimeout);
  }

  /// Sends a notification. Fire-and-forget by contract: there is no reply to await.
  Future<void> notify(String method, {Map<String, Object?>? params}) async {
    final IpcTransport? transport = _channel?.transport;
    if (transport == null) {
      throw const EngineDisconnectedException('There is no open channel.');
    }
    await transport.send(
      FrameCodec.encode(buildNotification(method: method, params: params)),
    );
  }

  /// Round-trip liveness probe. Returns the measured round-trip time.
  Future<Duration> ping({Duration? timeout}) async {
    final String nonce = _newNonce();
    final Stopwatch watch = Stopwatch()..start();

    final Map<String, Object?> result = await _sendRequest(
      EngineMethods.ping,
      params: <String, Object?>{
        'nonce': nonce,
        'clientSentAtUnixMs': DateTime.now().millisecondsSinceEpoch,
      },
      timeout: timeout ?? heartbeatTimeout,
    );

    if (result['nonce'] != nonce) {
      throw const EngineDisconnectedException(
        'The engine echoed the wrong ping nonce; the channel is not trustworthy.',
      );
    }

    return Duration(microseconds: watch.elapsedMicroseconds);
  }

  Future<EngineStatus> getStatus() async =>
      EngineStatus.fromJson(await call(EngineMethods.getStatus));

  /// Round-trips arbitrary JSON through the engine, proving both serialisers agree.
  Future<Object?> echo(Object? payload) async {
    final Map<String, Object?> result = await call(
      EngineMethods.echo,
      params: <String, Object?>{'payload': payload},
    );
    return result['payload'];
  }

  Future<List<Map<String, Object?>>> enumerateVolumes() async {
    final Map<String, Object?> result = await call(EngineMethods.enumerateVolumes);
    return _objectList(result['volumes']);
  }

  Future<Map<String, Object?>> startScan(String path) => call(
        EngineMethods.startScan,
        params: <String, Object?>{'path': path},
        timeout: const Duration(seconds: 30),
      );

  Future<void> cancelScan(String scanId) async {
    await call(EngineMethods.cancelScan, params: <String, Object?>{'scanId': scanId});
  }

  Future<Map<String, Object?>> getChildren({
    required String scanId,
    required String parentId,
    int offset = 0,
    int limit = 100,
    String sortBy = 'size',
    bool descending = true,
  }) =>
      call(
        EngineMethods.getChildren,
        params: <String, Object?>{
          'scanId': scanId,
          'parentId': parentId,
          'offset': offset,
          'limit': limit,
          'sortBy': sortBy,
          'descending': descending,
        },
      );

  Future<Map<String, Object?>> prepareDelete(List<String> paths) => call(
        EngineMethods.prepareDelete,
        params: <String, Object?>{'paths': paths},
      );

  Future<Map<String, Object?>> executeSecureDelete(List<String> paths) => call(
        EngineMethods.executeSecureDelete,
        params: <String, Object?>{'paths': paths, 'confirmed': true},
        timeout: const Duration(minutes: 30),
      );

  Future<List<Map<String, Object?>>> enumeratePackages() async {
    final Map<String, Object?> result = await call(
      EngineMethods.enumeratePackages,
      timeout: const Duration(minutes: 2),
    );
    return _objectList(result['packages']);
  }

  Future<Map<String, Object?>> createRestorePoint({String? description}) => call(
        EngineMethods.createRestorePoint,
        params: <String, Object?>{'description': ?description},
        timeout: const Duration(minutes: 15),
      );

  Future<Map<String, Object?>> removePackageCompletely(String packageId) => call(
        EngineMethods.removePackageCompletely,
        params: <String, Object?>{'packageId': packageId, 'restorePointCreated': true},
        timeout: const Duration(minutes: 15),
      );

  static List<Map<String, Object?>> _objectList(Object? value) {
    if (value is! List<Object?>) {
      return const <Map<String, Object?>>[];
    }
    return value.whereType<Map<String, Object?>>().toList(growable: false);
  }

  /// Asks the engine to exit, then waits for the process to actually go away.
  ///
  /// The engine replies before it closes the channel, so a clean shutdown is observable rather
  /// than inferred from a dropped connection.
  Future<void> shutdown({String reason = 'The UI is closing.'}) async {
    _stopHeartbeat();

    if (_state.canSendRequests) {
      // The engine sends EngineShuttingDown after it has flushed the reply, so this is
      // subscribed before the request rather than after it.
      final Future<EngineEvent> acknowledged = _events.stream
          .firstWhere((EngineEvent event) => event.type == EngineEventTypes.engineShuttingDown)
          .timeout(
            const Duration(seconds: 2),
            onTimeout: () => const EngineEvent(
              type: EngineEventTypes.engineShuttingDown,
              params: <String, Object?>{'reason': 'not acknowledged'},
            ),
          );

      try {
        await _sendRequest(
          EngineMethods.shutdown,
          params: <String, Object?>{'reason': reason, 'graceMs': 2000},
          timeout: const Duration(seconds: 3),
        );

        // Waiting for the acknowledgement is what makes a clean exit observable instead of
        // being inferred from a dropped channel; without it, tearing down the transport here
        // would race the notification and every shutdown would look the same as a crash.
        await acknowledged;
      } on Object {
        // A shutdown that could not be delivered is not an error worth surfacing: the process
        // is terminated unconditionally below.
      }
    }

    await _teardown();
    _setState(IpcConnectionState.idle, detail: 'Engine stopped');
  }

  /// Tears the session down and starts a fresh one. This is the action behind the
  /// "Reconnect" affordance in the error state.
  Future<EngineHandshake> reconnect() async {
    await _teardown();
    _handshake = null;
    _setState(IpcConnectionState.idle, detail: 'Reconnecting');
    return start();
  }

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;

    await shutdown(reason: 'The UI is shutting down.');
    await _stateChanges.close();
    await _events.close();
    await _engineLogs.close();
  }

  // ---------------------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------------------

  Future<Map<String, Object?>> _sendRequest(
    String method, {
    Map<String, Object?>? params,
    required Duration timeout,
    bool allowBeforeReady = false,
  }) async {
    final IpcTransport? transport = _channel?.transport;
    if (transport == null) {
      throw const EngineDisconnectedException('There is no open channel.');
    }
    if (!allowBeforeReady && !_state.canSendRequests) {
      throw EngineDisconnectedException('The connection is ${_state.name}.');
    }

    final int id = _nextRequestId++;
    final Completer<Map<String, Object?>> completer = Completer<Map<String, Object?>>();
    _pending[id] = _PendingRequest(method, completer);

    try {
      await transport.send(
        FrameCodec.encode(buildRequest(id: id, method: method, params: params)),
      );
    } on Object catch (error) {
      _pending.remove(id);
      throw EngineDisconnectedException('Could not send $method: $error');
    }

    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(id);
        // Tell the engine to stop working on it; harmless for v1.0 methods, and correct for
        // the long-running operations that arrive in stage 3.
        unawaited(
          notify(EngineMethods.cancelRequest, params: <String, Object?>{'id': id})
              .catchError((Object _) {}),
        );
        throw IpcTimeoutException(method, timeout);
      },
    );
  }

  void _onBytes(Uint8List chunk) {
    final List<Uint8List> payloads;
    try {
      payloads = _decoder.addChunk(chunk);
    } on FrameProtocolException catch (error) {
      _handleChannelFailure('Framing violation from the engine: ${error.message}');
      return;
    }

    for (final Uint8List payload in payloads) {
      Map<String, Object?> envelope;
      try {
        envelope = FrameDecoder.decodeEnvelope(payload);
      } on FormatException catch (error) {
        _handleChannelFailure('The engine sent a payload that is not JSON: ${error.message}');
        return;
      } on FrameProtocolException catch (error) {
        _handleChannelFailure(error.message);
        return;
      }

      _dispatchEnvelope(envelope);
    }
  }

  void _dispatchEnvelope(Map<String, Object?> envelope) {
    final Object? id = envelope['id'];

    if (id == null) {
      _dispatchNotification(envelope);
      return;
    }

    final int? requestId = id is int ? id : int.tryParse('$id');
    final _PendingRequest? pending = requestId == null ? null : _pending.remove(requestId);
    if (pending == null) {
      // A response to a request we already timed out or cancelled. Dropping it is correct, but
      // it is worth a log line rather than silence.
      if (!_engineLogs.isClosed) {
        _engineLogs.add('warning: received a response for unknown request id $id');
      }
      return;
    }

    final Object? error = envelope['error'];
    if (error is Map<String, Object?>) {
      pending.completer.completeError(
        IpcErrorResponse.fromJson(error, method: pending.method),
      );
      return;
    }

    final Object? result = envelope['result'];
    pending.completer.complete(
      result is Map<String, Object?> ? result : <String, Object?>{'value': result},
    );
  }

  void _dispatchNotification(Map<String, Object?> envelope) {
    final Object? method = envelope['method'];
    if (method != EngineMethods.event) {
      // Unknown notification methods are ignored by contract.
      return;
    }

    final Object? params = envelope['params'];
    if (params is! Map<String, Object?>) {
      return;
    }

    final EngineEvent event = EngineEvent.fromParams(params);
    if (!_events.isClosed) {
      _events.add(event);
    }

    if (event.type == EngineEventTypes.log && !_engineLogs.isClosed) {
      _engineLogs.add(
        '[${params['level']}] ${params['category']}: ${params['message']}',
      );
    }

    if (event.type == EngineEventTypes.engineShuttingDown) {
      _stopHeartbeat();
    }
  }

  void _startHeartbeat() {
    _stopHeartbeat();
    if (heartbeatInterval <= Duration.zero) {
      return;
    }

    _heartbeatTimer = Timer.periodic(heartbeatInterval, (Timer _) async {
      if (!_state.canSendRequests) {
        return;
      }

      try {
        await ping();
        if (_missedHeartbeats > 0) {
          _missedHeartbeats = 0;
          _setState(IpcConnectionState.ready, detail: 'The engine is responding again');
        }
      } on Object {
        _missedHeartbeats++;
        if (_missedHeartbeats == 1) {
          _setState(
            IpcConnectionState.unresponsive,
            detail: 'The engine missed a heartbeat',
          );
        }
        if (_missedHeartbeats >= missedHeartbeatsBeforeUnresponsive) {
          _handleChannelFailure(
            'The engine stopped responding to heartbeats '
            '($_missedHeartbeats consecutive misses).',
          );
        }
      }
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _handleChannelFailure(String reason) {
    if (_state == IpcConnectionState.disconnected || _state == IpcConnectionState.idle) {
      return;
    }

    _stopHeartbeat();

    final EngineDisconnectedException error = EngineDisconnectedException(
      reason,
      exitCode: _engineExitCode,
      stderrTail: _channel?.process?.stderrTail,
    );

    _failPending(error);
    _lastErrorMessage = reason;
    _setState(IpcConnectionState.disconnected, detail: reason, error: error);
  }

  void _failPending(Object error) {
    final List<_PendingRequest> pending = _pending.values.toList(growable: false);
    _pending.clear();
    for (final _PendingRequest request in pending) {
      if (!request.completer.isCompleted) {
        request.completer.completeError(error);
      }
    }
  }

  void _fail(Object error) {
    _lastErrorMessage = _describe(error);
    _setState(IpcConnectionState.failed, detail: _lastErrorMessage, error: error);
  }

  Future<void> _teardown() async {
    _stopHeartbeat();

    await _incomingSubscription?.cancel();
    _incomingSubscription = null;

    await _logSubscription?.cancel();
    _logSubscription = null;

    _failPending(const EngineDisconnectedException('The session was closed.'));

    // Bytes left over from this session must not be read as the start of the next one.
    _decoder.reset();

    final EngineChannel? channel = _channel;
    _channel = null;

    if (channel != null) {
      await channel.transport.close();
      await channel.process?.stop();
    }
  }

  void _setState(IpcConnectionState next, {String? detail, Object? error}) {
    _state = next;
    if (!_stateChanges.isClosed) {
      _stateChanges.add(IpcStateChange(next, detail: detail, error: error));
    }
  }

  String _newNonce() {
    final Uint8List bytes = Uint8List(8);
    for (int i = 0; i < bytes.length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return base64Url.encode(bytes);
  }

  static int _currentProcessId() => pid;

  static String _describe(Object error) => switch (error) {
        EngineStartupException(:final String message) => message,
        IpcErrorResponse(:final String message) => message,
        IpcTransportException(:final String message) => message,
        EngineDisconnectedException(:final String reason) => reason,
        IpcTimeoutException() => error.toString(),
        _ => error.toString(),
      };
}

class _PendingRequest {
  _PendingRequest(this.method, this.completer);

  final String method;
  final Completer<Map<String, Object?>> completer;
}
