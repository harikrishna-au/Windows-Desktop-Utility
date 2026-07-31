import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/core/ipc/ipc_client.dart';
import 'package:win_utility_ui/core/ipc/ipc_contract.dart';

import '../support/fake_engine.dart';

/// Exercises the client against an in-memory engine.
///
/// Everything here is deterministic: no process, no pipe, no sleeping. The failure paths that
/// matter most — a stuck handler, an engine that vanishes mid-session, a version mismatch, a
/// corrupt frame — are the ones hardest to provoke against a real engine and the ones the UI
/// must handle without a silent failure.
void main() {
  late FakeEngineTransport engine;
  late IpcClient client;

  IpcClient buildClient({
    Duration heartbeatInterval = Duration.zero,
    Duration heartbeatTimeout = const Duration(milliseconds: 200),
    int missedHeartbeats = 3,
    Object? openFailure,
  }) {
    return IpcClient(
      channelFactory: FakeEngineChannelFactory(engine, failWith: openFailure),
      heartbeatInterval: heartbeatInterval,
      heartbeatTimeout: heartbeatTimeout,
      missedHeartbeatsBeforeUnresponsive: missedHeartbeats,
      requestTimeout: const Duration(seconds: 2),
    );
  }

  setUp(() {
    engine = FakeEngineTransport();
  });

  tearDown(() async {
    // Disposal is idempotent; this stops heartbeat timers left behind by the failure tests.
    await client.dispose();
  });

  group('startup', () {
    test('negotiates the contract and reports ready', () async {
      client = buildClient();
      final EngineHandshake handshake = await client.start();

      expect(handshake.contractVersion, kContractVersion);
      expect(handshake.engineName, 'WinUtility.Engine');
      expect(client.state, IpcConnectionState.ready);
      expect(engine.handshakeCompleted, isTrue);

      await client.dispose();
    });

    test('sends the handshake as the very first request', () async {
      client = buildClient();
      await client.start();

      expect(engine.receivedRequests.first['method'], EngineMethods.handshake);
      final Map<String, Object?> params =
          engine.receivedRequests.first['params']! as Map<String, Object?>;
      expect(params['clientName'], kClientName);
      expect(params['contractVersion'], kContractVersion);
      expect(params['processId'], isA<int>());

      await client.dispose();
    });

    test('walks through every startup state in order', () async {
      client = buildClient();
      final List<IpcConnectionState> seen = <IpcConnectionState>[];
      final StreamSubscription<IpcStateChange> subscription =
          client.stateChanges.listen((IpcStateChange change) => seen.add(change.state));

      await client.start();
      await pumpEventQueue();

      expect(seen, <IpcConnectionState>[
        IpcConnectionState.launchingEngine,
        IpcConnectionState.connecting,
        IpcConnectionState.handshaking,
        IpcConnectionState.ready,
      ]);

      await subscription.cancel();
      await client.dispose();
    });

    test('measures every phase of cold start', () async {
      client = buildClient();
      await client.start();

      final ColdStartMetrics metrics = client.metrics!;
      expect(metrics.totalMs, greaterThanOrEqualTo(0));
      expect(metrics.engineStartupMs, 11.5);
      expect(metrics.engineHandshakeMs, 12.5);
      expect(metrics.toJson().keys, containsAll(<String>['launchMs', 'connectMs', 'handshakeMs']));

      await client.dispose();
    });

    test('reports a launch failure instead of hanging', () async {
      client = buildClient(openFailure: StateError('no engine binary'));

      await expectLater(client.start(), throwsA(isA<StateError>()));
      expect(client.state, IpcConnectionState.failed);
      expect(client.lastErrorMessage, contains('no engine binary'));
    });

    test('refuses a session when the engine negotiates a version the UI cannot speak', () async {
      engine = FakeEngineTransport(negotiatedContractVersion: '2.0');
      client = buildClient();

      await expectLater(
        client.start(),
        throwsA(
          isA<IpcErrorResponse>().having(
            (IpcErrorResponse e) => e.code,
            'code',
            IpcErrorCodes.unsupportedContractVersion,
          ),
        ),
      );
      expect(client.state, IpcConnectionState.failed);
    });

    test('receives EngineReady before the handshake completes', () async {
      client = buildClient();
      final Future<EngineEvent> ready = client.events.first;

      await client.start();

      expect((await ready).type, EngineEventTypes.engineReady);
      await client.dispose();
    });
  });

  group('requests', () {
    setUp(() async {
      client = buildClient();
      await client.start();
    });

    tearDown(() async => client.dispose());

    test('correlates concurrent requests with their own responses', () async {
      final List<Object?> results = await Future.wait(<Future<Object?>>[
        client.echo('one'),
        client.echo(2),
        client.echo(<String, Object?>{'three': true}),
        client.echo(<Object?>[4, null]),
      ]);

      expect(results, <Object?>[
        'one',
        2,
        <String, Object?>{'three': true},
        <Object?>[4, null],
      ]);
    });

    test('round-trips an explicit null, which is a value and not an omission', () async {
      expect(await client.echo(null), isNull);
    });

    test('surfaces an engine error as a typed exception', () async {
      await expectLater(
        client.call('disk.startScan'),
        throwsA(
          isA<IpcErrorResponse>()
              .having((IpcErrorResponse e) => e.code, 'code', IpcErrorCodes.methodNotFound)
              .having((IpcErrorResponse e) => e.method, 'method', 'disk.startScan'),
        ),
      );

      // A failed request must not poison the session.
      expect(await client.echo('still here'), 'still here');
    });

    test('times out a stuck handler and asks the engine to cancel it', () async {
      engine.blackholeMethod = EngineMethods.echo;

      await expectLater(
        client.call(EngineMethods.echo, params: <String, Object?>{'payload': 1},
            timeout: const Duration(milliseconds: 150)),
        throwsA(isA<IpcTimeoutException>()),
      );

      await pumpEventQueue();
      expect(
        engine.receivedNotifications.map((Map<String, Object?> n) => n['method']),
        contains(EngineMethods.cancelRequest),
      );
    });

    test('reports round-trip time from a ping', () async {
      expect(await client.ping(), isA<Duration>());
    });

    test('reads engine status', () async {
      final EngineStatus status = await client.getStatus();
      expect(status.state, 'ready');
      expect(status.contractVersion, kContractVersion);
    });
  });

  group('notifications', () {
    test('forwards unknown event types instead of dropping them', () async {
      client = buildClient();
      await client.start();

      final Future<EngineEvent> future = client.events.firstWhere(
        (EngineEvent event) => event.type == 'FutureFeatureX',
      );
      engine.emitEvent('FutureFeatureX', <String, Object?>{'progress': 45});

      final EngineEvent event = await future;
      expect(event.isKnown, isFalse);
      expect(event.params['progress'], 45);

      await client.dispose();
    });

    test('surfaces engine Log events on the log stream', () async {
      client = buildClient();
      await client.start();

      final Future<String> logged =
          client.engineLogs.firstWhere((String line) => line.contains('disk full'));
      engine.emitEvent(EngineEventTypes.log, <String, Object?>{
        'level': 'warning',
        'category': 'scanner',
        'message': 'disk full',
        'timestampUtc': '2025-07-29T00:00:00Z',
      });

      expect(await logged, contains('scanner'));
      await client.dispose();
    });

    test('ignores a response for an id it never issued', () async {
      client = buildClient();
      await client.start();

      engine.emitRaw(<String, Object?>{
        'jsonrpc': '2.0',
        'v': '1.0',
        'id': 99999,
        'result': <String, Object?>{'unexpected': true},
      });
      await pumpEventQueue();

      // The session keeps working rather than desynchronising.
      expect(await client.echo('fine'), 'fine');
      await client.dispose();
    });
  });

  group('failure handling', () {
    test('an engine that vanishes mid-session fails pending requests and reports why', () async {
      engine.blackholeMethod = EngineMethods.echo;
      client = buildClient();
      await client.start();

      final Future<Object?> pending = client.echo('never answered');
      await pumpEventQueue();
      await engine.crash();

      await expectLater(pending, throwsA(isA<EngineDisconnectedException>()));
      expect(client.state, IpcConnectionState.disconnected);
      expect(client.lastErrorMessage, isNotNull);
    });

    test('a framing violation is reported rather than silently ignored', () async {
      client = buildClient();
      await client.start();

      final Future<IpcStateChange> disconnected = client.stateChanges.firstWhere(
        (IpcStateChange change) => change.state == IpcConnectionState.disconnected,
      );

      engine.corruptNextReplyWith = Uint8List.fromList('Content-Length: nope\r\n\r\n{}'.codeUnits);
      unawaited(client.echo('trigger').catchError((Object _) => null));

      final IpcStateChange change = await disconnected;
      expect(change.detail, contains('Framing violation'));
    });

    test('refuses to send once the channel is gone', () async {
      client = buildClient();
      await client.start();
      await engine.crash();
      await pumpEventQueue();

      await expectLater(client.echo('x'), throwsA(isA<EngineDisconnectedException>()));
    });

    test('heartbeats mark the engine unresponsive, then disconnected', () async {
      client = buildClient(
        heartbeatInterval: const Duration(milliseconds: 40),
        heartbeatTimeout: const Duration(milliseconds: 30),
        missedHeartbeats: 2,
      );
      await client.start();

      final Future<IpcStateChange> unresponsive = client.stateChanges.firstWhere(
        (IpcStateChange change) => change.state == IpcConnectionState.unresponsive,
      );
      final Future<IpcStateChange> disconnected = client.stateChanges.firstWhere(
        (IpcStateChange change) => change.state == IpcConnectionState.disconnected,
      );

      engine.blackholeMethod = EngineMethods.ping;

      expect(await unresponsive, isA<IpcStateChange>());
      expect((await disconnected).detail, contains('heartbeat'));
    });

    test('recovers when heartbeats resume', () async {
      client = buildClient(
        heartbeatInterval: const Duration(milliseconds: 40),
        heartbeatTimeout: const Duration(milliseconds: 30),
        missedHeartbeats: 10,
      );
      await client.start();

      engine.blackholeMethod = EngineMethods.ping;
      await client.stateChanges.firstWhere(
        (IpcStateChange change) => change.state == IpcConnectionState.unresponsive,
      );

      engine.blackholeMethod = null;
      final IpcStateChange recovered = await client.stateChanges.firstWhere(
        (IpcStateChange change) => change.state == IpcConnectionState.ready,
      );

      expect(recovered.detail, contains('responding again'));
      await client.dispose();
    });
  });

  group('shutdown', () {
    test('asks the engine to exit and returns to idle', () async {
      client = buildClient();
      await client.start();

      await client.shutdown();

      expect(client.state, IpcConnectionState.idle);
      expect(
        engine.receivedRequests.map((Map<String, Object?> r) => r['method']),
        contains(EngineMethods.shutdown),
      );
    });

    test('shutdown is safe when the engine already died', () async {
      client = buildClient();
      await client.start();
      await engine.crash();
      await pumpEventQueue();

      await client.shutdown();
      expect(client.state, IpcConnectionState.idle);
    });

    test('reconnect establishes a brand new session', () async {
      client = buildClient();
      await client.start();
      await client.shutdown();

      final EngineHandshake handshake = await client.reconnect();

      expect(handshake.engineVersion, '1.0.0');
      expect(client.state, IpcConnectionState.ready);
      expect(engine.connectCount, 2);
      expect(await client.echo('after reconnect'), 'after reconnect');

      await client.dispose();
    });

    test('a disposed client refuses to start again', () async {
      client = buildClient();
      await client.start();
      await client.dispose();

      await expectLater(client.start(), throwsA(isA<StateError>()));
    });
  });
}
