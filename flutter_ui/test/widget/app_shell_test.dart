import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/app/app_shell.dart';
import 'package:win_utility_ui/app/engine_connection.dart';
import 'package:win_utility_ui/core/ipc/ipc_client.dart';
import 'package:win_utility_ui/design/components/empty_state.dart';

import '../support/fake_engine.dart';
import '../support/golden_harness.dart';

void main() {
  testWidgets('empty state renders headline and action', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      GoldenHarness.frame(
        EmptyState(
          icon: Icons.apps_rounded,
          headline: 'No inventory yet',
          body: 'Reading the list takes a moment.',
          actionLabel: 'Read installed packages',
          onAction: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('No inventory yet'), findsOneWidget);
    expect(find.text('Read installed packages'), findsOneWidget);
  });

  testWidgets('shell shows overview when connected', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final EngineConnection connection = EngineConnection(
      client: IpcClient(
        channelFactory: FakeEngineChannelFactory(FakeEngineTransport()),
        heartbeatInterval: Duration.zero,
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      connection.dispose();
    });

    await connection.connect();
    await tester.pumpWidget(GoldenHarness.frame(AppShell(connection: connection)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.text('Overview'), findsWidgets);
    expect(find.text('Choose a drive to scan'), findsOneWidget);
  });
}
