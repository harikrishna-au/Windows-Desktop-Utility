import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/core/ipc/engine_channel.dart';
import 'package:win_utility_ui/core/ipc/engine_locator.dart';
import 'package:win_utility_ui/core/ipc/ipc_client.dart';

/// Measures the cold-start budget rather than asserting it from a single lucky run.
///
/// Stage 1 asks for "engine start under 2 s, interactive under 3 s". A single measurement says
/// nothing about that, so this runs the whole sequence repeatedly and judges the distribution:
/// the median for the typical case, the 95th percentile for the case a user actually complains
/// about, and the worst run as a hard ceiling.
///
/// What is measured is everything the UI waits for before it can show a connected engine:
/// process spawn, the engine's ready line, opening the channel, and the handshake round trip.
void main() {
  const int runs = 12;

  /// The interactive budget. The engine-start budget is checked separately below.
  const double interactiveBudgetMs = 3000;
  const double engineStartBudgetMs = 2000;

  test('cold start stays inside the Stage 1 budget across $runs consecutive runs', () async {
    final File engine = EngineLocator.locate();
    final List<ColdStartMetrics> samples = <ColdStartMetrics>[];

    for (int run = 0; run < runs; run++) {
      final IpcClient client = IpcClient(
        channelFactory: ProcessEngineChannelFactory(executable: engine),
        // A heartbeat would add nothing to a measurement this short.
        heartbeatInterval: Duration.zero,
      );

      try {
        await client.start();
        samples.add(client.metrics!);
      } finally {
        // Each run must start from a genuinely cold process, so the engine is stopped rather
        // than reused.
        await client.dispose();
      }
    }

    expect(samples, hasLength(runs));

    final _Distribution total = _Distribution.of(samples.map((ColdStartMetrics m) => m.totalMs));
    final _Distribution launch = _Distribution.of(samples.map((ColdStartMetrics m) => m.launchMs));
    final _Distribution connect =
        _Distribution.of(samples.map((ColdStartMetrics m) => m.connectMs));
    final _Distribution handshake =
        _Distribution.of(samples.map((ColdStartMetrics m) => m.handshakeMs));
    final _Distribution engineSide =
        _Distribution.of(samples.map((ColdStartMetrics m) => m.engineStartupMs));

    // Printed so the completion report quotes measured numbers from this machine rather than
    // aspirational ones.
    stdout.writeln('''

Cold start over $runs runs — ${engine.path}
  phase                        p50        p95        max
  spawn to ready line   ${launch.row}
  open channel          ${connect.row}
  handshake             ${handshake.row}
  engine-side startup   ${engineSide.row}
  total (interactive)   ${total.row}
''');

    expect(
      total.max,
      lessThan(interactiveBudgetMs),
      reason: 'the slowest run took ${total.max.toStringAsFixed(1)} ms to become interactive',
    );
    expect(
      total.p95,
      lessThan(interactiveBudgetMs),
      reason: 'p95 interactive time was ${total.p95.toStringAsFixed(1)} ms',
    );
    expect(
      launch.p95,
      lessThan(engineStartBudgetMs),
      reason: 'p95 engine start was ${launch.p95.toStringAsFixed(1)} ms',
    );

    // The 5/5 IPC criterion, measured rather than claimed.
    expect(
      handshake.p95,
      lessThan(500),
      reason: 'p95 handshake was ${handshake.p95.toStringAsFixed(1)} ms',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a warm request round trip is fast enough to poll on a UI frame', () async {
    final IpcClient client = IpcClient(
      channelFactory: ProcessEngineChannelFactory(executable: EngineLocator.locate()),
      heartbeatInterval: Duration.zero,
    );

    try {
      await client.start();

      // Warm the path first; the first call after a handshake pays one-time JIT and buffer costs
      // that say nothing about steady-state latency.
      for (int i = 0; i < 20; i++) {
        await client.ping();
      }

      final List<double> samples = <double>[];
      for (int i = 0; i < 200; i++) {
        final Duration rtt = await client.ping();
        samples.add(rtt.inMicroseconds / 1000.0);
      }

      final _Distribution rtt = _Distribution.of(samples);
      stdout.writeln('\nWarm ping round trip over 200 calls\n  ${rtt.row}\n');

      // One 60 Hz frame is 16.7 ms; a request that fits inside one cannot stutter the UI.
      expect(rtt.p95, lessThan(16.7), reason: 'p95 round trip was ${rtt.p95} ms');
    } finally {
      await client.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}

class _Distribution {
  _Distribution(this.sorted);

  factory _Distribution.of(Iterable<double> values) =>
      _Distribution(values.toList(growable: false)..sort());

  final List<double> sorted;

  double get p50 => _percentile(50);
  double get p95 => _percentile(95);
  double get max => sorted.last;

  /// Nearest-rank percentile. With a dozen samples, interpolating would invent precision that
  /// is not there.
  double _percentile(int percent) {
    final int rank = ((percent / 100) * sorted.length).ceil().clamp(1, sorted.length);
    return sorted[rank - 1];
  }

  String get row => <double>[p50, p95, max]
      .map((double value) => '${value.toStringAsFixed(1)} ms'.padLeft(10))
      .join(' ');
}
