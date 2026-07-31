import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'app_shell.dart';
import 'branding.dart';
import 'engine_connection.dart';

/// The application root.
///
/// [MaterialApp] is here for the services it provides rather than for its look: the overlay that
/// tooltips need, a text direction, a default scroll behaviour, and the shortcut and focus
/// machinery. Every visual decision comes from the design system, and no Material component
/// appears in a screen — which is why the theme below sets so little and overrides so much.
class StrataApp extends StatefulWidget {
  const StrataApp({required this.connection, super.key});

  final EngineConnection connection;

  @override
  State<StrataApp> createState() => _StrataAppState();
}

class _StrataAppState extends State<StrataApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The other half of T7's "the UI terminates, no orphaned engine remains".
  ///
  /// The engine already exits on its own when its stdin reaches EOF, so an orphan cannot outlive
  /// the UI even if this never runs — a crash, a kill, or a power loss all close the handle. This
  /// makes the ordinary case tidy rather than merely survivable: the engine is asked to stop and
  /// given a moment to finish, so it exits with code 0 instead of being reaped.
  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await widget.connection.shutdown();
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '${Branding.productName} — ${Branding.tagline}',
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: AppShell(connection: widget.connection),
      builder: (BuildContext context, Widget? child) {
        // Windows respects a system text-size preference, and honouring it without bound would
        // break a layout designed around a type scale. Clamped rather than ignored: users who
        // enlarge text need some of the effect, and the layouts are verified at the upper bound.
        final MediaQueryData media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 1.3),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }

  static ThemeData _theme() {
    final ThemeData base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: Tokens.canvas,
      canvasColor: Tokens.canvas,
      colorScheme: base.colorScheme.copyWith(
        surface: Tokens.surface,
        primary: Tokens.accent,
        error: Tokens.danger,
      ),
      textTheme: base.textTheme.apply(
        fontFamily: 'Segoe UI Variable Text',
        fontFamilyFallback: Tokens.sans,
        bodyColor: Tokens.textPrimary,
        displayColor: Tokens.textPrimary,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        padding: const EdgeInsets.symmetric(
          horizontal: Tokens.space3,
          vertical: Tokens.space2,
        ),
        decoration: BoxDecoration(
          color: Tokens.surfaceRaised,
          borderRadius: BorderRadius.circular(Tokens.radiusSm),
          border: Border.all(color: Tokens.lineStrong),
        ),
        textStyle: AppText.caption.copyWith(color: Tokens.textPrimary, fontSize: 12),
      ),
      // Windows scrollbars, not Android overscroll glow.
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll<double>(8),
        radius: const Radius.circular(4),
        thumbColor: WidgetStateProperty.resolveWith<Color>(
          (Set<WidgetState> states) => states.contains(WidgetState.hovered)
              ? Tokens.lineStrong
              : Tokens.line,
        ),
      ),
      splashFactory: NoSplash.splashFactory,
      visualDensity: VisualDensity.standard,
    );
  }
}
