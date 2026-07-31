import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'ipc_contract.dart';

/// Owns the engine child process: launch, ready-line handshake, log capture, and teardown.
///
/// Two properties are load-bearing:
///
/// * **The ready line removes polling from cold start.** The engine prints one JSON line to
///   stderr the moment its pipe is listening, so the UI connects immediately instead of
///   retrying on a timer.
/// * **stderr is never discarded.** The tail is kept in memory and attached to any failure, so
///   "the engine did not start" is always accompanied by the engine's own explanation.
class EngineProcess {
  EngineProcess._(this._process, this.readyLine, this._logLines, this._stderrTail);

  final Process _process;

  /// What the engine reported about itself once it began listening.
  final EngineReadyLine readyLine;

  final Stream<String> _logLines;
  final Queue<String> _stderrTail;

  static const int _stderrTailLines = 50;

  int get pid => _process.pid;

  Process get process => _process;

  /// Diagnostics the engine wrote to stderr after the ready line.
  Stream<String> get logLines => _logLines;

  /// Completes when the process exits.
  Future<int> get exitCode => _process.exitCode;

  /// The last lines the engine wrote to stderr, for attaching to error reports.
  String get stderrTail => _stderrTail.join('\n');

  /// Starts the engine and waits for its ready line.
  ///
  /// Throws [EngineStartupException] if the engine exits first, or does not become ready
  /// within [readyTimeout].
  static Future<EngineProcess> start({
    required File executable,
    required List<String> arguments,
    Duration readyTimeout = const Duration(seconds: 10),
    Map<String, String>? environment,
  }) async {
    final Process process;
    try {
      process = await Process.start(
        executable.path,
        arguments,
        environment: environment,
        runInShell: false,
      );
    } on ProcessException catch (error) {
      throw EngineStartupException(
        'The engine executable could not be launched: ${error.message}',
        executablePath: executable.path,
      );
    }

    final Completer<EngineReadyLine> ready = Completer<EngineReadyLine>();
    final StreamController<String> logs = StreamController<String>.broadcast();
    final Queue<String> tail = Queue<String>();

    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
      (String line) {
        if (!ready.isCompleted) {
          final EngineReadyLine? parsed = EngineReadyLine.tryParse(line);
          if (parsed != null) {
            ready.complete(parsed);
            return;
          }
        }

        tail.addLast(line);
        while (tail.length > _stderrTailLines) {
          tail.removeFirst();
        }

        if (!logs.isClosed) {
          logs.add(line);
        }
      },
      onDone: () {
        if (!logs.isClosed) {
          logs.close();
        }
      },
      cancelOnError: false,
    );

    // stdout is either the data channel (stdio transport) or unused (pipe transport). Either
    // way it must be drained so a full pipe buffer can never stall the engine.
    unawaited(
      process.exitCode.then((int code) {
        if (!ready.isCompleted) {
          ready.completeError(
            EngineStartupException(
              'The engine ${EngineExitCodes.describe(code)} before it began listening.',
              executablePath: executable.path,
              exitCode: code,
              stderrTail: tail.join('\n'),
            ),
          );
        }
      }),
    );

    final EngineReadyLine readyLine;
    try {
      readyLine = await ready.future.timeout(
        readyTimeout,
        onTimeout: () => throw EngineStartupException(
          'The engine did not report readiness within ${readyTimeout.inMilliseconds} ms.',
          executablePath: executable.path,
          stderrTail: tail.join('\n'),
        ),
      );
    } on EngineStartupException {
      process.kill(ProcessSignal.sigkill);
      rethrow;
    }

    return EngineProcess._(process, readyLine, logs.stream, tail);
  }

  /// Waits for a cooperative exit, then escalates.
  ///
  /// The caller is expected to have sent `engine.shutdown` first; this is the safety net that
  /// guarantees no orphaned engine survives the UI, which is a Stage 1 success criterion.
  Future<int> stop({Duration grace = const Duration(seconds: 3)}) async {
    final Future<int> exited = _process.exitCode;

    final int? code = await exited.timeout(grace, onTimeout: () => -1).then(
          (int value) => value == -1 ? null : value,
        );
    if (code != null) {
      return code;
    }

    _process.kill();
    final int? afterTerm = await exited
        .timeout(const Duration(seconds: 2), onTimeout: () => -1)
        .then((int value) => value == -1 ? null : value);
    if (afterTerm != null) {
      return afterTerm;
    }

    _process.kill(ProcessSignal.sigkill);
    return exited;
  }
}

class EngineStartupException implements Exception {
  const EngineStartupException(
    this.message, {
    required this.executablePath,
    this.exitCode,
    this.stderrTail,
  });

  final String message;
  final String executablePath;
  final int? exitCode;
  final String? stderrTail;

  @override
  String toString() {
    final StringBuffer buffer = StringBuffer('EngineStartupException: $message')
      ..write('\n  executable: $executablePath');
    if (exitCode != null) {
      buffer.write('\n  exit code: $exitCode');
    }
    if (stderrTail != null && stderrTail!.isNotEmpty) {
      buffer.write('\n  engine stderr:\n${stderrTail!.split('\n').map((String l) => '    $l').join('\n')}');
    }
    return buffer.toString();
  }
}
