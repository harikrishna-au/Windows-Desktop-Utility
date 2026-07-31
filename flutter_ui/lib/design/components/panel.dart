import 'package:flutter/widgets.dart';

import '../tokens.dart';
import '../typography.dart';

/// The one container in the system.
///
/// Elevation is carried by a one-step surface change and a hairline border rather than a shadow:
/// drop shadows on a dark background read as smudges, and a border holds its definition at 125%
/// and 150% display scaling where a 1px shadow does not.
class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.padding = const EdgeInsets.all(Tokens.space5),
    this.title,
    this.subtitle,
    this.trailing,
    this.color,
    this.borderColor,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// When given, rendered as a heading above [child] with the standard gap.
  final String? title;
  final String? subtitle;

  /// Sits opposite the title: a count, a status chip, an action.
  final Widget? trailing;

  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final bool hasHeader = title != null || trailing != null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? Tokens.surface,
        borderRadius: BorderRadius.circular(Tokens.radiusLg),
        border: Border.all(color: borderColor ?? Tokens.line),
      ),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (hasHeader) ...<Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (title != null) Text(title!, style: AppText.heading),
                        if (subtitle != null) ...<Widget>[
                          const SizedBox(height: Tokens.space1),
                          Text(subtitle!, style: AppText.secondary),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...<Widget>[
                    const SizedBox(width: Tokens.space4),
                    trailing!,
                  ],
                ],
              ),
              const SizedBox(height: Tokens.space5),
            ],
            child,
          ],
        ),
      ),
    );
  }
}
