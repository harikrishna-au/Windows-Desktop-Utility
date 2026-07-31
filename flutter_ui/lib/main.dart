import 'dart:async';
import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/engine_connection.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final EngineConnection connection = EngineConnection();

  // Started before the first frame is requested but not awaited, so the window appears immediately
  // and shows its startup state rather than leaving a blank rectangle on screen while a process
  // spawns. Cold start is measured from process launch, and a UI that waits before painting spends
  // its budget on nothing the user can see.
  unawaited(connection.connect());

  runApp(StrataApp(connection: connection));
}
