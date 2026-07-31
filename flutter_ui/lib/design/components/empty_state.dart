import 'package:flutter/widgets.dart';

import '../tokens.dart';
import '../typography.dart';
import 'app_button.dart';

/// The state a screen is in before the user has done anything.
///
/// Deliberately a component rather than a pattern each screen reinvents. An empty state is the
/// first thing a user sees on every section of this application, and it has a job: say what this
/// screen is for, and offer the one action that fills it. A centred grey "No data" does neither.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.headline,
    required this.body,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.footnote,
    super.key,
  });

  final IconData icon;
  final String headline;

  /// One or two sentences. What this screen does, and what will happen if the action is taken.
  final String body;

  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;

  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  /// A quiet line below the actions, for a caveat that would clutter [body].
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            _Glyph(icon: icon),
            const SizedBox(height: Tokens.space5),
            Text(headline, style: AppText.heading, textAlign: TextAlign.center),
            const SizedBox(height: Tokens.space2),
            Text(body, style: AppText.secondary, textAlign: TextAlign.center),
            if (actionLabel != null || secondaryActionLabel != null) ...<Widget>[
              const SizedBox(height: Tokens.space5),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (actionLabel != null)
                    AppButton(
                      label: actionLabel!,
                      icon: actionIcon,
                      tone: ButtonTone.primary,
                      size: ButtonSize.large,
                      onPressed: onAction,
                    ),
                  if (actionLabel != null && secondaryActionLabel != null)
                    const SizedBox(width: Tokens.space3),
                  if (secondaryActionLabel != null)
                    AppButton(
                      label: secondaryActionLabel!,
                      tone: ButtonTone.quiet,
                      size: ButtonSize.large,
                      onPressed: onSecondaryAction,
                    ),
                ],
              ),
            ],
            if (footnote != null) ...<Widget>[
              const SizedBox(height: Tokens.space4),
              Text(footnote!, style: AppText.caption, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

/// A soft-edged plate behind the icon, so the glyph reads as a considered mark rather than a
/// stray piece of iconography floating in the middle of the window.
class _Glyph extends StatelessWidget {
  const _Glyph({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Tokens.radiusXl),
        border: Border.all(color: Tokens.line),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Tokens.surfaceRaised, Tokens.surface],
        ),
      ),
      child: Center(child: Icon(icon, size: 26, color: Tokens.accent)),
    );
  }
}
