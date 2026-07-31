import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// The type scale, named by role.
///
/// Every style here sets size, weight, line height, and tracking together, because those four are
/// what make a hierarchy legible and changing one without the others is what makes an interface
/// look almost right. Optical sizes above 20pt switch to Segoe UI Variable Display, and tracking
/// tightens as size grows, which is the behaviour a well-set headline needs and a plain size ramp
/// does not give you.
abstract final class AppText {
  /// Reserved for one number per screen: the figure the user came to see.
  static const TextStyle hero = TextStyle(
    fontFamily: 'Segoe UI Variable Display',
    fontFamilyFallback: Tokens.sansDisplay,
    fontSize: 40,
    height: 1.1,
    letterSpacing: -1.0,
    fontWeight: FontWeight.w600,
    color: Tokens.textPrimary,
  );

  /// Page title.
  static const TextStyle title = TextStyle(
    fontFamily: 'Segoe UI Variable Display',
    fontFamilyFallback: Tokens.sansDisplay,
    fontSize: 26,
    height: 1.25,
    letterSpacing: -0.5,
    fontWeight: FontWeight.w600,
    color: Tokens.textPrimary,
  );

  /// Section heading within a page.
  static const TextStyle heading = TextStyle(
    fontFamily: 'Segoe UI Variable Display',
    fontFamilyFallback: Tokens.sansDisplay,
    fontSize: 19,
    height: 1.3,
    letterSpacing: -0.2,
    fontWeight: FontWeight.w600,
    color: Tokens.textPrimary,
  );

  /// The name of a thing in a list: a drive, an app, a file.
  static const TextStyle itemTitle = TextStyle(
    fontFamily: 'Segoe UI Variable Text',
    fontFamilyFallback: Tokens.sans,
    fontSize: 14.5,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: Tokens.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontFamily: 'Segoe UI Variable Text',
    fontFamilyFallback: Tokens.sans,
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: Tokens.textPrimary,
  );

  /// Supporting copy: the one-line description under an item, the explanation under a heading.
  static const TextStyle secondary = TextStyle(
    fontFamily: 'Segoe UI Variable Text',
    fontFamilyFallback: Tokens.sans,
    fontSize: 13,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: Tokens.textSecondary,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: 'Segoe UI Variable Text',
    fontFamilyFallback: Tokens.sans,
    fontSize: 11.5,
    height: 1.4,
    fontWeight: FontWeight.w400,
    color: Tokens.textTertiary,
  );

  /// Small, wide, uppercase. Used for the one-word group labels in the navigation rail.
  static const TextStyle overline = TextStyle(
    fontFamily: 'Segoe UI Variable Text',
    fontFamilyFallback: Tokens.sans,
    fontSize: 10.5,
    height: 1.2,
    letterSpacing: 0.9,
    fontWeight: FontWeight.w600,
    color: Tokens.textTertiary,
  );

  static const TextStyle button = TextStyle(
    fontFamily: 'Segoe UI Variable Text',
    fontFamilyFallback: Tokens.sans,
    fontSize: 13.5,
    height: 1.2,
    fontWeight: FontWeight.w600,
  );

  /// Byte counts and durations. Tabular figures so a column of numbers lines up and a value that
  /// updates in place does not shuffle the digits beside it.
  static TextStyle numeric({double size = 13, Color color = Tokens.textPrimary}) => TextStyle(
        fontFamily: 'Segoe UI Variable Text',
        fontFamilyFallback: Tokens.sans,
        fontSize: size,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: color,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );

  /// Paths and identifiers, which must be copyable and comparable rather than pretty.
  static TextStyle code({double size = 12, Color color = Tokens.textSecondary}) => TextStyle(
        fontFamily: 'Cascadia Mono',
        fontFamilyFallback: Tokens.mono,
        fontSize: size,
        height: 1.45,
        color: color,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );
}
