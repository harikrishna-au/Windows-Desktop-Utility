import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/design/tokens.dart';
import 'package:win_utility_ui/design/typography.dart';

/// Renders the interface to PNG files so the design can be reviewed without a Windows machine.
///
/// This exists because of a practical problem: the target is Windows, the work happens elsewhere,
/// and "the interface is the primary evaluation criterion" is not something to take on trust from a
/// widget test that only asserts a string is present. Rendering real pixels with real fonts catches
/// what assertions do not — a heading that is one step too small, a gap that breaks the rhythm, a
/// panel whose border disappears at 150% scaling.
///
/// Two things have to be true for the output to be worth looking at:
///
/// 1. Real fonts. `flutter test` ships a placeholder font that draws every glyph as a black box,
///    which makes typography impossible to judge. [loadFonts] registers the closest available
///    grotesque under the family names the design system asks for.
/// 2. Real device pixel ratios. Windows display scaling arrives as a device pixel ratio, so
///    capturing at 1.0, 1.25 and 1.5 is what verifies the T1 scaling requirement rather than
///    assuming Flutter handles it.
abstract final class GoldenHarness {
  /// Substitutes for the Windows families, in preference order. Segoe UI Variable is not
  /// redistributable and is not present off Windows, so a neutral grotesque of similar proportion
  /// stands in: the goal is to judge hierarchy, rhythm, and fit, all of which transfer.
  static const Map<String, List<String>> _substitutes = <String, List<String>>{
    'Segoe UI Variable Display': <String>[
      '/System/Library/Fonts/SFNS.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/System/Library/Fonts/Supplemental/Arial.ttf',
    ],
    'Segoe UI Variable Text': <String>[
      '/System/Library/Fonts/SFNS.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/System/Library/Fonts/Supplemental/Arial.ttf',
    ],
    'Cascadia Mono': <String>[
      '/System/Library/Fonts/SFNSMono.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
      '/System/Library/Fonts/Supplemental/Andale Mono.ttf',
    ],
  };

  static bool _loaded = false;

  /// True when a real font was found. Golden capture is skipped rather than failed when it was
  /// not, so the suite still passes on a machine with no usable system fonts — a golden of boxes
  /// would be worse than no golden.
  static bool get fontsAvailable => _substitutes['Segoe UI Variable Text']!.any(_exists);

  static bool _exists(String path) => File(path).existsSync();

  /// Registers the icon font from the asset bundle and the substitute text fonts.
  static Future<void> loadFonts() async {
    if (_loaded) {
      return;
    }
    _loaded = true;

    // Material's icon font lives in the app's font manifest and is not loaded by the test binding
    // by default, which is why icons show as empty rectangles in ordinary widget tests.
    try {
      final String manifest = await rootBundle.loadString('FontManifest.json');
      for (final Object? entry in jsonDecode(manifest) as List<Object?>) {
        final Map<String, Object?> font = entry! as Map<String, Object?>;
        final String family = font['family']! as String;
        final FontLoader loader = FontLoader(family);
        for (final Object? asset in font['fonts']! as List<Object?>) {
          final String path = (asset! as Map<String, Object?>)['asset']! as String;
          loader.addFont(rootBundle.load(path));
        }
        await loader.load();
      }
    } on FlutterError {
      // No manifest in this test run; icons will be missing but text still renders.
    }

    for (final MapEntry<String, List<String>> entry in _substitutes.entries) {
      final String path = entry.value.firstWhere(_exists, orElse: () => '');
      if (path.isEmpty) {
        continue;
      }

      final FontLoader loader = FontLoader(entry.key);
      loader.addFont(
        File(path).readAsBytes().then((List<int> bytes) => ByteData.view(
              Uint8List.fromList(bytes).buffer,
            )),
      );
      await loader.load();
    }
  }

  /// Advances a fixed number of frames instead of waiting for the tree to go quiet.
  ///
  /// `pumpAndSettle` cannot be used on these screens: the startup bar and the button spinner
  /// repeat indefinitely, which is correct behaviour for an indeterminate wait and means there is
  /// no settled state to wait for. Pumping a set number of frames also makes the captures
  /// deterministic, so a looping animation lands on the same phase every run rather than producing
  /// a spurious image diff.
  static Future<void> settle(WidgetTester tester) async {
    // Bounded pumps only — never pumpAndSettle. Indeterminate animations never quiesce.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 200));
  }

  /// Sizes the test window in logical pixels at the given [scaling], where 1.25 is Windows' 125%.
  static void resize(WidgetTester tester, Size logicalSize, {double scaling = 1.0}) {
    tester.view
      ..devicePixelRatio = scaling
      ..physicalSize = logicalSize * scaling;
    addTearDown(tester.view.reset);
  }

  /// Wraps [child] in the minimum needed to render a screen in isolation: the app theme, a
  /// directionality, and an overlay for tooltips.
  static Widget frame(Widget child) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: Tokens.canvas,
        canvasColor: Tokens.canvas,
        textTheme: ThemeData.dark().textTheme.apply(
              fontFamily: 'Segoe UI Variable Text',
              bodyColor: Tokens.textPrimary,
              displayColor: Tokens.textPrimary,
            ),
        tooltipTheme: TooltipThemeData(textStyle: AppText.caption),
        splashFactory: NoSplash.splashFactory,
      ),
      home: ColoredBox(color: Tokens.canvas, child: child),
    );
  }
}
