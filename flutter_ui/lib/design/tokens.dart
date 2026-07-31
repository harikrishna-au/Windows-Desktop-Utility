import 'package:flutter/widgets.dart';

/// The design system's primitives. Nothing in the UI declares a colour, a gap, a radius, or a
/// duration of its own; it names one from here.
///
/// The point is not tidiness. Consistent spacing and a restrained palette are the difference
/// between an interface that reads as a designed product and one that reads as a system utility,
/// and neither survives being eyeballed at each call site.
abstract final class Tokens {
  // -----------------------------------------------------------------------------------------
  // Space — a 4pt base with a deliberately sparse scale.
  //
  // Sparse because a scale with a value for every occasion is the same as having no scale: the
  // gaps stop being comparable and the rhythm disappears.
  // -----------------------------------------------------------------------------------------
  static const double space0 = 0;
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 24;
  static const double space6 = 32;
  static const double space7 = 48;
  static const double space8 = 64;

  // -----------------------------------------------------------------------------------------
  // Radius
  // -----------------------------------------------------------------------------------------
  static const double radiusSm = 6;
  static const double radiusMd = 10;
  static const double radiusLg = 14;
  static const double radiusXl = 20;
  static const double radiusPill = 999;

  // -----------------------------------------------------------------------------------------
  // Colour
  //
  // A single cool-neutral ramp plus one accent hue, and semantic colours used only for meaning.
  // Storage categories get their own palette in [categoryPalette], kept separate so that data
  // colour can never be confused with state colour.
  // -----------------------------------------------------------------------------------------

  /// Window background. Not pure black: pure black flattens elevation and makes the accent
  /// look neon rather than considered.
  static const Color canvas = Color(0xFF0C0E13);

  /// The navigation rail, one step darker than the content area so the content reads as the
  /// foreground surface rather than the chrome.
  static const Color chrome = Color(0xFF090B0F);

  static const Color surface = Color(0xFF14171E);
  static const Color surfaceRaised = Color(0xFF1B1F28);
  static const Color surfaceHover = Color(0xFF20242E);

  static const Color line = Color(0xFF242932);
  static const Color lineStrong = Color(0xFF2F3541);

  static const Color textPrimary = Color(0xFFF2F4F8);
  static const Color textSecondary = Color(0xFF9BA4B4);
  static const Color textTertiary = Color(0xFF6B7484);

  static const Color accent = Color(0xFF6E8BFF);
  static const Color accentHover = Color(0xFF8AA1FF);
  static const Color accentQuiet = Color(0x1F6E8BFF);

  static const Color success = Color(0xFF3DD68C);
  static const Color successQuiet = Color(0x1F3DD68C);
  static const Color warning = Color(0xFFF5C452);
  static const Color warningQuiet = Color(0x1FF5C452);
  static const Color danger = Color(0xFFFF6B6B);
  static const Color dangerQuiet = Color(0x1FFF6B6B);

  /// Hues for storage categories, chosen to stay distinguishable when a treemap shrinks a
  /// rectangle to a few pixels, and to avoid colliding with the semantic colours above.
  static const List<Color> categoryPalette = <Color>[
    Color(0xFF6E8BFF),
    Color(0xFF56C7E6),
    Color(0xFF3DD68C),
    Color(0xFFC3D64A),
    Color(0xFFF5C452),
    Color(0xFFF59264),
    Color(0xFFE86A9A),
    Color(0xFFA97BF0),
  ];

  // -----------------------------------------------------------------------------------------
  // Type
  //
  // Segoe UI Variable is the Windows 11 system family and the right default on the target
  // platform; the fallbacks matter only for developing off Windows. Sizes are named by role
  // rather than by size, so a heading cannot quietly become body text.
  // -----------------------------------------------------------------------------------------
  static const List<String> sans = <String>[
    'Segoe UI Variable Text',
    'Segoe UI Variable',
    'Segoe UI',
    'Inter',
    'Helvetica Neue',
  ];

  /// Segoe UI Variable's display optical size, for anything 20pt and up.
  static const List<String> sansDisplay = <String>[
    'Segoe UI Variable Display',
    'Segoe UI Variable',
    'Segoe UI',
    'Inter',
    'Helvetica Neue',
  ];

  /// For byte counts, paths, and identifiers, where a proportional font makes values impossible
  /// to compare down a column.
  static const List<String> mono = <String>[
    'Cascadia Mono',
    'Consolas',
    'SF Mono',
    'Menlo',
    'monospace',
  ];

  // -----------------------------------------------------------------------------------------
  // Motion
  //
  // Three durations. Anything that needs a fourth is probably animating something it shouldn't.
  // -----------------------------------------------------------------------------------------

  /// Hover and press feedback. Fast enough to feel like a property of the control.
  static const Duration fast = Duration(milliseconds: 120);

  /// State changes the user should notice: a panel appearing, a value settling.
  static const Duration medium = Duration(milliseconds: 220);

  /// Reserved for a change of context, such as switching section.
  static const Duration slow = Duration(milliseconds: 340);

  static const Curve ease = Curves.easeOutCubic;
  static const Curve emphasised = Curves.easeOutQuint;

  // -----------------------------------------------------------------------------------------
  // Layout
  // -----------------------------------------------------------------------------------------

  /// Minimum window the layout is designed to hold. Below this the content area cannot show a
  /// treemap and a detail panel side by side, so the window refuses to go smaller rather than
  /// degrading into something unusable.
  static const Size minWindow = Size(960, 640);

  static const Size defaultWindow = Size(1280, 820);

  /// Navigation rail width, and the narrower form used when the window is short on room.
  static const double railWidth = 232;
  static const double railWidthCompact = 68;

  /// The window width below which the rail collapses to icons.
  static const double railCollapseBelow = 1100;

  /// Content is centred and capped: full-width text at 1600pt is unreadable regardless of how
  /// well it is set.
  static const double contentMaxWidth = 1120;
}
