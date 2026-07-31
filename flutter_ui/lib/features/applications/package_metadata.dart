import 'dart:convert';

import 'package:flutter/services.dart';

/// External metadata file — descriptions are data, not conditional logic in the UI.
class PackageMetadataCatalog {
  PackageMetadataCatalog._(this._byPrefix);

  final Map<String, PackageMetadata> _byPrefix;

  static Future<PackageMetadataCatalog> load() async {
    final String raw = await rootBundle.loadString('assets/package_metadata.json');
    final Map<String, Object?> doc = jsonDecode(raw) as Map<String, Object?>;
    final List<Object?> rows = (doc['packages'] as List<Object?>?) ?? const <Object?>[];
    final Map<String, PackageMetadata> map = <String, PackageMetadata>{};
    for (final Object? row in rows) {
      if (row is! Map<String, Object?>) {
        continue;
      }
      final String prefix = row['packageIdPrefix'] as String? ?? '';
      if (prefix.isEmpty) {
        continue;
      }
      map[prefix] = PackageMetadata(
        displayName: row['displayName'] as String? ?? prefix,
        description: row['description'] as String? ?? '',
        category: row['category'] as String? ?? '',
      );
    }
    return PackageMetadataCatalog._(map);
  }

  PackageMetadata? lookup(String packageId) {
    for (final MapEntry<String, PackageMetadata> entry in _byPrefix.entries) {
      if (packageId.startsWith(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }
}

class PackageMetadata {
  const PackageMetadata({
    required this.displayName,
    required this.description,
    required this.category,
  });

  final String displayName;
  final String description;
  final String category;
}
