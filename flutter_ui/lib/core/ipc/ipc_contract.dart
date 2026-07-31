/// Client-side mirror of the IPC contract specified in `docs/IPC_CONTRACT.md`.
///
/// Nothing in this file talks to a socket: it is the vocabulary shared by the transport,
/// the client, and the tests. Keeping the constants here (rather than as string literals
/// at call sites) is what lets `ipc_conformance_test.dart` compare this file against the
/// engine's own `--print-contract` output and fail the build on drift.
library;

import 'dart:convert';

/// Contract version this client implements. Sent in the handshake and on every frame.
const String kContractVersion = '1.0';

/// Version of the UI application itself, reported to the engine.
const String kClientVersion = '1.0.0';

/// Client identity reported in the handshake.
const String kClientName = 'win_utility_ui';

/// JSON-RPC protocol version.
const String kJsonRpcVersion = '2.0';

/// Frame payload ceiling, mirrored from `FrameConstants.MaxPayloadBytes`.
const int kMaxPayloadBytes = 32 * 1024 * 1024;

/// Method names implemented by the engine (mirrored from `--print-contract`).
abstract final class EngineMethods {
  static const String handshake = 'engine.handshake';
  static const String ping = 'engine.ping';
  static const String getStatus = 'engine.getStatus';
  static const String echo = 'engine.echo';
  static const String shutdown = 'engine.shutdown';

  static const String enumerateVolumes = 'disk.enumerateVolumes';
  static const String startScan = 'disk.startScan';
  static const String cancelScan = 'disk.cancelScan';
  static const String getChildren = 'disk.getChildren';
  static const String getScanStatus = 'disk.getScanStatus';

  static const String prepareDelete = 'files.prepareDelete';
  static const String executeSecureDelete = 'files.executeSecureDelete';

  static const String enumeratePackages = 'packages.enumerate';
  static const String removePackageCompletely = 'packages.removeCompletely';

  static const String createRestorePoint = 'system.createRestorePoint';

  /// The single server-to-client notification method; `params.type` discriminates.
  static const String event = 'engine.event';

  /// Reserved protocol-control notification.
  static const String cancelRequest = r'$/cancelRequest';

  static const List<String> all = <String>[
    handshake,
    ping,
    getStatus,
    echo,
    shutdown,
    enumerateVolumes,
    startScan,
    cancelScan,
    getChildren,
    getScanStatus,
    prepareDelete,
    executeSecureDelete,
    enumeratePackages,
    removePackageCompletely,
    createRestorePoint,
  ];
}

/// Values of the `type` discriminator on `engine.event` notifications.
abstract final class EngineEventTypes {
  static const String engineReady = 'EngineReady';
  static const String engineShuttingDown = 'EngineShuttingDown';
  static const String log = 'Log';
  static const String scanProgress = 'ScanProgress';
  static const String scanComplete = 'ScanComplete';
  static const String deletionProgress = 'DeletionProgress';
  static const String deletionComplete = 'DeletionComplete';
  static const String removalProgress = 'RemovalProgress';
  static const String removalComplete = 'RemovalComplete';
  static const String restorePointProgress = 'RestorePointProgress';

  static const List<String> all = <String>[
    engineReady,
    engineShuttingDown,
    log,
    scanProgress,
    scanComplete,
    deletionProgress,
    deletionComplete,
    removalProgress,
    removalComplete,
    restorePointProgress,
  ];
}

/// Error codes from `docs/IPC_CONTRACT.md` §9. The UI branches its recovery affordances on
/// these, so they are never repurposed.
abstract final class IpcErrorCodes {
  static const int parseError = -32700;
  static const int invalidRequest = -32600;
  static const int methodNotFound = -32601;
  static const int invalidParams = -32602;
  static const int internalError = -32603;

  static const int engineNotReady = -32000;
  static const int unsupportedContractVersion = -32001;
  static const int operationCancelled = -32002;
  static const int elevationRequired = -32003;
  static const int accessDenied = -32004;
  static const int pathNotFound = -32005;
  static const int operationInProgress = -32006;
  static const int timeout = -32007;
  static const int shuttingDown = -32008;
  static const int invalidState = -32009;

  static const List<int> all = <int>[
    parseError,
    invalidRequest,
    methodNotFound,
    invalidParams,
    internalError,
    engineNotReady,
    unsupportedContractVersion,
    operationCancelled,
    elevationRequired,
    accessDenied,
    pathNotFound,
    operationInProgress,
    timeout,
    shuttingDown,
    invalidState,
  ];

  static String nameOf(int code) => switch (code) {
    parseError => 'ParseError',
    invalidRequest => 'InvalidRequest',
    methodNotFound => 'MethodNotFound',
    invalidParams => 'InvalidParams',
    internalError => 'InternalError',
    engineNotReady => 'EngineNotReady',
    unsupportedContractVersion => 'UnsupportedContractVersion',
    operationCancelled => 'OperationCancelled',
    elevationRequired => 'ElevationRequired',
    accessDenied => 'AccessDenied',
    pathNotFound => 'PathNotFound',
    operationInProgress => 'OperationInProgress',
    timeout => 'Timeout',
    shuttingDown => 'ShuttingDown',
    invalidState => 'InvalidState',
    _ => 'Unknown',
  };

  /// Whether the UI should offer "retry the same call" for this code.
  static bool isRetryable(int code) =>
      code == engineNotReady || code == timeout || code == operationInProgress;
}

/// Engine process exit codes, used to explain a dead engine to the user instead of
/// reporting a bare "process exited".
abstract final class EngineExitCodes {
  static const int success = 0;
  static const int invalidCommandLine = 2;
  static const int noClientConnected = 3;
  static const int transportFailure = 4;
  static const int fatalError = 5;

  static String describe(int? code) => switch (code) {
    null => 'still running',
    success => 'exited cleanly',
    invalidCommandLine => 'rejected its command line (exit 2)',
    noClientConnected => 'timed out waiting for the UI to connect (exit 3)',
    transportFailure => 'could not create or keep the IPC channel (exit 4)',
    fatalError => 'hit a fatal error (exit 5)',
    _ => 'exited with code $code',
  };
}

/// A JSON-RPC error returned by the engine.
class IpcErrorResponse implements Exception {
  const IpcErrorResponse({
    required this.code,
    required this.message,
    this.data,
    this.method,
  });

  factory IpcErrorResponse.fromJson(Map<String, Object?> json, {String? method}) {
    return IpcErrorResponse(
      code: (json['code'] as num?)?.toInt() ?? IpcErrorCodes.internalError,
      message: json['message'] as String? ?? 'The engine returned an error without a message.',
      data: json['data'] is Map<String, Object?> ? json['data'] as Map<String, Object?> : null,
      method: method,
    );
  }

  final int code;
  final String message;
  final Map<String, Object?>? data;
  final String? method;

  String get codeName => IpcErrorCodes.nameOf(code);

  /// Contract versions the engine accepts, present on `-32001`.
  List<String>? get supportedVersions {
    final Object? supported = data?['supported'];
    if (supported is List) {
      return supported.whereType<String>().toList(growable: false);
    }
    return null;
  }

  String? get detail => data?['detail'] as String?;

  @override
  String toString() =>
      'IpcError $codeName ($code)${method == null ? '' : ' from $method'}: $message';
}

/// Raised when the channel dies: engine crash, pipe torn down, or framing violation.
class EngineDisconnectedException implements Exception {
  const EngineDisconnectedException(this.reason, {this.exitCode, this.stderrTail});

  final String reason;
  final int? exitCode;
  final String? stderrTail;

  @override
  String toString() => 'EngineDisconnected: $reason'
      '${exitCode == null ? '' : ' (engine ${EngineExitCodes.describe(exitCode)})'}';
}

/// Raised when a request is not answered inside its deadline.
class IpcTimeoutException implements Exception {
  const IpcTimeoutException(this.method, this.timeout);

  final String method;
  final Duration timeout;

  @override
  String toString() =>
      'IpcTimeout: $method did not answer within ${timeout.inMilliseconds} ms';
}

/// Builds a JSON-RPC request envelope.
Map<String, Object?> buildRequest({
  required Object id,
  required String method,
  Map<String, Object?>? params,
  String contractVersion = kContractVersion,
}) {
  return <String, Object?>{
    'jsonrpc': kJsonRpcVersion,
    'v': contractVersion,
    'id': id,
    'method': method,
    'params': ?params,
  };
}

/// Builds a JSON-RPC notification envelope (no `id`, no reply).
Map<String, Object?> buildNotification({
  required String method,
  Map<String, Object?>? params,
  String contractVersion = kContractVersion,
}) {
  return <String, Object?>{
    'jsonrpc': kJsonRpcVersion,
    'v': contractVersion,
    'method': method,
    'params': ?params,
  };
}

/// Result of `engine.handshake`.
class EngineHandshake {
  const EngineHandshake({
    required this.engineName,
    required this.engineVersion,
    required this.contractVersion,
    required this.supportedContractVersions,
    required this.processId,
    required this.elevated,
    required this.runtime,
    required this.operatingSystem,
    required this.architecture,
    required this.transport,
    required this.capabilities,
    required this.startedAtUtc,
    required this.serverTimeUtc,
    required this.handshakeMs,
  });

  factory EngineHandshake.fromJson(Map<String, Object?> json) {
    return EngineHandshake(
      engineName: json['engineName'] as String? ?? 'unknown',
      engineVersion: json['engineVersion'] as String? ?? 'unknown',
      contractVersion: json['contractVersion'] as String? ?? kContractVersion,
      supportedContractVersions:
          (json['supportedContractVersions'] as List?)?.whereType<String>().toList(
                growable: false,
              ) ??
              const <String>[],
      processId: (json['processId'] as num?)?.toInt() ?? -1,
      elevated: json['elevated'] as bool? ?? false,
      runtime: json['runtime'] as String? ?? 'unknown',
      operatingSystem: json['operatingSystem'] as String? ?? 'unknown',
      architecture: json['architecture'] as String? ?? 'unknown',
      transport: json['transport'] as String? ?? 'unknown',
      capabilities:
          (json['capabilities'] as List?)?.whereType<String>().toList(growable: false) ??
              const <String>[],
      startedAtUtc: json['startedAtUtc'] as String? ?? '',
      serverTimeUtc: json['serverTimeUtc'] as String? ?? '',
      handshakeMs: (json['handshakeMs'] as num?)?.toDouble() ?? 0,
    );
  }

  final String engineName;
  final String engineVersion;
  final String contractVersion;
  final List<String> supportedContractVersions;
  final int processId;
  final bool elevated;
  final String runtime;
  final String operatingSystem;
  final String architecture;
  final String transport;
  final List<String> capabilities;
  final String startedAtUtc;
  final String serverTimeUtc;
  final double handshakeMs;

  bool supports(String capability) => capabilities.contains(capability);
}

/// Result of `engine.getStatus`.
class EngineStatus {
  const EngineStatus({
    required this.state,
    required this.uptimeMs,
    required this.processId,
    required this.elevated,
    required this.contractVersion,
    required this.transport,
    required this.endpoint,
    required this.activeRequests,
    required this.requestsHandled,
    required this.managedMemoryBytes,
    required this.workingSetBytes,
  });

  factory EngineStatus.fromJson(Map<String, Object?> json) {
    return EngineStatus(
      state: json['state'] as String? ?? 'unknown',
      uptimeMs: (json['uptimeMs'] as num?)?.toDouble() ?? 0,
      processId: (json['processId'] as num?)?.toInt() ?? -1,
      elevated: json['elevated'] as bool? ?? false,
      contractVersion: json['contractVersion'] as String? ?? kContractVersion,
      transport: json['transport'] as String? ?? 'unknown',
      endpoint: json['endpoint'] as String? ?? 'unknown',
      activeRequests: (json['activeRequests'] as num?)?.toInt() ?? 0,
      requestsHandled: (json['requestsHandled'] as num?)?.toInt() ?? 0,
      managedMemoryBytes: (json['managedMemoryBytes'] as num?)?.toInt() ?? 0,
      workingSetBytes: (json['workingSetBytes'] as num?)?.toInt() ?? 0,
    );
  }

  final String state;
  final double uptimeMs;
  final int processId;
  final bool elevated;
  final String contractVersion;
  final String transport;
  final String endpoint;
  final int activeRequests;
  final int requestsHandled;
  final int managedMemoryBytes;
  final int workingSetBytes;
}

/// An `engine.event` notification.
class EngineEvent {
  const EngineEvent({required this.type, required this.params});

  factory EngineEvent.fromParams(Map<String, Object?> params) {
    return EngineEvent(type: params['type'] as String? ?? 'Unknown', params: params);
  }

  final String type;
  final Map<String, Object?> params;

  /// Unknown event types are represented rather than dropped, so a newer engine talking to
  /// an older UI degrades instead of failing.
  bool get isKnown => EngineEventTypes.all.contains(type);

  @override
  String toString() => 'EngineEvent($type, ${jsonEncode(params)})';
}

/// The engine's stderr ready line, described in `docs/IPC_CONTRACT.md` §10.
class EngineReadyLine {
  const EngineReadyLine({
    required this.contractVersion,
    required this.transport,
    required this.endpoint,
    required this.pid,
    required this.engineVersion,
    required this.startupMs,
  });

  /// Returns `null` when [line] is not the ready line, so ordinary log output on stderr is
  /// simply ignored.
  static EngineReadyLine? tryParse(String line) {
    final String trimmed = line.trim();
    if (!trimmed.startsWith('{') || !trimmed.contains('"ready"')) {
      return null;
    }

    try {
      final Object? decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, Object?> || decoded['event'] != 'ready') {
        return null;
      }

      return EngineReadyLine(
        contractVersion: decoded['v'] as String? ?? kContractVersion,
        transport: decoded['transport'] as String? ?? 'pipe',
        endpoint: decoded['endpoint'] as String? ?? '',
        pid: (decoded['pid'] as num?)?.toInt() ?? -1,
        engineVersion: decoded['engineVersion'] as String? ?? 'unknown',
        startupMs: (decoded['startupMs'] as num?)?.toDouble() ?? 0,
      );
    } on FormatException {
      return null;
    }
  }

  final String contractVersion;
  final String transport;
  final String endpoint;
  final int pid;
  final String engineVersion;
  final double startupMs;
}
