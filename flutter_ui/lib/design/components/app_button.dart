import 'package:flutter/widgets.dart';

import '../tokens.dart';
import '../typography.dart';

enum ButtonTone {
  /// One per screen at most. If two things are primary, neither is.
  primary,

  /// The default: visible, bordered, not competing for attention.
  neutral,

  /// Borderless. For actions that should be available without being advertised.
  quiet,

  /// Destructive and irreversible. Never the default focus of a confirmation.
  danger,
}

enum ButtonSize { regular, large }

/// The button.
///
/// Written against [MouseRegion] and [GestureDetector] rather than Material's `ButtonStyle`
/// because the states that need designing here — hover, press, disabled, and the busy state while
/// an engine call is outstanding — are clearer to express directly than as a resolver over
/// `WidgetState`, and because Material's ink ripple is an Android idiom that looks out of place on
/// Windows.
class AppButton extends StatefulWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = ButtonTone.neutral,
    this.size = ButtonSize.regular,
    this.busy = false,
    this.expand = false,
    super.key,
  });

  final String label;

  /// Null disables the button. A disabled button with no explanation nearby is a dead end, so
  /// callers are expected to say why in adjacent copy.
  final VoidCallback? onPressed;

  final IconData? icon;
  final ButtonTone tone;
  final ButtonSize size;

  /// Shows a spinner in place of the icon and blocks input, without changing the button's width —
  /// a button that resizes when clicked moves everything beside it.
  final bool busy;

  final bool expand;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _hovered = false;
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.busy;

  @override
  Widget build(BuildContext context) {
    final _ButtonPaint paint = _paintFor(widget.tone, enabled: _enabled, hovered: _hovered, pressed: _pressed);
    final double height = widget.size == ButtonSize.large ? 44 : 34;
    final double gutter = widget.size == ButtonSize.large ? Tokens.space5 : Tokens.space4;
    final double glyph = widget.size == ButtonSize.large ? 18 : 15;

    Widget content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (widget.busy)
          _Spinner(size: glyph, color: paint.foreground)
        else if (widget.icon != null)
          Icon(widget.icon, size: glyph, color: paint.foreground),
        if (widget.busy || widget.icon != null) const SizedBox(width: Tokens.space2),
        Text(
          widget.label,
          style: AppText.button.copyWith(
            color: paint.foreground,
            fontSize: widget.size == ButtonSize.large ? 14.5 : 13.5,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    content = AnimatedContainer(
      duration: Tokens.fast,
      curve: Tokens.ease,
      height: height,
      padding: EdgeInsets.symmetric(horizontal: gutter),
      decoration: BoxDecoration(
        color: paint.background,
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
        border: Border.all(color: paint.border),
      ),
      child: Center(child: content),
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      child: MouseRegion(
        cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (TapDownDetails _) => setState(() => _pressed = true) : null,
          onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
          onTap: _enabled
              ? () {
                  setState(() => _pressed = false);
                  widget.onPressed!.call();
                }
              : null,
          child: content,
        ),
      ),
    );
  }
}

class _ButtonPaint {
  const _ButtonPaint({required this.background, required this.border, required this.foreground});

  final Color background;
  final Color border;
  final Color foreground;
}

_ButtonPaint _paintFor(
  ButtonTone tone, {
  required bool enabled,
  required bool hovered,
  required bool pressed,
}) {
  if (!enabled) {
    return const _ButtonPaint(
      background: Tokens.surfaceRaised,
      border: Tokens.line,
      foreground: Tokens.textTertiary,
    );
  }

  switch (tone) {
    case ButtonTone.primary:
      return _ButtonPaint(
        background: pressed
            ? Tokens.accent
            : hovered
                ? Tokens.accentHover
                : Tokens.accent,
        border: hovered ? Tokens.accentHover : Tokens.accent,
        foreground: const Color(0xFF0B0E16),
      );
    case ButtonTone.neutral:
      return _ButtonPaint(
        background: pressed
            ? Tokens.surface
            : hovered
                ? Tokens.surfaceHover
                : Tokens.surfaceRaised,
        border: hovered ? Tokens.lineStrong : Tokens.line,
        foreground: Tokens.textPrimary,
      );
    case ButtonTone.quiet:
      return _ButtonPaint(
        background: hovered ? Tokens.surfaceHover : const Color(0x00000000),
        border: const Color(0x00000000),
        foreground: hovered ? Tokens.textPrimary : Tokens.textSecondary,
      );
    case ButtonTone.danger:
      return _ButtonPaint(
        background: hovered ? Tokens.dangerQuiet : const Color(0x00000000),
        border: Tokens.danger.withValues(alpha: hovered ? 0.9 : 0.5),
        foreground: Tokens.danger,
      );
  }
}

/// A determinate-looking indeterminate spinner, sized to sit inside a button in place of its icon.
class _Spinner extends StatefulWidget {
  const _Spinner({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) => CustomPaint(
          painter: _SpinnerPainter(turn: _controller.value, color: widget.color),
        ),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter({required this.turn, required this.color});

  final double turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color.withValues(alpha: 0.2);
    final Paint arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = color;

    final Rect box = Offset.zero & size;
    canvas.drawArc(box.deflate(1), 0, 6.28318, false, track);
    canvas.drawArc(box.deflate(1), turn * 6.28318, 1.7, false, arc);
  }

  @override
  bool shouldRepaint(_SpinnerPainter old) => old.turn != turn || old.color != color;
}
