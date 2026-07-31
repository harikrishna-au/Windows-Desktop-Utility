import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../app/sections.dart';
import '../../design/components/app_button.dart';
import '../../design/components/page_frame.dart';
import '../../design/components/status_chip.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';

/// The landing screen.
///
/// Before a scan has run there is nothing measured to show, and inventing a figure would be worse
/// than showing none. So this is a routing surface: it says what the product does, and sends the
/// user to the section that does it. The cards carry a status chip that will become live data as
/// each deliverable lands, which is why they are laid out for a value rather than around its
/// absence.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({required this.onOpenSection, super.key});

  final ValueChanged<AppSection> onOpenSection;

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Overview',
      blurb: 'Nothing has been scanned yet. Start with a drive to see where your space has gone.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _PrimaryCard(onScan: () => onOpenSection(AppSection.storage)),
          const SizedBox(height: Tokens.space4),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final List<Widget> cards = <Widget>[
                _TaskCard(
                  icon: AppSection.applications.icon,
                  title: 'Applications',
                  body: 'Review installed packages and remove the ones you did not ask for, '
                      'including the copies Windows keeps for new user profiles.',
                  chip: const StatusChip('Not scanned', tone: ChipTone.neutral),
                  action: 'Open applications',
                  onTap: () => onOpenSection(AppSection.applications),
                ),
                _TaskCard(
                  icon: AppSection.secureDelete.icon,
                  title: 'Secure delete',
                  body: 'Overwrite files in place so consumer recovery tools cannot bring them '
                      'back. Drop files anywhere in the window to begin.',
                  chip: const StatusChip('Ready', tone: ChipTone.success),
                  action: 'Open secure delete',
                  onTap: () => onOpenSection(AppSection.secureDelete),
                ),
              ];

              // Two across when there is room for both to hold a paragraph; stacked when there is
              // not. The threshold is where the copy starts wrapping badly, not a device class.
              if (constraints.maxWidth < 720) {
                return Column(
                  children: <Widget>[
                    cards[0],
                    const SizedBox(height: Tokens.space4),
                    cards[1],
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: cards[0]),
                  const SizedBox(width: Tokens.space4),
                  Expanded(child: cards[1]),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The one call to action on the screen, given the weight to match.
class _PrimaryCard extends StatelessWidget {
  const _PrimaryCard({required this.onScan});

  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Tokens.radiusXl),
        border: Border.all(color: Tokens.lineStrong),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF1A2036), Color(0xFF14171E)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Tokens.space6),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final Widget copy = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const StatusChip('Start here', tone: ChipTone.accent),
                const SizedBox(height: Tokens.space4),
                Text('Find out what is filling your drive', style: AppText.hero),
                const SizedBox(height: Tokens.space3),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Text(
                    'A scan reads every folder on the volume and draws the result as a map you '
                    'can drill into. It runs without administrator rights and you can stop it at '
                    'any point.',
                    style: AppText.secondary,
                  ),
                ),
                const SizedBox(height: Tokens.space5),
                AppButton(
                  label: 'Choose a drive to scan',
                  icon: Icons.search_rounded,
                  tone: ButtonTone.primary,
                  size: ButtonSize.large,
                  onPressed: onScan,
                ),
              ],
            );

            if (constraints.maxWidth < 640) {
              return copy;
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(child: copy),
                const SizedBox(width: Tokens.space6),
                const _TreemapSketch(),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A still, decorative miniature of the treemap the storage section will draw.
///
/// It exists to show what the product produces before any data exists to produce it from, and it
/// is explicitly not animated: motion here would imply work is happening when none is.
class _TreemapSketch extends StatelessWidget {
  const _TreemapSketch();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 232,
      height: 168,
      child: CustomPaint(painter: _TreemapSketchPainter()),
    );
  }
}

class _TreemapSketchPainter extends CustomPainter {
  /// Fractions of the box, laid out the way a squarified treemap would place a plausible set of
  /// folder sizes. Hand-set rather than generated: this is an illustration, not a chart.
  static const List<(Rect, int, double)> _tiles = <(Rect, int, double)>[
    (Rect.fromLTWH(0.00, 0.00, 0.46, 0.62), 0, 1.00),
    (Rect.fromLTWH(0.47, 0.00, 0.29, 0.34), 1, 0.85),
    (Rect.fromLTWH(0.77, 0.00, 0.23, 0.34), 2, 0.75),
    (Rect.fromLTWH(0.47, 0.35, 0.53, 0.27), 3, 0.65),
    (Rect.fromLTWH(0.00, 0.63, 0.28, 0.37), 4, 0.60),
    (Rect.fromLTWH(0.29, 0.63, 0.20, 0.37), 5, 0.50),
    (Rect.fromLTWH(0.50, 0.63, 0.26, 0.20), 6, 0.45),
    (Rect.fromLTWH(0.50, 0.84, 0.26, 0.16), 7, 0.35),
    (Rect.fromLTWH(0.77, 0.63, 0.23, 0.37), 1, 0.30),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (Rect fraction, int hue, double alpha) in _tiles) {
      final Rect rect = Rect.fromLTWH(
        fraction.left * size.width,
        fraction.top * size.height,
        fraction.width * size.width,
        fraction.height * size.height,
      ).deflate(1.5);

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = Tokens.categoryPalette[hue].withValues(alpha: alpha * 0.55),
      );
    }
  }

  @override
  bool shouldRepaint(_TreemapSketchPainter oldDelegate) => false;
}

class _TaskCard extends StatefulWidget {
  const _TaskCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.chip,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget chip;
  final String action;
  final VoidCallback onTap;

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: Tokens.fast,
          curve: Tokens.ease,
          decoration: BoxDecoration(
            color: _hovered ? Tokens.surfaceRaised : Tokens.surface,
            borderRadius: BorderRadius.circular(Tokens.radiusLg),
            border: Border.all(color: _hovered ? Tokens.lineStrong : Tokens.line),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Tokens.space5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(widget.icon, size: 19, color: Tokens.textSecondary),
                    const SizedBox(width: Tokens.space3),
                    Expanded(child: Text(widget.title, style: AppText.heading)),
                    widget.chip,
                  ],
                ),
                const SizedBox(height: Tokens.space3),
                Text(widget.body, style: AppText.secondary),
                const SizedBox(height: Tokens.space4),
                Row(
                  children: <Widget>[
                    Text(
                      widget.action,
                      style: AppText.button.copyWith(
                        color: _hovered ? Tokens.accentHover : Tokens.accent,
                      ),
                    ),
                    const SizedBox(width: Tokens.space1),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: _hovered ? Tokens.accentHover : Tokens.accent,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
