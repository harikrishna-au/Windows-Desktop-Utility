import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/core/ipc/engine_channel.dart';
import 'package:win_utility_ui/core/ipc/engine_locator.dart';
import 'package:win_utility_ui/core/ipc/frame_codec.dart';
import 'package:win_utility_ui/core/ipc/ipc_client.dart';
import 'package:win_utility_ui/core/ipc/ipc_contract.dart';

/// End-to-end IPC against the real engine binary, over the channel that ships.
///
/// The unit tests prove the client's logic against a fake; only this file proves the two processes
/// actually agree. It spawns the engine, negotiates over its real stdin and stdout, and asserts on
/// the engine's exit code every time, because "no orphaned engine survives the UI" is a T7
/// requirement and not something to infer from the absence of complaints.
///
/// Nothing here is Windows-specific: the transport is a pipe pair from `Process.start`, which
/// behaves the same on every host, so the framing, the handshake, and the failure paths under test
/// are exactly the ones that run on Windows.
void main() {
  late File engine;

  setUpAll(() {
    engine = EngineLocator.locate();
  });

  /// Runs [body] with a live session and guarantees teardown even when an expectation fails.
  Future<void> withSession(Future<void> Function(IpcClient client) body) async {
    final IpcClient client = IpcClient(
      channelFactory: ProcessEngineChannelFactory(executable: engine),
      heartbeatInterval: const Duration(seconds: 1),
      heartbeatTimeout: const Duration(seconds: 2),
    );

    try {
      await client.start();
      await body(client);
    } finally {
      await client.dispose();
    }
  }

  group('session', () {
    test('completes a handshake well inside the 500 ms budget', () async {
      await withSession((IpcClient client) async {
        final EngineHandshake handshake = client.handshake!;

        expect(handshake.contractVersion, kContractVersion);
        expect(handshake.engineName, 'WinUtility.Engine');
        expect(handshake.supportedContractVersions, contains(kContractVersion));
        expect(handshake.transport, 'stdio');
        expect(handshake.processId, greaterThan(0));
        expect(handshake.elevated, isFalse);
        expect(handshake.runtime, contains('.NET'));

        // Well inside the T1 cold-start budget, and measured rather than asserted.
        expect(
          client.metrics!.handshakeMs,
          lessThan(500),
          reason: 'handshake took ${client.metrics!.handshakeMs} ms',
        );
      });
    });

    test('advertises every v1.0 capability the UI depends on', () async {
      await withSession((IpcClient client) async {
        for (final String capability in <String>[
          EngineMethods.ping,
          EngineMethods.getStatus,
          EngineMethods.echo,
          EngineMethods.shutdown,
          'notifications',
          'cancellation',
        ]) {
          expect(
            client.handshake!.supports(capability),
            isTrue,
            reason: 'the engine did not advertise $capability',
          );
        }
      });
    });

    test('announces EngineReady on the stderr ready line before the pipe opens', () async {
      await withSession((IpcClient client) async {
        // Startup timings only exist because the engine reported them; a zero here would mean
        // the ready line was missed and cold start was measured by polling instead.
        expect(client.metrics!.engineStartupMs, greaterThan(0));
        expect(client.endpoint, isNotEmpty);
        expect(client.enginePid, greaterThan(0));
      });
    });

    test('round-trips every JSON shape without loss', () async {
      await withSession((IpcClient client) async {
        final List<Object?> payloads = <Object?>[
          null,
          true,
          0,
          -1,
          9007199254740991,
          3.5,
          '',
          'plain text',
          // Non-ASCII must survive as UTF-8 rather than arriving as escape sequences, which is
          // what makes the engine safe for real Windows paths.
          r'C:\Users\Ítalo\Документы\日本語\folder (1)\file [v2].txt',
          '\u{1F600} emoji and \t tabs \n newlines \\ backslash " quote',
          <Object?>[],
          <Object?>[1, 'two', null, false, <String, Object?>{'nested': true}],
          <String, Object?>{},
          <String, Object?>{
            'deep': <String, Object?>{
              'deeper': <String, Object?>{
                'deepest': <Object?>[1, 2, 3],
              },
            },
          },
        ];

        for (final Object? payload in payloads) {
          expect(
            await client.echo(payload),
            payload,
            reason: 'echo lost fidelity for ${jsonEncode(payload)}',
          );
        }
      });
    });

    test('round-trips a payload far larger than one socket read', () async {
      await withSession((IpcClient client) async {
        // 1 MiB crosses many reads in both directions, which is what exercises the framing.
        final String big = List<String>.filled(1024, 'x' * 1024).join();
        final Object? echoed = await client.echo(big);

        expect(echoed, isA<String>());
        expect((echoed as String).length, big.length);
        expect(echoed, big);
      });
    });

    test('handles a burst of concurrent requests without mixing up responses', () async {
      await withSession((IpcClient client) async {
        final List<Future<Object?>> futures = <Future<Object?>>[
          for (int i = 0; i < 200; i++) client.echo('request-$i'),
        ];

        final List<Object?> results = await Future.wait(futures);
        expect(results, <Object?>[for (int i = 0; i < 200; i++) 'request-$i']);
      });
    });

    test('reports live status', () async {
      await withSession((IpcClient client) async {
        await client.echo('warm');
        final EngineStatus status = await client.getStatus();

        expect(status.state, 'ready');
        expect(status.contractVersion, kContractVersion);
        expect(status.transport, 'stdio');
        expect(status.processId, client.handshake!.processId);
        expect(status.uptimeMs, greaterThan(0));
        expect(status.requestsHandled, greaterThan(0));
        expect(status.workingSetBytes, greaterThan(0));
      });
    });

    test('measures a round trip with ping', () async {
      await withSession((IpcClient client) async {
        final Duration rtt = await client.ping();
        expect(rtt.inMilliseconds, lessThan(500), reason: 'ping round trip was $rtt');
      });
    });

    test('rejects a second handshake instead of resetting the session', () async {
      await withSession((IpcClient client) async {
        await expectLater(
          client.call(
            EngineMethods.handshake,
            params: <String, Object?>{
              'clientName': 'imposter',
              'clientVersion': '0.0.1',
              'contractVersion': kContractVersion,
              'processId': 1,
            },
          ),
          throwsA(
            isA<IpcErrorResponse>()
                .having((IpcErrorResponse e) => e.code, 'code', IpcErrorCodes.invalidState),
          ),
        );

        // The rejection must not have damaged the session.
        expect(await client.echo('alive'), 'alive');
      });
    });
  });

  group('error handling', () {
    test('an unknown method returns MethodNotFound and keeps the session usable', () async {
      await withSession((IpcClient client) async {
        await expectLater(
          // Must be a method that is not on the v1 contract — disk.* is registered now.
          client.call('future.featureX'),
          throwsA(
            isA<IpcErrorResponse>()
                .having((IpcErrorResponse e) => e.code, 'code', IpcErrorCodes.methodNotFound)
                .having((IpcErrorResponse e) => e.message, 'message', contains('future.featureX')),
          ),
        );

        expect(await client.echo('alive'), 'alive');
      });
    });

    test('malformed params return InvalidParams, not a crash', () async {
      await withSession((IpcClient client) async {
        await expectLater(
          // engine.echo requires a payload member; omitting it is a contract violation.
          client.call(EngineMethods.echo),
          throwsA(
            isA<IpcErrorResponse>()
                .having((IpcErrorResponse e) => e.code, 'code', IpcErrorCodes.invalidParams),
          ),
        );

        expect(await client.echo('alive'), 'alive');
      });
    });

    test('every error carries a machine-readable name alongside the message', () async {
      await withSession((IpcClient client) async {
        try {
          await client.call('nope.notAMethod');
          fail('expected the engine to reject an unknown method');
        } on IpcErrorResponse catch (error) {
          expect(error.data, isNotNull);
          expect(error.data!['errorName'], IpcErrorCodes.nameOf(error.code));
          expect(error.message, isNotEmpty);
        }
      });
    });

    test('a request before the handshake is refused with EngineNotReady', () async {
      // Bypasses IpcClient so the handshake can be skipped deliberately.
      final ProcessEngineChannelFactory factory = ProcessEngineChannelFactory(executable: engine);
      final EngineChannel channel = await factory.open();
      final RawSession session = RawSession(channel);

      try {
        final Map<String, Object?> reply = await session.request(
          EngineMethods.getStatus,
        );
        final Map<String, Object?>? error = reply['error'] as Map<String, Object?>?;

        expect(error, isNotNull, reason: 'the engine answered getStatus before a handshake');
        expect(error!['code'], IpcErrorCodes.engineNotReady);
      } finally {
        await session.close();
      }
    });

    test('an unparseable frame is answered with ParseError', () async {
      final ProcessEngineChannelFactory factory = ProcessEngineChannelFactory(executable: engine);
      final EngineChannel channel = await factory.open();
      final RawSession session = RawSession(channel);

      try {
        final Map<String, Object?> reply = await session.sendRaw('{ this is not json');
        final Map<String, Object?>? error = reply['error'] as Map<String, Object?>?;

        expect(error, isNotNull);
        expect(error!['code'], IpcErrorCodes.parseError);
      } finally {
        await session.close();
      }
    });
  });

  group('process lifecycle', () {
    test('shutdown exits cleanly with code 0 and leaves no process behind', () async {
      final ProcessEngineChannelFactory factory = ProcessEngineChannelFactory(executable: engine);
      final IpcClient client = IpcClient(channelFactory: factory, heartbeatInterval: Duration.zero);

      await client.start();
      final int enginePid = client.enginePid!;

      final Future<EngineEvent> shuttingDown = client.events.firstWhere(
        (EngineEvent event) => event.type == EngineEventTypes.engineShuttingDown,
      );

      await client.shutdown();

      expect((await shuttingDown).params['exitCode'], 0);
      expect(client.state, IpcConnectionState.idle);
      expect(await isProcessAlive(enginePid), isFalse, reason: 'engine $enginePid outlived the UI');
    });

    test('a client that disappears does not leave the engine running', () async {
      final ProcessEngineChannelFactory factory = ProcessEngineChannelFactory(executable: engine);
      final EngineChannel channel = await factory.open();
      final int enginePid = channel.process!.pid;

      // Drop the channel without saying goodbye: the engine must notice the disconnect and exit
      // on its own rather than lingering forever.
      await channel.transport.close();

      final int exitCode = await channel.process!.exitCode.timeout(
        const Duration(seconds: 10),
        onTimeout: () => -1,
      );

      expect(exitCode, isNot(-1), reason: 'the engine survived losing its only client');
      expect(await isProcessAlive(enginePid), isFalse);
    });

    test('a pipe-mode engine that is never connected to gives up rather than lingering', () async {
      // The UI never launches the engine this way. The elevated instances of T4 and T6 do: they
      // cannot inherit stdio across the UAC boundary, so the unelevated engine brokers them over a
      // named pipe. An elevated engine whose broker died must not sit waiting forever, which is
      // what this bound is for.
      final Process process = await Process.start(engine.path, <String>[
        '--transport',
        'pipe',
        '--pipe-name',
        'wu-idle-${DateTime.now().microsecondsSinceEpoch}',
        '--idle-timeout-ms',
        '700',
      ]);

      final int exitCode = await process.exitCode.timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          process.kill(ProcessSignal.sigkill);
          return -1;
        },
      );

      expect(exitCode, EngineExitCodes.noClientConnected);
    });

    test('rejects an invalid command line with code 2 and explains why', () async {
      final ProcessResult result = await Process.run(engine.path, <String>[
        '--transport',
        'carrier-pigeon',
      ]);

      expect(result.exitCode, EngineExitCodes.invalidCommandLine);
      expect(result.stderr.toString(), contains('carrier-pigeon'));
    });

    test('a SIGTERM-style kill is survivable: the UI reports a disconnect, not a hang', () async {
      final ProcessEngineChannelFactory factory = ProcessEngineChannelFactory(executable: engine);
      final IpcClient client = IpcClient(channelFactory: factory, heartbeatInterval: Duration.zero);

      try {
        await client.start();
        final Future<IpcStateChange> disconnected = client.stateChanges.firstWhere(
          (IpcStateChange change) => change.state == IpcConnectionState.disconnected,
        );

        Process.killPid(client.enginePid!, ProcessSignal.sigkill);

        final IpcStateChange change = await disconnected.timeout(const Duration(seconds: 10));
        expect(change.detail, isNotNull);
        expect(client.lastErrorMessage, isNotNull);
      } finally {
        await client.dispose();
      }
    });
  });

  group('contract conformance', () {
    test('the engine and the UI agree on every name in the contract', () async {
      final ProcessResult result = await Process.run(engine.path, <String>['--print-contract']);
      expect(result.exitCode, 0);

      final Map<String, Object?> surface =
          jsonDecode(result.stderr.toString().trim()) as Map<String, Object?>;

      expect(surface['contractVersion'], kContractVersion);
      expect(surface['maxPayloadBytes'], kMaxPayloadBytes);
      expect(surface['notificationMethod'], EngineMethods.event);
      expect(
        (surface['methods']! as List<Object?>).cast<String>(),
        EngineMethods.all,
        reason: 'EngineMethods.all has drifted from the engine',
      );
      expect(
        (surface['eventTypes']! as List<Object?>).cast<String>(),
        EngineEventTypes.all,
        reason: 'EngineEventTypes.all has drifted from the engine',
      );
      expect(
        (surface['errorCodes']! as List<Object?>).cast<int>(),
        IpcErrorCodes.all,
        reason: 'IpcErrorCodes.all has drifted from the engine',
      );
      expect(
        (surface['transports']! as List<Object?>).cast<String>(),
        containsAll(<String>['pipe', 'stdio']),
      );
    });
  });
}

/// Drives the engine directly, for the cases that must break the client's rules on purpose.
class RawSession {
  RawSession(this.channel) {
    _subscription = channel.transport.incoming.listen((Uint8List chunk) {
      for (final Uint8List payload in _decoder.addChunk(chunk)) {
        final Map<String, Object?> envelope = FrameDecoder.decodeEnvelope(payload);

        // Anything with a result or an error is a reply. The id is deliberately not used as the
        // discriminator: a parse error has no id to echo back, so JSON-RPC requires a null one.
        final bool isReply =
            envelope.containsKey('result') || envelope.containsKey('error');
        if (isReply && !_reply.isCompleted) {
          _reply.complete(envelope);
        }
      }
    });
  }

  final EngineChannel channel;
  final FrameDecoder _decoder = FrameDecoder();
  late final StreamSubscription<Uint8List> _subscription;
  Completer<Map<String, Object?>> _reply = Completer<Map<String, Object?>>();

  Future<Map<String, Object?>> request(String method, {Map<String, Object?>? params}) async {
    _reply = Completer<Map<String, Object?>>();
    await channel.transport.send(
      FrameCodec.encode(buildRequest(id: 1, method: method, params: params)),
    );
    return _reply.future.timeout(const Duration(seconds: 10));
  }

  /// Sends a well-formed frame wrapping a malformed payload.
  Future<Map<String, Object?>> sendRaw(String payload) async {
    _reply = Completer<Map<String, Object?>>();
    await channel.transport.send(FrameCodec.encodeBytes(utf8.encode(payload)));
    return _reply.future.timeout(const Duration(seconds: 10));
  }

  Future<void> close() async {
    await _subscription.cancel();
    await channel.transport.close();
    await channel.process?.stop(grace: const Duration(seconds: 2));
  }
}

/// True when [pid] still exists. Used to prove no engine is orphaned.
Future<bool> isProcessAlive(int pid) async {
  if (Platform.isWindows) {
    final ProcessResult result = await Process.run('tasklist', <String>[
      '/FI',
      'PID eq $pid',
      '/NH',
    ]);
    return result.stdout.toString().contains('$pid');
  }

  final ProcessResult result = await Process.run('ps', <String>['-p', '$pid']);
  return result.exitCode == 0;
}
