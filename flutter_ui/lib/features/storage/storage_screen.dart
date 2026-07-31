import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../app/engine_connection.dart';
import '../../design/components/app_button.dart';
import '../../design/components/empty_state.dart';
import '../../design/components/page_frame.dart';
import '../../design/components/status_chip.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import 'storage_controller.dart';
import 'treemap_painter.dart';

class StorageScreen extends StatefulWidget {
  const StorageScreen({required this.connection, super.key});

  final EngineConnection connection;

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  late final StorageController _controller = StorageController(widget.connection);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChange);
    _controller.loadVolumes();
  }

  void _onChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onChange);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final StorageController c = _controller;

    if (c.phase == StoragePhase.idle && c.volumes.isEmpty && c.error == null) {
      return PageFrame(
        title: 'Storage',
        blurb: 'Scan a volume to see what is using space, folder by folder.',
        child: EmptyState(
          icon: Icons.donut_large_rounded,
          headline: 'Looking for volumes',
          body: 'Reading the drives this computer can see.',
        ),
      );
    }

    if (c.phase == StoragePhase.idle || c.phase == StoragePhase.loadingVolumes) {
      return PageFrame(
        title: 'Storage',
        blurb: 'Scan a volume to see what is using space, folder by folder.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Volumes', style: AppText.heading),
            const SizedBox(height: Tokens.space4),
            for (final VolumeInfo volume in c.volumes)
              Padding(
                padding: const EdgeInsets.only(bottom: Tokens.space3),
                child: _VolumeRow(
                  volume: volume,
                  onScan: () => c.startScan(volume),
                ),
              ),
            if (c.volumes.isEmpty)
              EmptyState(
                icon: Icons.storage_rounded,
                headline: 'No volumes found',
                body: 'The engine could not list any ready drives.',
                actionLabel: 'Try again',
                onAction: c.loadVolumes,
              ),
          ],
        ),
      );
    }

    return PageFrame(
      title: 'Storage',
      blurb: c.phase == StoragePhase.scanning
          ? 'Scan in progress — the map fills in as folders are read.'
          : 'Drill into folders. The engine holds the full tree; this view asks for one level at a time.',
      scrollable: false,
      trailing: c.phase == StoragePhase.scanning
          ? AppButton(label: 'Cancel scan', tone: ButtonTone.danger, onPressed: c.cancel)
          : AppButton(label: 'New scan', onPressed: c.loadVolumes),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (c.phase == StoragePhase.scanning)
            Padding(
              padding: const EdgeInsets.only(bottom: Tokens.space4),
              child: StatusChip(
                '${c.nodesIndexed} items · ${_formatBytes(c.allocatedBytes)}'
                '${c.currentPath != null ? ' · ${c.currentPath}' : ''}',
                tone: ChipTone.accent,
              ),
            ),
          if (c.breadcrumbNames.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Tokens.space3),
              child: Wrap(
                spacing: Tokens.space2,
                children: <Widget>[
                  for (int i = 0; i < c.breadcrumbNames.length; i++)
                    GestureDetector(
                      onTap: () => c.goToBreadcrumb(i),
                      child: Text(
                        i == c.breadcrumbNames.length - 1
                            ? c.breadcrumbNames[i]
                            : '${c.breadcrumbNames[i]} /',
                        style: AppText.secondary.copyWith(
                          color: i == c.breadcrumbNames.length - 1
                              ? Tokens.textPrimary
                              : Tokens.accent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: c.children.isEmpty
                ? Center(
                    child: Text(
                      c.phase == StoragePhase.scanning
                          ? 'Waiting for the first folders…'
                          : 'This folder has no children to show.',
                      style: AppText.secondary,
                    ),
                  )
                : _TreemapView(
                    children: c.children,
                    onOpen: c.drillInto,
                  ),
          ),
          if (c.error != null)
            Padding(
              padding: const EdgeInsets.only(top: Tokens.space3),
              child: Text(c.error!, style: AppText.caption.copyWith(color: Tokens.danger)),
            ),
        ],
      ),
    );
  }
}

class _VolumeRow extends StatefulWidget {
  const _VolumeRow({required this.volume, required this.onScan});

  final VolumeInfo volume;
  final VoidCallback onScan;

  @override
  State<_VolumeRow> createState() => _VolumeRowState();
}

class _VolumeRowState extends State<_VolumeRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final VolumeInfo v = widget.volume;
    final double used = v.totalBytes == 0 ? 0 : 1 - (v.freeBytes / v.totalBytes);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: Tokens.fast,
        padding: const EdgeInsets.all(Tokens.space4),
        decoration: BoxDecoration(
          color: _hovered ? Tokens.surfaceRaised : Tokens.surface,
          borderRadius: BorderRadius.circular(Tokens.radiusLg),
          border: Border.all(color: _hovered ? Tokens.lineStrong : Tokens.line),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(v.label, style: AppText.itemTitle),
                  const SizedBox(height: 2),
                  Text(
                    '${v.path} · ${_formatBytes(v.totalBytes - v.freeBytes)} used of ${_formatBytes(v.totalBytes)}',
                    style: AppText.caption,
                  ),
                  const SizedBox(height: Tokens.space2),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: used.clamp(0, 1),
                      minHeight: 4,
                      backgroundColor: Tokens.line,
                      color: Tokens.accent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Tokens.space4),
            AppButton(label: 'Scan', tone: ButtonTone.primary, onPressed: widget.onScan),
          ],
        ),
      ),
    );
  }
}

class _TreemapView extends StatefulWidget {
  const _TreemapView({required this.children, required this.onOpen});

  final List<ScanChild> children;
  final ValueChanged<ScanChild> onOpen;

  @override
  State<_TreemapView> createState() => _TreemapViewState();
}

class _TreemapViewState extends State<_TreemapView> {
  String? _hoveredId;

  @override
  Widget build(BuildContext context) {
    final List<TreemapTile> tiles = layoutTreemap(
      widget.children
          .map(
            (ScanChild c) => (
              id: c.id,
              name: c.name,
              bytes: c.allocatedBytes <= 0 ? 1 : c.allocatedBytes,
              isDirectory: c.isDirectory,
            ),
          )
          .toList(),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(Tokens.radiusLg),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Tokens.surface,
          border: Border.all(color: Tokens.line),
          borderRadius: BorderRadius.circular(Tokens.radiusLg),
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return MouseRegion(
              onHover: (PointerHoverEvent e) {
                final String? id = _hit(tiles, constraints.biggest, e.localPosition);
                if (id != _hoveredId) {
                  setState(() => _hoveredId = id);
                }
              },
              onExit: (_) => setState(() => _hoveredId = null),
              child: GestureDetector(
                onTapUp: (TapUpDetails d) {
                  final String? id = _hit(tiles, constraints.biggest, d.localPosition);
                  if (id == null) {
                    return;
                  }
                  final ScanChild child = widget.children.firstWhere((ScanChild c) => c.id == id);
                  widget.onOpen(child);
                },
                child: CustomPaint(
                  painter: TreemapPainter(tiles: tiles, hoveredId: _hoveredId),
                  size: constraints.biggest,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  String? _hit(List<TreemapTile> tiles, Size size, Offset local) {
    final Offset n = Offset(local.dx / size.width, local.dy / size.height);
    for (final TreemapTile tile in tiles) {
      if (tile.rect.contains(n)) {
        return tile.id;
      }
    }
    return null;
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
