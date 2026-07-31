import 'package:flutter/material.dart';

import '../core/ipc/ipc_client.dart';
import '../design/components/app_button.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'branding.dart';
import 'engine_connection.dart';

/// Decides what the window shows based on whether the engine has ever been reachable.
///
/// The distinction matters more than it looks. An engine that has never connected means the
/// application cannot do anything at all, and a full-window explanation is honest. An engine that
/// connected and then died means the user has context on screen they were in the middle of using,
/// and replacing all of it with an error screen throws away their place for no reason — so that
/// case keeps the shell and raises a banner instead. Both are required by T7; only the first is
/// usually implemented.
enum EnginePhase {
  /// Spawning, opening the channel, or negotiating. Shows the startup screen.
  starting,

  /// Reachable. Shows the product.
  ready,

  /// Reachable, but heartbeats are going unanswered. Shows the product, because the session may
  /// still recover and tearing the screen down over a missed heartbeat would be worse than the
  /// symptom — but the rail says so rather than pretending everything is fine.
  unresponsive,

  /// Never reached. Shows the failure screen, from which the only way forward is a retry.
  unavailable,

  /// Was reachable and is not any more. Shows the product, with a banner.
  lost,
}

EnginePhase phaseFor(EngineConnection connection) {
  switch (connection.state) {
    case IpcConnectionState.idle:
    case IpcConnectionState.launchingEngine:
    case IpcConnectionState.connecting:
    case IpcConnectionState.handshaking:
      return EnginePhase.starting;
    case IpcConnectionState.ready:
      return EnginePhase.ready;
    case IpcConnectionState.unresponsive:
      return EnginePhase.unresponsive;
    case IpcConnectionState.disconnected:
    case IpcConnectionState.failed:
      // A handshake that once succeeded is the evidence that the engine is installed and works,
      // which is what separates "it broke" from "it was never there".
      return connection.handshake != null ? EnginePhase.lost : EnginePhase.unavailable;
  }
}

/// The startup screen.
///
/// Cold start is budgeted under three seconds and measures well inside it, so this is usually seen
/// for a few hundred milliseconds. It is therefore deliberately quiet: the wordmark, and a thin
/// indeterminate bar. No percentage, because there is no honest percentage to give, and no spinner
/// in the middle of an otherwise empty window.
class EngineStartupScreen extends StatelessWidget {
  const EngineStartupScreen({required this.phaseLabel, super.key});

  /// What is happening right now, in the user's terms. Shown only after a delay, so a fast start
  /// does not flash text that is gone before it can be read.
  final String phaseLabel;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Tokens.canvas,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              Branding.productName,
              style: AppText.hero.copyWith(fontSize: 30, letterSpacing: -0.4),
            ),
            const SizedBox(height: Tokens.space5),
            const _IndeterminateBar(),
            const SizedBox(height: Tokens.space4),
            // Reserves the line's height whether or not there is text in it, so nothing below
            // shifts when the label appears.
            SizedBox(
              height: 18,
              child: AnimatedOpacity(
                duration: Tokens.medium,
                opacity: phaseLabel.isEmpty ? 0 : 1,
                child: Text(phaseLabel, style: AppText.caption),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A 2pt bar with a travelling highlight. Indeterminate because the work behind it — spawning a
/// process and negotiating a contract — has no measurable midpoint.
class _IndeterminateBar extends StatefulWidget {
  const _IndeterminateBar();

  @override
  State<_IndeterminateBar> createState() => _IndeterminateBarState();
}

class _IndeterminateBarState extends State<_IndeterminateBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      height: 2,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: ColoredBox(
          color: Tokens.line,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? child) {
              return Align(
                // Travels from fully off the left to fully off the right.
                alignment: Alignment(_controller.value * 4 - 2, 0),
                child: FractionallySizedBox(
                  widthFactor: 0.34,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: const LinearGradient(
                        colors: <Color>[Tokens.accentQuiet, Tokens.accent, Tokens.accentQuiet],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The screen shown when the engine could not be started at all.
///
/// Structured as: what happened, what it means, what to do. The technical detail is present but
/// folded away, because the message that helps a user and the message that helps whoever has to
/// debug it are not the same message, and picking one over the other fails somebody.
class EngineUnavailableScreen extends StatefulWidget {
  const EngineUnavailableScreen({
    required this.summary,
    required this.detail,
    required this.onRetry,
    required this.busy,
    super.key,
  });

  /// One sentence, in the user's terms.
  final String summary;

  /// The exception text, exit code, and searched paths. Shown on request.
  final String? detail;

  final VoidCallback onRetry;
  final bool busy;

  @override
  State<EngineUnavailableScreen> createState() => _EngineUnavailableScreenState();
}

class _EngineUnavailableScreenState extends State<EngineUnavailableScreen> {
  bool _detailShown = false;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Tokens.canvas,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Tokens.space7),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Tokens.dangerQuiet,
                    borderRadius: BorderRadius.circular(Tokens.radiusMd),
                  ),
                  child: const Center(
                    child: Icon(Icons.error_outline_rounded, size: 22, color: Tokens.danger),
                  ),
                ),
                const SizedBox(height: Tokens.space5),
                Text('${Branding.productName} cannot start', style: AppText.title),
                const SizedBox(height: Tokens.space3),
                Text(
                  '${Branding.productName} does its work in a separate background process, and '
                  'that process could not be started. Nothing has been changed on your computer.',
                  style: AppText.secondary,
                ),
                const SizedBox(height: Tokens.space4),
                _Callout(text: widget.summary),
                const SizedBox(height: Tokens.space5),
                Row(
                  children: <Widget>[
                    AppButton(
                      label: 'Try again',
                      icon: Icons.refresh_rounded,
                      tone: ButtonTone.primary,
                      size: ButtonSize.large,
                      busy: widget.busy,
                      onPressed: widget.onRetry,
                    ),
                    if (widget.detail != null) ...<Widget>[
                      const SizedBox(width: Tokens.space3),
                      AppButton(
                        label: _detailShown ? 'Hide details' : 'Show details',
                        tone: ButtonTone.quiet,
                        size: ButtonSize.large,
                        onPressed: () => setState(() => _detailShown = !_detailShown),
                      ),
                    ],
                  ],
                ),
                AnimatedSize(
                  duration: Tokens.medium,
                  curve: Tokens.ease,
                  alignment: Alignment.topCenter,
                  child: _detailShown && widget.detail != null
                      ? Padding(
                          padding: const EdgeInsets.only(top: Tokens.space4),
                          child: _DetailBlock(text: widget.detail!),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Callout extends StatelessWidget {
  const _Callout({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Tokens.surface,
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
        border: Border(left: BorderSide(color: Tokens.danger, width: 2)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Tokens.space4,
          vertical: Tokens.space3,
        ),
        child: Text(text, style: AppText.body.copyWith(fontSize: 13)),
      ),
    );
  }
}

class _DetailBlock extends StatelessWidget {
  const _DetailBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Tokens.chrome,
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
        border: Border.all(color: Tokens.line),
      ),
      padding: const EdgeInsets.all(Tokens.space4),
      child: SelectableText(text, style: AppText.code()),
    );
  }
}

/// The banner shown when a working engine dies underneath a session the user was already using.
///
/// It sits above the content rather than replacing it, states plainly that work in progress was
/// lost, and offers the single action that fixes it. The shell behind it stays interactive, which
/// is the "recovers to a usable state rather than hanging" half of T7.
class EngineLostBanner extends StatelessWidget {
  const EngineLostBanner({
    required this.reason,
    required this.onReconnect,
    required this.busy,
    super.key,
  });

  final String reason;
  final VoidCallback onReconnect;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Tokens.surface,
        borderRadius: BorderRadius.circular(Tokens.radiusLg),
        border: Border.all(color: Tokens.danger.withValues(alpha: 0.45)),
      ),
      padding: const EdgeInsets.fromLTRB(
        Tokens.space4,
        Tokens.space4,
        Tokens.space4,
        Tokens.space4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.warning_amber_rounded, size: 19, color: Tokens.danger),
          ),
          const SizedBox(width: Tokens.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('The background process stopped', style: AppText.itemTitle),
                const SizedBox(height: Tokens.space1),
                Text(
                  'Anything that was running has been cancelled. Nothing was left half-finished '
                  'on disk. Reconnect to carry on.',
                  style: AppText.secondary,
                ),
                const SizedBox(height: Tokens.space2),
                Text(reason, style: AppText.caption),
              ],
            ),
          ),
          const SizedBox(width: Tokens.space4),
          AppButton(
            label: 'Reconnect',
            icon: Icons.refresh_rounded,
            busy: busy,
            onPressed: onReconnect,
          ),
        ],
      ),
    );
  }
}
