import 'dart:io';

import 'engine_locator.dart';
import 'engine_process.dart';
import 'ipc_contract.dart';
import 'transport/ipc_transport.dart';
import 'transport/stdio_transport.dart';

/// A live channel plus the process behind it.
class EngineChannel {
  const EngineChannel({required this.transport, this.process, this.readyLine});

  final IpcTransport transport;

  /// Null when the channel was not created by spawning a process, as in the unit tests.
  final EngineProcess? process;

  final EngineReadyLine? readyLine;
}

/// Opens a channel to an engine. Injected into the client so the unit tests can supply an
/// in-memory engine and exercise every code path above the transport without a real process.
abstract interface class EngineChannelFactory {
  Future<EngineChannel> open();
}

/// Spawns the engine and talks to it over its stdin and stdout.
///
/// Stdio rather than a named pipe, deliberately. The UI process is not permitted to make Windows
/// API calls, and a named-pipe client in Dart means calling `CreateFileW`, `ReadFile` and
/// `WriteFile` through FFI — which is exactly such a call, for no benefit the protocol can see.
/// Handing the child a pipe pair is the operating system's job, and `Process.start` already does
/// it. The engine keeps its named-pipe server for the one case stdio genuinely cannot serve: an
/// elevated engine instance, which cannot inherit handles across the UAC boundary and is therefore
/// brokered by the unelevated engine, in .NET, where Windows API calls belong.
///
/// The consequence for this class is that stdout is a binary data channel, not a log. The engine
/// writes every diagnostic to stderr; anything printed to stdout that is not a frame is a protocol
/// violation and the client treats it as one.
class ProcessEngineChannelFactory implements EngineChannelFactory {
  const ProcessEngineChannelFactory({
    this.executable,
    this.logLevel = 'info',
    this.logFilePath,
    this.readyTimeout = const Duration(seconds: 10),
  });

  /// Overrides discovery; when null, [EngineLocator] finds the binary.
  final File? executable;

  final String logLevel;
  final String? logFilePath;
  final Duration readyTimeout;

  @override
  Future<EngineChannel> open() async {
    final File binary = executable ?? EngineLocator.locate();

    final EngineProcess process = await EngineProcess.start(
      executable: binary,
      arguments: <String>[
        '--transport',
        'stdio',
        '--log-level',
        logLevel,
        if (logFilePath != null) ...<String>['--log-file', logFilePath!],
      ],
      readyTimeout: readyTimeout,
    );

    final IpcTransport transport = StdioTransport(process.process);

    try {
      await transport.connect();
    } on IpcTransportException {
      await process.stop(grace: const Duration(milliseconds: 500));
      rethrow;
    }

    return EngineChannel(
      transport: transport,
      process: process,
      readyLine: process.readyLine,
    );
  }
}
