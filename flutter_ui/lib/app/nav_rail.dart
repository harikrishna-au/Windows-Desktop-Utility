import 'package:flutter/material.dart';

import '../design/components/status_chip.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'branding.dart';
import 'sections.dart';

/// The left-hand navigation.
///
/// Collapses to icons below [Tokens.railCollapseBelow] so a narrow window spends its width on
/// content rather than on chrome. The collapse is a width animation on the same widget rather
/// than a swap between two layouts, which keeps the selected item visually anchored while the
/// window is being dragged.
class NavRail extends StatelessWidget {
  const NavRail({
    required this.current,
    required this.onSelect,
    required this.engineLabel,
    required this.engineTone,
    required this.onEngineTap,
    this.collapsed = false,
    super.key,
  });

  final AppSection current;
  final ValueChanged<AppSection> onSelect;

  /// A short engine state, shown at the foot of the rail. Present in the product rather than
  /// hidden in a diagnostics screen because the engine is a separate process whose health the
  /// user has a legitimate interest in when something goes wrong.
  final String engineLabel;
  final ChipTone engineTone;
  final VoidCallback onEngineTap;

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Tokens.medium,
      curve: Tokens.ease,
      width: collapsed ? Tokens.railWidthCompact : Tokens.railWidth,
      decoration: const BoxDecoration(
        color: Tokens.chrome,
        border: Border(right: BorderSide(color: Tokens.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Wordmark(collapsed: collapsed),
          const SizedBox(height: Tokens.space5),
          for (final AppSection section in AppSection.values)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Tokens.space2,
                vertical: 1,
              ),
              child: _RailItem(
                section: section,
                selected: section == current,
                collapsed: collapsed,
                onTap: () => onSelect(section),
              ),
            ),
          const Spacer(),
          _EngineFooter(
            label: engineLabel,
            tone: engineTone,
            collapsed: collapsed,
            onTap: onEngineTap,
          ),
        ],
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        collapsed ? Tokens.space3 : Tokens.space5,
        Tokens.space6,
        Tokens.space4,
        Tokens.space0,
      ),
      child: Row(
        children: <Widget>[
          const _Mark(),
          if (!collapsed) ...<Widget>[
            const SizedBox(width: Tokens.space3),
            Expanded(
              child: Text(
                Branding.productName,
                style: AppText.itemTitle.copyWith(fontSize: 15.5, letterSpacing: -0.1),
                maxLines: 1,
                overflow: TextOverflow.clip,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The product mark: three stacked bars of decreasing width, which is the treemap idea reduced to
/// a glyph. Drawn rather than shipped as an asset so it stays sharp at every display scale.
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _MarkPainter()),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const List<Color> colors = <Color>[Tokens.accent, Color(0xFF56C7E6), Tokens.success];
    const List<double> widths = <double>[1.0, 0.72, 0.44];
    final double bar = size.height / 3 - 2;

    for (int i = 0; i < 3; i++) {
      final Rect rect = Rect.fromLTWH(0, i * (bar + 3), size.width * widths[i], bar);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()..color = colors[i],
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}

class _RailItem extends StatefulWidget {
  const _RailItem({
    required this.section,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final AppSection section;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color ink = widget.selected
        ? Tokens.textPrimary
        : _hovered
            ? Tokens.textPrimary
            : Tokens.textSecondary;

    Widget row = Row(
      children: <Widget>[
        SizedBox(
          width: 22,
          child: Icon(
            widget.section.icon,
            size: 18,
            color: widget.selected ? Tokens.accent : ink,
          ),
        ),
        if (!widget.collapsed) ...<Widget>[
          const SizedBox(width: Tokens.space3),
          Expanded(
            child: Text(
              widget.section.label,
              style: AppText.body.copyWith(
                fontSize: 13.5,
                color: ink,
                fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );

    if (widget.collapsed) {
      row = Tooltip(message: widget.section.label, child: row);
    }

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.section.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Tokens.fast,
            curve: Tokens.ease,
            height: 36,
            padding: EdgeInsets.symmetric(
              horizontal: widget.collapsed ? Tokens.space2 + 1 : Tokens.space3,
            ),
            decoration: BoxDecoration(
              color: widget.selected
                  ? Tokens.accentQuiet
                  : _hovered
                      ? Tokens.surfaceHover
                      : const Color(0x00000000),
              borderRadius: BorderRadius.circular(Tokens.radiusMd),
            ),
            child: row,
          ),
        ),
      ),
    );
  }
}

/// Engine state at the foot of the rail. Clicking it opens the diagnostics panel — discoverable
/// for a user who wants detail, without putting a log viewer in the product's main surface.
class _EngineFooter extends StatelessWidget {
  const _EngineFooter({
    required this.label,
    required this.tone,
    required this.collapsed,
    required this.onTap,
  });

  final String label;
  final ChipTone tone;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Widget content = collapsed
        ? Tooltip(
            message: 'Engine: $label',
            child: Icon(Icons.memory_rounded, size: 17, color: Tokens.textTertiary),
          )
        : Row(
            children: <Widget>[
              Expanded(child: StatusChip(label, tone: tone)),
              Icon(Icons.chevron_right_rounded, size: 16, color: Tokens.textTertiary),
            ],
          );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: EdgeInsets.fromLTRB(
            collapsed ? Tokens.space3 : Tokens.space4,
            Tokens.space4,
            Tokens.space3,
            Tokens.space5,
          ),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Tokens.line)),
          ),
          child: collapsed ? Center(child: content) : content,
        ),
      ),
    );
  }
}
