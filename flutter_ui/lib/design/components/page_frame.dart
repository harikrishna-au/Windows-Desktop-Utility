import 'package:flutter/widgets.dart';

import '../tokens.dart';
import '../typography.dart';

/// The content area of a page: a heading block, then the page's body.
///
/// Every section uses this, which is what makes the title, the supporting line, and the first row
/// of content land on the same baselines as you move between sections. Getting that consistency
/// from a shared frame rather than from four screens that each happen to use the same padding is
/// the difference between a product and a set of screens.
class PageFrame extends StatelessWidget {
  const PageFrame({
    required this.title,
    required this.blurb,
    required this.child,
    this.trailing,
    this.scrollable = true,
    super.key,
  });

  final String title;
  final String blurb;

  /// Actions belonging to the page as a whole, opposite the title.
  final Widget? trailing;

  final Widget child;

  /// False when the child manages its own scrolling or must fill the height, as a treemap does.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final Widget header = Padding(
      padding: const EdgeInsets.only(bottom: Tokens.space6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: AppText.title),
                const SizedBox(height: Tokens.space2),
                Text(blurb, style: AppText.secondary),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: Tokens.space5),
            Padding(padding: const EdgeInsets.only(top: Tokens.space1), child: trailing!),
          ],
        ],
      ),
    );

    final Widget body = scrollable
        ? SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Tokens.space7,
              Tokens.space7,
              Tokens.space7,
              Tokens.space7,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[header, child],
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              Tokens.space7,
              Tokens.space7,
              Tokens.space7,
              Tokens.space7,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[header, Expanded(child: child)],
            ),
          );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Tokens.contentMaxWidth + Tokens.space7 * 2),
        child: body,
      ),
    );
  }
}
