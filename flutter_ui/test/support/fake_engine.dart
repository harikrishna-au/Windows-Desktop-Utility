import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:win_utility_ui/core/ipc/engine_channel.dart';
import 'package:win_utility_ui/core/ipc/frame_codec.dart';
import 'package:win_utility_ui/core/ipc/ipc_contract.dart';
import 'package:win_utility_ui/core/ipc/transport/ipc_transport.dart';

/// An in-memory engine that speaks the v1.0 contract.
///
/// It exists so the client's behaviour — handshake, correlation, error mapping, notification
/// fan-out, heartbeat, disconnect handling — can be tested deterministically and, crucially, so
/// failure modes that are hard to provoke against a real engine (a hang, a malformed frame, a
/// mid-session crash) can be triggered on demand.
class FakeEngineTransport implements IpcTransport {
  FakeEngineTransport({
    this.engineVersion = '1.0.0',
    this.negotiatedContractVersion = kContractVersion,
    this.emitEngineReady = true,
  });

  final String engineVersion;

  /// Lets a test simulate an engine that answers with a version the UI cannot speak.
  final String negotiatedContractVersion;

  final bool emitEngineReady;

  late StreamController<Uint8List> _outbound =
      StreamController<Uint8List>.broadcast(onListen: _flushBacklog);

  /// Frames written before the client subscribed. A real pipe buffers these in the kernel, so
  /// the `EngineReady` notification the engine emits on connect is never lost in the race
  /// between the engine writing it and the UI attaching its reader.
  final List<Uint8List> _backlog = <Uint8List>[];

  final FrameDecoder _decoder = FrameDecoder();
  final List<Map<String, Object?>> receivedRequests = <Map<String, Object?>>[];
  final List<Map<String, Object?>> receivedNotifications = <Map<String, Object?>>[];

  /// How many times a client has connected, to prove a reconnect really starts a new session.
  int connectCount = 0;

  bool _connected = false;
  bool handshakeCompleted = false;

  /// When set, the method named here never receives a reply, simulating a stuck handler.
  String? blackholeMethod;

  /// When set, the method named here fails with this error instead of succeeding.
  IpcErrorResponse? Function(String method)? errorFor;

  /// Replies with this literal payload instead of a valid frame, to test framing recovery.
  Uint8List? corruptNextReplyWith;

  @override
  String get kind => 'stdio';

  @override
  String get endpoint => 'stdio (fake)';

  @override
  bool get isConnected => _connected;

  @override
  Stream<Uint8List> get incoming => _outbound.stream;

  @override
  Future<void> connect() async {
    if (_outbound.isClosed) {
      // A reconnect gets a fresh engine: new stream, no memory of the previous session.
      _outbound = StreamController<Uint8List>.broadcast(onListen: _flushBacklog);
      _backlog.clear();
      _decoder.reset();
      handshakeCompleted = false;
    }

    _connected = true;
    connectCount++;

    if (emitEngineReady) {
      // The real engine announces itself the moment the client attaches, before any request.
      scheduleMicrotask(() {
        _emit(
          buildNotification(
            method: EngineMethods.event,
            params: <String, Object?>{
              'type': EngineEventTypes.engineReady,
              'engineVersion': engineVersion,
              'contractVersion': negotiatedContractVersion,
              'processId': 4242,
              'transport': 'stdio',
              'startupMs': 11.5,
            },
          ),
        );
      });
    }
  }

  @override
  Future<void> send(Uint8List frame) async {
    if (!_connected) {
      throw const IpcTransportException('Cannot send on a closed channel.');
    }

    for (final Uint8List payload in _decoder.addChunk(frame)) {
      _handle(FrameDecoder.decodeEnvelope(payload));
    }
  }

  @override
  Future<void> close() async {
    _connected = false;
    if (!_outbound.isClosed) {
      await _outbound.close();
    }
  }

  /// Simulates the engine process dying mid-session.
  Future<void> crash() async {
    _connected = false;
    if (!_outbound.isClosed) {
      await _outbound.close();
    }
  }

  /// Pushes a server-initiated notification.
  void emitEvent(String type, Map<String, Object?> params) {
    _emit(
      buildNotification(
        method: EngineMethods.event,
        params: <String, Object?>{'type': type, ...params},
      ),
    );
  }

  /// Pushes a raw envelope, for testing tolerance of unexpected traffic.
  void emitRaw(Map<String, Object?> envelope) => _emit(envelope);

  void _handle(Map<String, Object?> envelope) {
    final String? method = envelope['method'] as String?;
    final Object? id = envelope['id'];

    if (id == null) {
      receivedNotifications.add(envelope);
      return;
    }

    receivedRequests.add(envelope);

    if (method == blackholeMethod) {
      return;
    }

    final IpcErrorResponse? failure = errorFor?.call(method ?? '');
    if (failure != null) {
      _emit(<String, Object?>{
        'jsonrpc': kJsonRpcVersion,
        'v': kContractVersion,
        'id': id,
        'error': <String, Object?>{
          'code': failure.code,
          'message': failure.message,
          'data': failure.data,
        },
      });
      return;
    }

    final Map<String, Object?> params =
        (envelope['params'] as Map<String, Object?>?) ?? <String, Object?>{};

    switch (method) {
      case EngineMethods.handshake:
        if (handshakeCompleted) {
          _error(id, IpcErrorCodes.invalidState, 'The handshake has already completed.');
          return;
        }
        handshakeCompleted = true;
        _result(id, <String, Object?>{
          'engineName': 'WinUtility.Engine',
          'engineVersion': engineVersion,
          'contractVersion': negotiatedContractVersion,
          'supportedContractVersions': <String>[kContractVersion],
          'processId': 4242,
          'elevated': false,
          'runtime': '.NET 8.0.0 (fake)',
          'operatingSystem': 'Fake OS',
          'architecture': 'X64',
          'transport': 'stdio',
          'capabilities': <String>[
            EngineMethods.ping,
            EngineMethods.getStatus,
            EngineMethods.echo,
            EngineMethods.shutdown,
            'notifications',
            'cancellation',
          ],
          'startedAtUtc': DateTime.now().toUtc().toIso8601String(),
          'serverTimeUtc': DateTime.now().toUtc().toIso8601String(),
          'handshakeMs': 12.5,
        });

      case EngineMethods.ping:
        if (!handshakeCompleted) {
          _error(id, IpcErrorCodes.engineNotReady, 'Call engine.handshake first.');
          return;
        }
        _result(id, <String, Object?>{
          'nonce': params['nonce'],
          'serverTimeUnixMs': DateTime.now().millisecondsSinceEpoch,
          'uptimeMs': 100.0,
        });

      case EngineMethods.getStatus:
        if (!handshakeCompleted) {
          _error(id, IpcErrorCodes.engineNotReady, 'Call engine.handshake first.');
          return;
        }
        _result(id, <String, Object?>{
          'state': 'ready',
          'uptimeMs': 100.0,
          'processId': 4242,
          'elevated': false,
          'contractVersion': kContractVersion,
          'transport': 'stdio',
          'endpoint': endpoint,
          'activeRequests': 0,
          'requestsHandled': receivedRequests.length,
          'managedMemoryBytes': 1024,
          'workingSetBytes': 2048,
        });

      case EngineMethods.echo:
        _result(id, <String, Object?>{
          'payload': params['payload'],
          'payloadBytes': utf8.encode(jsonEncode(params['payload'])).length,
        });

      case EngineMethods.shutdown:
        _result(id, <String, Object?>{'accepted': true, 'willExitInMs': 0});
        emitEvent(EngineEventTypes.engineShuttingDown, <String, Object?>{
          'reason': params['reason'] ?? 'requested',
          'exitCode': 0,
        });

      case EngineMethods.enumerateVolumes:
        _result(id, <String, Object?>{
          'volumes': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'C:\\',
              'path': r'C:\',
              'label': 'System',
              'totalBytes': 500 * 1024 * 1024 * 1024,
              'freeBytes': 120 * 1024 * 1024 * 1024,
              'format': 'NTFS',
            },
          ],
        });

      case EngineMethods.enumeratePackages:
        _result(id, <String, Object?>{
          'packages': <Map<String, Object?>>[
            <String, Object?>{
              'packageId': 'Microsoft.MicrosoftSolitaireCollection_8wekyb3d8bbwe',
              'displayName': 'Solitaire',
              'description': 'Classic card games from Microsoft.',
              'installScope': 'both',
              'publisher': 'Microsoft Corporation',
              'version': '4.22.0.0',
            },
          ],
        });

      case EngineMethods.prepareDelete:
        final List<Object?> paths = (params['paths'] as List<Object?>?) ?? const <Object?>[];
        _result(id, <String, Object?>{
          'files': paths
              .map(
                (Object? p) => <String, Object?>{
                  'path': '$p',
                  'sizeBytes': 0,
                  'accessible': true,
                },
              )
              .toList(),
          'readyCount': paths.length,
          'blockedCount': 0,
        });

      default:
        _error(id, IpcErrorCodes.methodNotFound, "Method '$method' is not implemented.");
    }
  }

  void _result(Object? id, Map<String, Object?> result) => _emit(<String, Object?>{
        'jsonrpc': kJsonRpcVersion,
        'v': kContractVersion,
        'id': id,
        'result': result,
      });

  void _error(Object? id, int code, String message) => _emit(<String, Object?>{
        'jsonrpc': kJsonRpcVersion,
        'v': kContractVersion,
        'id': id,
        'error': <String, Object?>{
          'code': code,
          'message': message,
          'data': <String, Object?>{'errorName': IpcErrorCodes.nameOf(code)},
        },
      });

  void _emit(Map<String, Object?> envelope) {
    if (_outbound.isClosed) {
      return;
    }

    final Uint8List? corrupt = corruptNextReplyWith;
    if (corrupt != null) {
      corruptNextReplyWith = null;
      _write(corrupt);
      return;
    }

    _write(FrameCodec.encode(envelope));
  }

  void _write(Uint8List bytes) {
    if (_outbound.hasListener) {
      _outbound.add(bytes);
    } else {
      _backlog.add(bytes);
    }
  }

  void _flushBacklog() {
    if (_backlog.isEmpty) {
      return;
    }

    final List<Uint8List> queued = List<Uint8List>.of(_backlog);
    _backlog.clear();
    scheduleMicrotask(() {
      for (final Uint8List bytes in queued) {
        if (!_outbound.isClosed) {
          _outbound.add(bytes);
        }
      }
    });
  }
}

/// Hands the client a [FakeEngineTransport] instead of spawning a process.
class FakeEngineChannelFactory implements EngineChannelFactory {
  FakeEngineChannelFactory(this.transport, {this.failWith, this.openDelay = Duration.zero});

  final FakeEngineTransport transport;

  /// When set, `open()` throws this instead of returning a channel.
  final Object? failWith;

  /// Holds `open()` for this long. An in-memory engine connects within a microtask, which is too
  /// fast for a test to observe the launching and connecting states the UI renders; a delay makes
  /// those states reachable without resorting to timing luck.
  final Duration openDelay;

  @override
  Future<EngineChannel> open() async {
    if (openDelay > Duration.zero) {
      await Future<void>.delayed(openDelay);
    }

    if (failWith != null) {
      throw failWith!;
    }

    await transport.connect();
    return EngineChannel(
      transport: transport,
      readyLine: const EngineReadyLine(
        contractVersion: kContractVersion,
        transport: 'stdio',
        endpoint: 'stdio (fake)',
        pid: 4242,
        engineVersion: '1.0.0',
        startupMs: 11.5,
      ),
    );
  }
}
