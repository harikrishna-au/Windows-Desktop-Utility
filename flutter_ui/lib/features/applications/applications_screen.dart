import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/engine_connection.dart';
import '../../core/ipc/ipc_contract.dart';
import '../../design/components/app_button.dart';
import '../../design/components/empty_state.dart';
import '../../design/components/page_frame.dart';
import '../../design/components/status_chip.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import 'package_metadata.dart';

class ApplicationsScreen extends StatefulWidget {
  const ApplicationsScreen({required this.connection, super.key});

  final EngineConnection connection;

  @override
  State<ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends State<ApplicationsScreen> {
  PackageMetadataCatalog? _catalog;
  List<_PackageItem> _items = const <_PackageItem>[];
  bool _loading = false;
  String? _error;
  String? _expandedId;
  String? _busyId;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    PackageMetadataCatalog.load().then((PackageMetadataCatalog c) {
      if (mounted) {
        setState(() => _catalog = c);
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _statusMessage = null;
    });
    try {
      final List<Map<String, Object?>> raw = await widget.connection.client.enumeratePackages();
      final PackageMetadataCatalog? catalog = _catalog;
      setState(() {
        _items = raw.map((_PackageItem.fromJson)).map((_PackageItem item) {
          final PackageMetadata? meta = catalog?.lookup(item.packageId);
          if (meta == null) {
            return item;
          }
          return item.copyWith(
            displayName: meta.displayName,
            description: meta.description.isEmpty ? item.description : meta.description,
          );
        }).toList(growable: false);
        _loading = false;
      });
    } on Object catch (e) {
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _remove(_PackageItem item) async {
    setState(() {
      _busyId = item.packageId;
      _statusMessage = 'Creating a restore point before removal…';
    });

    final StreamSubscription<EngineEvent> sub =
        widget.connection.events.listen((EngineEvent event) {
      if (event.type == EngineEventTypes.restorePointProgress ||
          event.type == EngineEventTypes.removalProgress) {
        final String? message = event.params['message'] as String?;
        if (message != null && mounted) {
          setState(() => _statusMessage = message);
        }
      }
    });

    try {
      await widget.connection.client.createRestorePoint(
        description: 'Strata — before removing ${item.displayName}',
      );
      setState(() => _statusMessage = 'Removing ${item.displayName} completely…');
      await widget.connection.client.removePackageCompletely(item.packageId);
      setState(() {
        _statusMessage = '${item.displayName} removal finished.';
        _items = _items.where((_PackageItem p) => p.packageId != item.packageId).toList();
      });
    } on Object catch (e) {
      // T5: restore failure blocks removal — the engine throws; we surface the reason.
      setState(() => _statusMessage = '$e');
    } finally {
      await sub.cancel();
      if (mounted) {
        setState(() => _busyId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty && !_loading && _error == null) {
      return PageFrame(
        title: 'Applications',
        blurb: 'Installed packages, what each one is for, and how completely it can be removed.',
        child: EmptyState(
          icon: Icons.apps_rounded,
          headline: 'No inventory yet',
          body: 'Reading the list takes a moment and needs no administrator rights. Removing a '
              'package does, and you will be asked at that point rather than now.',
          actionLabel: 'Read installed packages',
          actionIcon: Icons.refresh_rounded,
          onAction: _load,
        ),
      );
    }

    return PageFrame(
      title: 'Applications',
      blurb: 'Installed packages, what each one is for, and how completely it can be removed.',
      trailing: AppButton(
        label: _loading ? 'Reading…' : 'Refresh',
        busy: _loading,
        onPressed: _loading ? null : _load,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_statusMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Tokens.space4),
              child: Text(_statusMessage!, style: AppText.secondary),
            ),
          if (_error != null)
            Text(_error!, style: AppText.caption.copyWith(color: Tokens.danger)),
          for (final _PackageItem item in _items)
            _PackageTile(
              item: item,
              expanded: _expandedId == item.packageId,
              busy: _busyId == item.packageId,
              onToggle: () => setState(() {
                _expandedId = _expandedId == item.packageId ? null : item.packageId;
              }),
              onRemove: () => _remove(item),
            ),
        ],
      ),
    );
  }
}

class _PackageItem {
  const _PackageItem({
    required this.packageId,
    required this.displayName,
    required this.description,
    required this.installScope,
    this.publisher,
    this.version,
  });

  final String packageId;
  final String displayName;
  final String description;
  final String installScope;
  final String? publisher;
  final String? version;

  factory _PackageItem.fromJson(Map<String, Object?> json) => _PackageItem(
        packageId: json['packageId'] as String? ?? '',
        displayName: json['displayName'] as String? ?? 'Unknown',
        description: json['description'] as String? ?? '',
        installScope: json['installScope'] as String? ?? 'perUser',
        publisher: json['publisher'] as String?,
        version: json['version'] as String?,
      );

  _PackageItem copyWith({String? displayName, String? description}) => _PackageItem(
        packageId: packageId,
        displayName: displayName ?? this.displayName,
        description: description ?? this.description,
        installScope: installScope,
        publisher: publisher,
        version: version,
      );
}

class _PackageTile extends StatelessWidget {
  const _PackageTile({
    required this.item,
    required this.expanded,
    required this.busy,
    required this.onToggle,
    required this.onRemove,
  });

  final _PackageItem item;
  final bool expanded;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ChipTone tone = switch (item.installScope) {
      'both' => ChipTone.warning,
      'provisioned' => ChipTone.accent,
      _ => ChipTone.neutral,
    };
    final String scopeLabel = switch (item.installScope) {
      'both' => 'User + image',
      'provisioned' => 'Provisioned',
      _ => 'This user',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: Tokens.space3),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Tokens.surface,
          borderRadius: BorderRadius.circular(Tokens.radiusLg),
          border: Border.all(color: Tokens.line),
        ),
        child: Column(
          children: <Widget>[
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(Tokens.radiusLg),
              child: Padding(
                padding: const EdgeInsets.all(Tokens.space4),
                child: Row(
                  children: <Widget>[
                    _Glyph(letter: item.displayName.isEmpty ? '?' : item.displayName[0]),
                    const SizedBox(width: Tokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(item.displayName, style: AppText.itemTitle),
                          const SizedBox(height: 2),
                          Text(
                            item.description.isEmpty ? 'No description in the metadata file.' : item.description,
                            style: AppText.secondary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    StatusChip(scopeLabel, tone: tone),
                  ],
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Tokens.space4,
                  0,
                  Tokens.space4,
                  Tokens.space4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text('Package ID', style: AppText.overline),
                    const SizedBox(height: Tokens.space1),
                    SelectableText(item.packageId, style: AppText.code()),
                    if (item.publisher != null) ...<Widget>[
                      const SizedBox(height: Tokens.space3),
                      Text('Publisher: ${item.publisher}', style: AppText.caption),
                    ],
                    if (item.version != null)
                      Text('Version: ${item.version}', style: AppText.caption),
                    const SizedBox(height: Tokens.space4),
                    AppButton(
                      label: 'Remove completely',
                      tone: ButtonTone.danger,
                      busy: busy,
                      onPressed: busy ? null : onRemove,
                    ),
                    const SizedBox(height: Tokens.space2),
                    Text(
                      'Creates a restore point first. If that fails, removal is blocked. '
                      'Requires administrator approval when prompted.',
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph({required this.letter});

  final String letter;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Tokens.accentQuiet,
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
      ),
      alignment: Alignment.center,
      child: Text(
        letter.toUpperCase(),
        style: AppText.itemTitle.copyWith(color: Tokens.accent),
      ),
    );
  }
}
