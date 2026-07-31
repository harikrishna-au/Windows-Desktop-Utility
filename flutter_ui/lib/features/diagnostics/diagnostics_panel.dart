import 'package:flutter/material.dart';

import '../../app/engine_connection.dart';
import '../../core/ipc/ipc_client.dart';
import '../../core/ipc/ipc_contract.dart';
import '../../design/components/app_button.dart';
import '../../design/components/status_chip.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';

/// The developer panel: transport detail, cold-start timings, contract capabilities, live probes,
/// and the engine's log.
///
/// Deliberately not part of the product surface. This is exactly the material that would make the
/// application look like a system utility if it were on the main screen, and it is exactly what is
/// needed to diagnose a two-process application in the field — so it lives behind
/// Ctrl+Shift+D and the engine status at the foot of the navigation rail. Its visual language is
/// the product's, one register denser.
class DiagnosticsPanel extends StatelessWidget {
  const DiagnosticsPanel({required this.connection, required this.onClose, super.key});

  final EngineConnection connection;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final EngineHandshake? handshake = connection.handshake;
    final ColdStartMetrics? metrics = connection.metrics;

    // Sized by the caller, which owns the slide-in geometry.
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Tokens.chrome,
        border: Border(left: BorderSide(color: Tokens.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Header(onClose: onClose, state: connection.state),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Tokens.space5,
                Tokens.space4,
                Tokens.space5,
                Tokens.space6,
              ),
              children: <Widget>[
                      _Group(
                        label: 'Channel',
                        rows: <(String, String)>[
                          ('transport', handshake?.transport ?? '—'),
                          ('endpoint', connection.endpoint),
                          ('engine pid', connection.enginePid?.toString() ?? '—'),
                          ('elevated', handshake == null ? '—' : '${handshake.elevated}'),
                        ],
                      ),
                      _Group(
                        label: 'Contract',
                        rows: <(String, String)>[
                          ('ui expects', kContractVersion),
                          ('engine offers', handshake?.contractVersion ?? '—'),
                          (
                            'also accepts',
                            handshake == null || handshake.supportedContractVersions.isEmpty
                                ? '—'
                                : handshake.supportedContractVersions.join(', ')
                          ),
                          ('engine build', handshake?.engineVersion ?? '—'),
                          ('runtime', handshake?.runtime ?? '—'),
                        ],
                      ),
                      _Group(
                        label: 'Cold start',
                        rows: <(String, String)>[
                          ('spawn to ready line', _ms(metrics?.launchMs)),
                  ('open channel', _ms(metrics?.connectMs)),
                          ('handshake', _ms(metrics?.handshakeMs)),
                          ('engine startup', _ms(metrics?.engineStartupMs)),
                          ('total', _ms(metrics?.totalMs)),
                        ],
                      ),
                if (handshake != null && handshake.capabilities.isNotEmpty)
                  _Capabilities(capabilities: handshake.capabilities),
                _Probes(connection: connection),
                _LogTail(lines: connection.log),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _ms(double? value) => value == null ? '—' : '${value.toStringAsFixed(1)} ms';
}

class _Header extends StatelessWidget {
  const _Header({required this.onClose, required this.state});

  final VoidCallback onClose;
  final IpcConnectionState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Tokens.space5,
        Tokens.space5,
        Tokens.space3,
        Tokens.space4,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Tokens.line)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Diagnostics', style: AppText.heading),
                const SizedBox(height: Tokens.space1),
                Text('Ctrl+Shift+D to close', style: AppText.caption),
              ],
            ),
          ),
          StatusChip(state.name, tone: _toneFor(state)),
          const SizedBox(width: Tokens.space2),
          _IconButton(icon: Icons.close_rounded, tooltip: 'Close', onTap: onClose),
        ],
      ),
    );
  }
}

ChipTone _toneFor(IpcConnectionState state) => switch (state) {
      IpcConnectionState.ready => ChipTone.success,
      IpcConnectionState.launchingEngine ||
      IpcConnectionState.connecting ||
      IpcConnectionState.handshaking =>
        ChipTone.accent,
      IpcConnectionState.unresponsive => ChipTone.warning,
      IpcConnectionState.idle => ChipTone.neutral,
      IpcConnectionState.disconnected || IpcConnectionState.failed => ChipTone.danger,
    };

class _IconButton extends StatefulWidget {
  const _IconButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_IconButton> createState() => _IconButtonState();
}

class _IconButtonState extends State<_IconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? Tokens.surfaceHover : const Color(0x00000000),
              borderRadius: BorderRadius.circular(Tokens.radiusSm),
            ),
            child: Center(
              child: Icon(
                widget.icon,
                size: 17,
                color: _hovered ? Tokens.textPrimary : Tokens.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled block of name/value rows. Values are monospaced and right-aligned so a column of
/// timings can be compared at a glance, which is the entire reason this panel exists.
class _Group extends StatelessWidget {
  const _Group({required this.label, required this.rows});

  final String label;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Tokens.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(label.toUpperCase(), style: AppText.overline),
          const SizedBox(height: Tokens.space3),
          for (final (String name, String value) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: Tokens.space2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 118,
                    child: Text(name, style: AppText.caption.copyWith(fontSize: 12)),
                  ),
                  const SizedBox(width: Tokens.space3),
                  Expanded(
                    child: Text(
                      value,
                      style: AppText.code(size: 11.5, color: Tokens.textPrimary),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Capabilities extends StatelessWidget {
  const _Capabilities({required this.capabilities});

  final List<String> capabilities;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Tokens.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('CAPABILITIES', style: AppText.overline),
          const SizedBox(height: Tokens.space3),
          Wrap(
            spacing: Tokens.space2,
            runSpacing: Tokens.space2,
            children: <Widget>[
              for (final String capability in capabilities)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Tokens.surface,
                    borderRadius: BorderRadius.circular(Tokens.radiusSm),
                    border: Border.all(color: Tokens.line),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    child: Text(capability, style: AppText.code(size: 11)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The verification probes, each of which exercises one guarantee of the contract against the live
/// engine: liveness, lossless round-tripping, status, and — importantly — that a failure comes back
/// as a structured error rather than a hang or a silent success.
class _Probes extends StatelessWidget {
  const _Probes({required this.connection});

  final EngineConnection connection;

  @override
  Widget build(BuildContext context) {
    final bool live = connection.state.canSendRequests;

    return Padding(
      padding: const EdgeInsets.only(bottom: Tokens.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('PROBES', style: AppText.overline),
          const SizedBox(height: Tokens.space3),
          Wrap(
            spacing: Tokens.space2,
            runSpacing: Tokens.space2,
            children: <Widget>[
              AppButton(
                label: 'ping',
                onPressed: live && !connection.busy ? connection.probePing : null,
              ),
              AppButton(
                label: 'echo',
                onPressed: live && !connection.busy ? connection.probeEcho : null,
              ),
              AppButton(
                label: 'status',
                onPressed: live && !connection.busy ? connection.probeStatus : null,
              ),
              AppButton(
                label: 'error path',
                onPressed: live && !connection.busy ? connection.probeErrorPath : null,
              ),
            ],
          ),
          if (connection.probes.isNotEmpty) ...<Widget>[
            const SizedBox(height: Tokens.space4),
            for (final ProbeResult probe in connection.probes)
              Padding(
                padding: const EdgeInsets.only(bottom: Tokens.space3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        probe.succeeded ? Icons.check_circle_rounded : Icons.cancel_rounded,
                        size: 14,
                        color: probe.succeeded ? Tokens.success : Tokens.danger,
                      ),
                    ),
                    const SizedBox(width: Tokens.space2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  probe.label,
                                  style: AppText.code(size: 11.5, color: Tokens.textPrimary),
                                ),
                              ),
                              const SizedBox(width: Tokens.space2),
                              Text(
                                '${probe.elapsed.inMilliseconds} ms',
                                style: AppText.caption.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(probe.detail, style: AppText.caption.copyWith(fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// The tail of the engine's stderr, newest last.
class _LogTail extends StatefulWidget {
  const _LogTail({required this.lines});

  final List<String> lines;

  @override
  State<_LogTail> createState() => _LogTailState();
}

class _LogTailState extends State<_LogTail> {
  final ScrollController _controller = ScrollController();

  @override
  void didUpdateWidget(_LogTail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.lines.length != oldWidget.lines.length) {
      // After the frame, because the extent grows during layout and jumping before then lands
      // short of the bottom.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients) {
          _controller.jumpTo(_controller.position.maxScrollExtent);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('ENGINE LOG', style: AppText.overline),
        const SizedBox(height: Tokens.space3),
        Container(
          height: 200,
          decoration: BoxDecoration(
            color: Tokens.canvas,
            borderRadius: BorderRadius.circular(Tokens.radiusMd),
            border: Border.all(color: Tokens.line),
          ),
          child: widget.lines.isEmpty
              ? Center(child: Text('Nothing logged yet.', style: AppText.caption))
              : ListView.builder(
                  controller: _controller,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Tokens.space3,
                    vertical: Tokens.space2,
                  ),
                  itemCount: widget.lines.length,
                  itemBuilder: (BuildContext context, int index) {
                    final String line = widget.lines[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: Text(
                        line,
                        style: AppText.code(size: 11, color: _inkFor(line)),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Severity is read from the line rather than tracked separately, because these arrive as text
  /// on stderr and re-parsing them into a structure would be inventing information.
  static Color _inkFor(String line) {
    if (line.contains('[error]') || line.startsWith('error') || line.startsWith('fail')) {
      return Tokens.danger;
    }
    if (line.contains('[warn ]') || line.contains('[warn]')) {
      return Tokens.warning;
    }
    if (line.startsWith('ok')) {
      return Tokens.success;
    }
    if (line.contains('[debug]') || line.contains('[trace]')) {
      return Tokens.textTertiary;
    }
    return Tokens.textSecondary;
  }
}
