import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/ipc/ipc_client.dart';
import '../design/components/status_chip.dart';
import '../design/tokens.dart';
import '../features/applications/applications_screen.dart';
import '../features/diagnostics/diagnostics_panel.dart';
import '../features/overview/overview_screen.dart';
import '../features/secure_delete/secure_delete_screen.dart';
import '../features/storage/storage_screen.dart';
import 'engine_connection.dart';
import 'engine_gate.dart';
import 'nav_rail.dart';
import 'sections.dart';

/// The window's contents.
///
/// Owns three things: which section is showing, whether the diagnostics panel is open, and the
/// choice between the product and one of the engine states from [EnginePhase]. Everything else
/// belongs to a section.
class AppShell extends StatefulWidget {
  const AppShell({required this.connection, super.key});

  final EngineConnection connection;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppSection _section = AppSection.overview;
  bool _diagnosticsOpen = false;

  /// Held back briefly so a start that completes in a few hundred milliseconds — which is the
  /// normal case — never flashes a status line the user cannot finish reading.
  bool _showStartupLabel = false;
  Timer? _labelTimer;

  @override
  void initState() {
    super.initState();
    widget.connection.addListener(_onConnectionChanged);
    _labelTimer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        setState(() => _showStartupLabel = true);
      }
    });
  }

  @override
  void dispose() {
    _labelTimer?.cancel();
    widget.connection.removeListener(_onConnectionChanged);
    super.dispose();
  }

  void _onConnectionChanged() => setState(() {});

  void _toggleDiagnostics() => setState(() => _diagnosticsOpen = !_diagnosticsOpen);

  @override
  Widget build(BuildContext context) {
    final EngineConnection connection = widget.connection;
    final EnginePhase phase = phaseFor(connection);

    // Ctrl+Shift+D anywhere in the window. A shortcut rather than a menu item because this is a
    // developer surface, and the product should not advertise it — but a support engineer on a
    // user's machine needs it to be reachable without a special build.
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyD, control: true, shift: true):
            _toggleDiagnostics,
      },
      child: Focus(
        autofocus: true,
        child: ColoredBox(
          color: Tokens.canvas,
          child: switch (phase) {
            EnginePhase.starting => EngineStartupScreen(
                phaseLabel: _showStartupLabel ? _startupLabel(connection.state) : '',
              ),
            EnginePhase.unavailable => EngineUnavailableScreen(
                summary: connection.statusDetail ??
                    connection.lastErrorMessage ??
                    'The background process could not be started.',
                detail: connection.log.isEmpty ? null : connection.log.join('\n'),
                busy: connection.busy,
                onRetry: () => unawaited(connection.connect()),
              ),
            EnginePhase.ready || EnginePhase.unresponsive || EnginePhase.lost => _Product(
                connection: connection,
                section: _section,
                phase: phase,
                diagnosticsOpen: _diagnosticsOpen,
                onSelect: (AppSection section) => setState(() => _section = section),
                onToggleDiagnostics: _toggleDiagnostics,
              ),
          },
        ),
      ),
    );
  }

  static String _startupLabel(IpcConnectionState state) => switch (state) {
        IpcConnectionState.idle => 'Preparing',
        IpcConnectionState.launchingEngine => 'Starting the background process',
        IpcConnectionState.connecting => 'Opening the channel',
        IpcConnectionState.handshaking => 'Agreeing on the message contract',
        _ => '',
      };
}

class _Product extends StatelessWidget {
  const _Product({
    required this.connection,
    required this.section,
    required this.phase,
    required this.diagnosticsOpen,
    required this.onSelect,
    required this.onToggleDiagnostics,
  });

  final EngineConnection connection;
  final AppSection section;
  final EnginePhase phase;
  final bool diagnosticsOpen;
  final ValueChanged<AppSection> onSelect;
  final VoidCallback onToggleDiagnostics;

  @override
  Widget build(BuildContext context) {
    final bool lost = phase == EnginePhase.lost;
    final bool unresponsive = phase == EnginePhase.unresponsive;

    // Everything below runs against the engine, so while it is gone the actions are withheld
    // rather than offered and then failed. That is what makes the banner honest.
    final Widget page = switch (section) {
      AppSection.overview => OverviewScreen(onOpenSection: onSelect),
      AppSection.storage => StorageScreen(connection: connection),
      AppSection.applications => ApplicationsScreen(connection: connection),
      AppSection.secureDelete => SecureDeleteScreen(connection: connection),
    };

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            NavRail(
              current: section,
              onSelect: onSelect,
              collapsed: constraints.maxWidth < Tokens.railCollapseBelow,
              engineLabel: lost
                  ? 'Stopped'
                  : unresponsive
                      ? 'Not responding'
                      : 'Running',
              engineTone: lost
                  ? ChipTone.danger
                  : unresponsive
                      ? ChipTone.warning
                      : ChipTone.success,
              onEngineTap: onToggleDiagnostics,
            ),
            Expanded(
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (lost)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              Tokens.space5,
                              Tokens.space5,
                              Tokens.space5,
                              Tokens.space0,
                            ),
                            child: EngineLostBanner(
                              reason: connection.statusDetail ??
                                  connection.lastErrorMessage ??
                                  'The process exited.',
                              busy: connection.busy,
                              onReconnect: () => unawaited(connection.reconnect()),
                            ),
                          ),
                        Expanded(child: page),
                      ],
                    ),
                  ),
                  // Slides in over the content instead of squeezing it: the panel is transient,
                  // and reflowing the page underneath every time it opens would be disruptive for
                  // no benefit.
                  _SlideOverPanel(
                    open: diagnosticsOpen,
                    width: math.min(460, constraints.maxWidth - Tokens.railWidthCompact),
                    child: DiagnosticsPanel(
                      connection: connection,
                      onClose: onToggleDiagnostics,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Slides [child] in from the right edge and out again.
///
/// The panel stays mounted while closed so the exit animation can play — a panel that vanishes on
/// close is jarring in a way that is hard to name and easy to feel — but it is taken out of hit
/// testing and out of the semantics tree, so neither the pointer nor a screen reader can reach a
/// panel that is off screen.
class _SlideOverPanel extends StatelessWidget {
  const _SlideOverPanel({required this.open, required this.width, required this.child});

  final bool open;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      bottom: 0,
      right: 0,
      width: math.max(width, 280),
      child: AnimatedSlide(
        duration: Tokens.medium,
        curve: Tokens.ease,
        offset: open ? Offset.zero : const Offset(1, 0),
        child: IgnorePointer(
          ignoring: !open,
          child: ExcludeSemantics(excluding: !open, child: child),
        ),
      ),
    );
  }
}
