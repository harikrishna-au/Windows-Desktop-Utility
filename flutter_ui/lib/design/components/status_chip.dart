import 'package:flutter/widgets.dart';

import '../tokens.dart';
import '../typography.dart';

enum ChipTone { neutral, accent, success, warning, danger }

/// A small status indicator: a dot, a word, a quiet tint.
///
/// Colour is never the only carrier of meaning — the word is always present — so the chip still
/// reads for a user who cannot distinguish the tints.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {this.tone = ChipTone.neutral, this.icon, super.key});

  final String label;
  final ChipTone tone;

  /// Replaces the dot when the status has a conventional glyph.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color ink) = switch (tone) {
      ChipTone.neutral => (Tokens.surfaceHover, Tokens.textSecondary),
      ChipTone.accent => (Tokens.accentQuiet, Tokens.accent),
      ChipTone.success => (Tokens.successQuiet, Tokens.success),
      ChipTone.warning => (Tokens.warningQuiet, Tokens.warning),
      ChipTone.danger => (Tokens.dangerQuiet, Tokens.danger),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(Tokens.radiusPill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Tokens.space2 + 2, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null)
              Icon(icon, size: 11, color: ink)
            else
              _Dot(color: ink),
            const SizedBox(width: Tokens.space1 + 1),
            Text(
              label,
              style: AppText.caption.copyWith(
                color: ink,
                fontWeight: FontWeight.w600,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
