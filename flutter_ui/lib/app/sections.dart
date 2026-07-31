import 'package:flutter/material.dart' show IconData, Icons;

/// The application's top-level sections, in navigation order.
///
/// One enum rather than a route table: this is a single-window tool with four destinations and no
/// deep linking, and a router would add indirection without buying anything back. The sections
/// map onto the deliverables — storage scanning, package inventory and removal, and secure
/// delete — with an overview in front of them.
enum AppSection {
  overview(
    label: 'Overview',
    icon: Icons.grid_view_rounded,
    title: 'Overview',
    blurb: 'Storage, applications, and cleanup in one place.',
  ),
  storage(
    label: 'Storage',
    icon: Icons.donut_large_rounded,
    title: 'Storage',
    blurb: 'See what is using space, down to individual folders.',
  ),
  applications(
    label: 'Applications',
    icon: Icons.apps_rounded,
    title: 'Applications',
    blurb: 'Installed packages, what they are, and how to remove them properly.',
  ),
  secureDelete(
    label: 'Secure delete',
    icon: Icons.shield_outlined,
    title: 'Secure delete',
    blurb: 'Overwrite files so they cannot be recovered.',
  );

  const AppSection({
    required this.label,
    required this.icon,
    required this.title,
    required this.blurb,
  });

  /// Shown in the navigation rail.
  final String label;

  final IconData icon;

  /// Shown as the page title. Separate from [label] so a long page title never has to be
  /// abbreviated to fit the rail, or vice versa.
  final String title;

  /// The one-line explanation under the page title.
  final String blurb;
}
