import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/app/app_shell.dart';
import 'package:win_utility_ui/app/engine_connection.dart';
import 'package:win_utility_ui/app/engine_gate.dart';
import 'package:win_utility_ui/core/ipc/ipc_client.dart';
import 'package:win_utility_ui/design/tokens.dart';

import '../support/fake_engine.dart';
import '../support/golden_harness.dart';

/// Renders every state of the interface to a PNG.
///
/// Run `flutter test --update-goldens test/golden` to regenerate; the images land in
/// `test/golden/goldens/`. They are committed, so a change in layout, spacing, or type shows up as
/// an image diff in review rather than being noticed after the fact — which is the only way a
/// design regression gets caught by a test suite at all.
void main() {
  const Size window = Size(1280, 820);

  setUpAll(GoldenHarness.loadFonts);

  final List<EngineConnection> opened = <EngineConnection>[];

  tearDown(() {
    for (final EngineConnection connection in opened) {
      connection.dispose();
    }
    opened.clear();
  });

  /// A connection wired to an in-memory engine, optionally failing to start. Returns the fake
  /// engine alongside it so a test can crash the engine underneath a live session.
  (EngineConnection, FakeEngineTransport) connectionFor({Object? failWith}) {
    final FakeEngineTransport engine = FakeEngineTransport();
    final EngineConnection connection = EngineConnection(
      client: IpcClient(
        channelFactory: FakeEngineChannelFactory(engine, failWith: failWith),
        heartbeatInterval: Duration.zero,
      ),
    );
    opened.add(connection);
    return (connection, engine);
  }

  /// Captures the tree already under test. Never remounts [AppShell]: remounting would reset
  /// navigation state and capture the overview for every section.
  Future<void> snapshot(WidgetTester tester, String name) async {
    if (!GoldenHarness.fontsAvailable) {
      markTestSkipped('No substitute font on this machine; skipping image capture.');
      return;
    }

    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  Future<void> mountShell(
    WidgetTester tester,
    EngineConnection connection, {
    Size size = window,
    double scaling = 1.0,
  }) async {
    GoldenHarness.resize(tester, size, scaling: scaling);
    await tester.pumpWidget(GoldenHarness.frame(AppShell(connection: connection)));
    await GoldenHarness.settle(tester);
  }

  group('product', () {
    testWidgets('overview', (WidgetTester tester) async {
      final (EngineConnection connection, _) = connectionFor();
      await connection.connect();
      await mountShell(tester, connection);
      await snapshot(tester, 'overview');
    });

    testWidgets('storage, before a scan', (WidgetTester tester) async {
      final (EngineConnection connection, _) = connectionFor();
      await connection.connect();
      await mountShell(tester, connection);
      await tester.tap(find.text('Storage'));
      await GoldenHarness.settle(tester);
      await snapshot(tester, 'storage_empty');
    });

    testWidgets('secure delete drop target', (WidgetTester tester) async {
      final (EngineConnection connection, _) = connectionFor();
      await connection.connect();
      await mountShell(tester, connection);
      await tester.tap(find.text('Secure delete'));
      await GoldenHarness.settle(tester);
      await snapshot(tester, 'secure_delete_empty');
    });

    testWidgets('applications, before an inventory', (WidgetTester tester) async {
      final (EngineConnection connection, _) = connectionFor();
      await connection.connect();
      await mountShell(tester, connection);
      await tester.tap(find.text('Applications'));
      await GoldenHarness.settle(tester);
      await snapshot(tester, 'applications_empty');
    });

    testWidgets('narrow window collapses the rail', (WidgetTester tester) async {
      final (EngineConnection connection, _) = connectionFor();
      await connection.connect();
      await mountShell(tester, connection, size: Tokens.minWindow);
      await snapshot(tester, 'overview_narrow');
    });
  });

  group('engine states', () {
    testWidgets('starting', (WidgetTester tester) async {
      GoldenHarness.resize(tester, window);
      await tester.pumpWidget(
        GoldenHarness.frame(
          const EngineStartupScreen(phaseLabel: 'Starting the background process'),
        ),
      );
      await GoldenHarness.settle(tester);
      await snapshot(tester, 'engine_starting');
    });

    testWidgets('unavailable', (WidgetTester tester) async {
      GoldenHarness.resize(tester, window);
      await tester.pumpWidget(
        GoldenHarness.frame(
          EngineUnavailableScreen(
            summary: 'The engine executable could not be found next to the application.',
            detail: 'EngineStartupException: no engine binary at\n'
                r'  C:\Program Files\Strata\engine\WinUtility.Engine.exe'
                '\nSearched 3 locations.',
            busy: false,
            onRetry: () {},
          ),
        ),
      );
      await GoldenHarness.settle(tester);
      await snapshot(tester, 'engine_unavailable');
    });

    testWidgets('lost mid-session', (WidgetTester tester) async {
      final (EngineConnection connection, FakeEngineTransport engine) = connectionFor();
      await connection.connect();
      await mountShell(tester, connection);

      // Kill the fake engine underneath a live session, which is the T7 case: the shell stays up
      // and raises a banner rather than throwing the user back to a startup screen.
      await engine.crash();
      await pumpEventQueue();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await snapshot(tester, 'engine_lost');
    });
  });

  group('diagnostics', () {
    testWidgets('panel open over the product', (WidgetTester tester) async {
      final (EngineConnection connection, _) = connectionFor();
      await connection.connect();
      await connection.probePing();
      await connection.probeEcho();
      await mountShell(tester, connection);
      await tester.tap(find.text('Running'));
      await GoldenHarness.settle(tester);
      await snapshot(tester, 'diagnostics_open');
    });
  });

  group('display scaling', () {
    // Windows' 100%, 125% and 150% arrive as a device pixel ratio. Capturing the same logical
    // layout at each proves the interface scales rather than reflowing or clipping, which is the
    // T1 requirement.
    for (final (String name, double scaling) in <(String, double)>[
      ('100', 1.0),
      ('125', 1.25),
      ('150', 1.5),
    ]) {
      testWidgets('overview at $name percent', (WidgetTester tester) async {
        final (EngineConnection connection, _) = connectionFor();
        await connection.connect();
        await mountShell(tester, connection, scaling: scaling);
        await snapshot(tester, 'scaling_$name');
      });
    }
  });
}
