import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/core/ipc/ipc_client.dart';
import 'package:win_utility_ui/core/ipc/ipc_contract.dart';

import '../support/fake_engine.dart';

void main() {
  test('engine death mid-request fails pending work and reports disconnect', () async {
    final FakeEngineTransport engine = FakeEngineTransport()..blackholeMethod = EngineMethods.ping;

    final IpcClient client = IpcClient(
      channelFactory: FakeEngineChannelFactory(engine),
      heartbeatInterval: Duration.zero,
      requestTimeout: const Duration(seconds: 5),
    );

    await client.start();
    final Future<Duration> pending = client.ping(timeout: const Duration(seconds: 5));
    await engine.crash();

    await expectLater(pending, throwsA(isA<EngineDisconnectedException>()));
    expect(client.state, IpcConnectionState.disconnected);
    await client.dispose();
  });
}
