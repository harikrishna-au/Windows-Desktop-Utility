import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/core/ipc/ipc_contract.dart';
void main() {
  group('envelopes', () {
    test('a request carries jsonrpc, the contract version, an id and a method', () {
      final Map<String, Object?> request = buildRequest(
        id: 7,
        method: EngineMethods.ping,
        params: <String, Object?>{'nonce': 'n'},
      );

      expect(request, <String, Object?>{
        'jsonrpc': '2.0',
        'v': '1.0',
        'id': 7,
        'method': 'engine.ping',
        'params': <String, Object?>{'nonce': 'n'},
      });
    });

    test('a request without params omits the member entirely', () {
      expect(buildRequest(id: 1, method: EngineMethods.getStatus).containsKey('params'), isFalse);
    });

    test('a notification carries no id, because it must never be answered', () {
      final Map<String, Object?> notification = buildNotification(
        method: EngineMethods.cancelRequest,
        params: <String, Object?>{'id': 3},
      );

      expect(notification.containsKey('id'), isFalse);
      expect(notification['method'], r'$/cancelRequest');
    });
  });

  group('error codes', () {
    test('every documented code has a name', () {
      for (final int code in IpcErrorCodes.all) {
        expect(IpcErrorCodes.nameOf(code), isNot('Unknown'), reason: 'code $code');
      }
    });

    test('codes are unique', () {
      expect(IpcErrorCodes.all.toSet(), hasLength(IpcErrorCodes.all.length));
    });

    test('application codes stay inside the JSON-RPC reserved range', () {
      const List<int> applicationCodes = <int>[
        IpcErrorCodes.engineNotReady,
        IpcErrorCodes.unsupportedContractVersion,
        IpcErrorCodes.operationCancelled,
        IpcErrorCodes.elevationRequired,
        IpcErrorCodes.accessDenied,
        IpcErrorCodes.pathNotFound,
        IpcErrorCodes.operationInProgress,
        IpcErrorCodes.timeout,
        IpcErrorCodes.shuttingDown,
        IpcErrorCodes.invalidState,
      ];

      for (final int code in applicationCodes) {
        expect(code, inInclusiveRange(-32099, -32000));
      }
    });

    test('parses an error response including the supported-versions hint', () {
      final IpcErrorResponse error = IpcErrorResponse.fromJson(
        <String, Object?>{
          'code': IpcErrorCodes.unsupportedContractVersion,
          'message': 'nope',
          'data': <String, Object?>{
            'errorName': 'UnsupportedContractVersion',
            'supported': <String>['1.0'],
            'detail': 'Requested 2.0.',
          },
        },
        method: EngineMethods.handshake,
      );

      expect(error.codeName, 'UnsupportedContractVersion');
      expect(error.supportedVersions, <String>['1.0']);
      expect(error.detail, 'Requested 2.0.');
      expect(error.toString(), contains('engine.handshake'));
    });

    test('survives an error object with no data', () {
      final IpcErrorResponse error =
          IpcErrorResponse.fromJson(<String, Object?>{'code': -32601, 'message': 'gone'});

      expect(error.supportedVersions, isNull);
      expect(error.detail, isNull);
    });

    test('marks only the recoverable codes as retryable', () {
      expect(IpcErrorCodes.isRetryable(IpcErrorCodes.timeout), isTrue);
      expect(IpcErrorCodes.isRetryable(IpcErrorCodes.engineNotReady), isTrue);
      expect(IpcErrorCodes.isRetryable(IpcErrorCodes.accessDenied), isFalse);
      expect(IpcErrorCodes.isRetryable(IpcErrorCodes.invalidParams), isFalse);
    });
  });

  group('exit codes', () {
    test('every documented exit code has an explanation the UI can show', () {
      for (final int code in <int>[0, 2, 3, 4, 5]) {
        expect(EngineExitCodes.describe(code), isNot(contains('exited with code')));
      }
      expect(EngineExitCodes.describe(null), 'still running');
      expect(EngineExitCodes.describe(137), contains('137'));
    });
  });

  group('ready line', () {
    test('parses the engine ready line', () {
      final EngineReadyLine? ready = EngineReadyLine.tryParse(
        '{"event":"ready","v":"1.0","transport":"stdio",'
        '"endpoint":"stdio","pid":5150,"engineVersion":"1.0.0","startupMs":11.8}',
      );

      expect(ready, isNotNull);
      expect(ready!.pid, 5150);
      expect(ready.transport, 'stdio');
      expect(ready.startupMs, 11.8);
    });

    test('parses a pipe ready line too, which is what an elevated instance announces', () {
      // The UI never opens a pipe itself, but the same parser reads the line an elevated engine
      // prints when the unelevated engine brokers it.
      final EngineReadyLine? ready = EngineReadyLine.tryParse(
        '{"event":"ready","v":"1.0","transport":"pipe",'
        r'"endpoint":"\\\\.\\pipe\\WinUtility.Engine.ab12","pid":5150,'
        '"engineVersion":"1.0.0","startupMs":11.8}',
      );

      expect(ready!.transport, 'pipe');
      expect(ready.endpoint, r'\\.\pipe\WinUtility.Engine.ab12');
    });

    test('ignores ordinary log lines', () {
      expect(EngineReadyLine.tryParse('2025-07-29T18:20:11Z [info ] lifecycle Ready.'), isNull);
      expect(EngineReadyLine.tryParse(''), isNull);
      expect(EngineReadyLine.tryParse('{"event":"other"}'), isNull);
    });

    test('ignores a truncated line rather than throwing', () {
      expect(EngineReadyLine.tryParse('{"event":"ready","v":'), isNull);
    });
  });

  group('handshake result', () {
    test('parses a complete result', () {
      final EngineHandshake handshake = EngineHandshake.fromJson(<String, Object?>{
        'engineName': 'WinUtility.Engine',
        'engineVersion': '1.0.0',
        'contractVersion': '1.0',
        'supportedContractVersions': <String>['1.0'],
        'processId': 5150,
        'elevated': false,
        'runtime': '.NET 8.0.23',
        'operatingSystem': 'Windows',
        'architecture': 'X64',
        'transport': 'pipe',
        'capabilities': <String>['engine.ping', 'notifications'],
        'startedAtUtc': '2025-07-29T18:20:11.412Z',
        'serverTimeUtc': '2025-07-29T18:20:11.508Z',
        'handshakeMs': 96.4,
      });

      expect(handshake.supports('engine.ping'), isTrue);
      expect(handshake.supports('disk.startScan'), isFalse);
      expect(handshake.elevated, isFalse);
      expect(handshake.handshakeMs, 96.4);
    });

    test('tolerates a result missing optional fields', () {
      final EngineHandshake handshake = EngineHandshake.fromJson(<String, Object?>{});

      expect(handshake.engineVersion, 'unknown');
      expect(handshake.capabilities, isEmpty);
    });
  });

  group('events', () {
    test('flags unknown event types instead of dropping them', () {
      final EngineEvent known =
          EngineEvent.fromParams(<String, Object?>{'type': EngineEventTypes.engineReady});
      final EngineEvent future =
          EngineEvent.fromParams(<String, Object?>{'type': 'FutureFeatureX', 'progress': 45});

      expect(known.isKnown, isTrue);
      expect(future.isKnown, isFalse);
      expect(future.params['progress'], 45);
    });
  });

}
