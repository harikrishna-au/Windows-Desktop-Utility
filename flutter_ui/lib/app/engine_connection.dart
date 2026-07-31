import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/ipc/ipc_client.dart';
import '../core/ipc/ipc_contract.dart';

/// Outcome of one manual verification the user triggered from the diagnostics screen.
@immutable
class ProbeResult {
  const ProbeResult({
    required this.label,
    required this.succeeded,
    required this.detail,
    required this.elapsed,
  });

  final String label;
  final bool succeeded;

  /// What happened, in words the user can act on. Never empty, including on success.
  final String detail;
  final Duration elapsed;
}

/// Adapts [IpcClient] to the widget tree.
///
/// The client is deliberately free of Flutter: it knows nothing about `ChangeNotifier`, so it can
/// be tested without a widget binding. This class is the only place the two meet, and its job is
/// narrow — mirror the connection state, keep a bounded log buffer, and expose the actions the
/// diagnostics screen offers.
class EngineConnection extends ChangeNotifier {
  EngineConnection({IpcClient? client}) : _client = client ?? IpcClient() {
    _stateSubscription = _client.stateChanges.listen(_onStateChange);
    _logSubscription = _client.engineLogs.listen(_onLogLine);
    _eventSubscription = _client.events.listen(_onEvent);
  }

  final IpcClient _client;

  late final StreamSubscription<IpcStateChange> _stateSubscription;
  late final StreamSubscription<String> _logSubscription;
  late final StreamSubscription<EngineEvent> _eventSubscription;

  static const int _maxLogLines = 500;
  final Queue<String> _log = Queue<String>();
  final List<ProbeResult> _probes = <ProbeResult>[];

  String? _statusDetail;
  bool _busy = false;

  IpcConnectionState get state => _client.state;
  EngineHandshake? get handshake => _client.handshake;
  ColdStartMetrics? get metrics => _client.metrics;
  String get endpoint => _client.endpoint;
  int? get enginePid => _client.enginePid;

  /// Why the connection is in its current state, straight from the client rather than inferred.
  String? get statusDetail => _statusDetail;

  String? get lastErrorMessage => _client.lastErrorMessage;

  /// True while an action the user started is still running, so buttons can be disabled instead
  /// of queueing duplicate work.
  bool get busy => _busy;

  List<String> get log => _log.toList(growable: false);

  /// Most recent verification first.
  List<ProbeResult> get probes => _probes.reversed.toList(growable: false);

  /// Starts the engine and negotiates the contract. Safe to call again after a failure.
  Future<void> connect() => _run(() async {
        _probes.clear();
        await _client.start();
      });

  Future<void> reconnect() => _run(() async {
        _probes.clear();
        await _client.reconnect();
      });

  Future<void> shutdown() => _run(() => _client.shutdown());

  /// Round-trip liveness probe.
  Future<void> probePing() => _probe('engine.ping', () async {
        final Duration rtt = await _client.ping();
        return 'Replied in ${_ms(rtt)} with a matching nonce.';
      });

  /// Proves both serialisers agree on a payload with the awkward parts of a real Windows path.
  Future<void> probeEcho() => _probe('engine.echo', () async {
        const Map<String, Object?> payload = <String, Object?>{
          'path': r'C:\Program Files\WinUtility\file (1) — copy.txt',
          'unicode': 'ünïcödé 日本語 🗂',
          'nested': <Object?>[1, 2.5, null, true],
        };

        final Object? echoed = await _client.echo(payload);

        // Compared as serialised JSON rather than with mapEquals: the payload is nested, and a
        // shallow comparison would pass on identical maps whose inner lists differ.
        if (jsonEncode(echoed) != jsonEncode(payload)) {
          throw StateError('The engine returned a different payload than it was sent.');
        }
        return 'Round-tripped a nested payload with Unicode and backslashes unchanged.';
      });

  Future<void> probeStatus() => _probe('engine.getStatus', () async {
        final EngineStatus status = await _client.getStatus();
        return 'State ${status.state}, ${status.requestsHandled} requests handled, '
            '${_mib(status.workingSetBytes)} working set.';
      });

  /// Asks for a method the engine does not implement, to show that a failure is reported rather
  /// than swallowed. Success here means a well-formed error came back.
  Future<void> probeErrorPath() => _probe('unknown method', () async {
        try {
          await _client.call('disk.noSuchMethod');
          throw StateError('The engine accepted a method it does not implement.');
        } on IpcErrorResponse catch (error) {
          if (error.code != IpcErrorCodes.methodNotFound) {
            throw StateError('Expected MethodNotFound, got ${error.codeName}.');
          }
          return 'Rejected with ${error.codeName} (${error.code}) and stayed connected.';
        }
      });

  /// Feature modules talk to the engine through the same client the shell owns.
  IpcClient get client => _client;

  Stream<EngineEvent> get events => _client.events;

  // ---------------------------------------------------------------------------------------

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) {
      return;
    }

    _busy = true;
    notifyListeners();

    try {
      await action();
    } on Object catch (error) {
      // The state change carries the reason, so nothing extra is needed here beyond not
      // letting the exception escape into the framework.
      _append('error: ${_describe(error)}');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _probe(String label, Future<String> Function() body) async {
    if (_busy) {
      return;
    }

    _busy = true;
    notifyListeners();

    final Stopwatch watch = Stopwatch()..start();
    ProbeResult result;
    try {
      result = ProbeResult(
        label: label,
        succeeded: true,
        detail: await body(),
        elapsed: watch.elapsed,
      );
    } on Object catch (error) {
      result = ProbeResult(
        label: label,
        succeeded: false,
        detail: _describe(error),
        elapsed: watch.elapsed,
      );
    }

    _probes.add(result);
    _append('${result.succeeded ? 'ok' : 'fail'}: $label — ${result.detail}');

    _busy = false;
    notifyListeners();
  }

  void _onStateChange(IpcStateChange change) {
    _statusDetail = change.detail;
    if (change.detail != null) {
      _append('${change.state.name}: ${change.detail}');
    }
    notifyListeners();
  }

  void _onLogLine(String line) {
    _append(line);
    notifyListeners();
  }

  void _onEvent(EngineEvent event) {
    if (event.type == EngineEventTypes.log) {
      // Already surfaced through the log stream; recording it twice would just be noise.
      return;
    }
    _append('event ${event.type}');
    notifyListeners();
  }

  void _append(String line) {
    _log.addLast(line);
    while (_log.length > _maxLogLines) {
      _log.removeFirst();
    }
  }

  static String _describe(Object error) => switch (error) {
        IpcErrorResponse(:final String message, :final String codeName) => '$codeName: $message',
        EngineDisconnectedException(:final String reason) => reason,
        StateError(:final String message) => message,
        _ => error.toString(),
      };

  static String _ms(Duration duration) =>
      '${(duration.inMicroseconds / 1000).toStringAsFixed(duration.inMilliseconds < 10 ? 2 : 1)} ms';

  static String _mib(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';

  @override
  void dispose() {
    unawaited(_stateSubscription.cancel());
    unawaited(_logSubscription.cancel());
    unawaited(_eventSubscription.cancel());
    unawaited(_client.dispose());
    super.dispose();
  }
}
