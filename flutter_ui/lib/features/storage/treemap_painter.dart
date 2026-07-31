import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '../../design/tokens.dart';

/// One rectangle in the treemap, already laid out in 0–1 normalised space of its parent.
class TreemapTile {
  const TreemapTile({
    required this.id,
    required this.name,
    required this.bytes,
    required this.rect,
    required this.colorIndex,
    required this.isDirectory,
  });

  final String id;
  final String name;
  final int bytes;
  final Rect rect;
  final int colorIndex;
  final bool isDirectory;
}

/// Squarified treemap layout. No charting library — custom geometry only.
List<TreemapTile> layoutTreemap(List<({String id, String name, int bytes, bool isDirectory})> nodes) {
  if (nodes.isEmpty) {
    return const <TreemapTile>[];
  }

  final List<({String id, String name, int bytes, bool isDirectory})> sorted =
      List<({String id, String name, int bytes, bool isDirectory})>.of(nodes)
        ..sort((a, b) => b.bytes.compareTo(a.bytes));

  final int total = sorted.fold<int>(0, (int sum, n) => sum + math.max(n.bytes, 1));
  final List<TreemapTile> out = <TreemapTile>[];
  _squarify(
    sorted,
    total,
    const Rect.fromLTWH(0, 0, 1, 1),
    out,
  );
  return out;
}

void _squarify(
  List<({String id, String name, int bytes, bool isDirectory})> nodes,
  int total,
  Rect area,
  List<TreemapTile> out,
) {
  if (nodes.isEmpty || total <= 0 || area.width <= 0 || area.height <= 0) {
    return;
  }

  final bool wide = area.width >= area.height;
  final List<({String id, String name, int bytes, bool isDirectory})> row =
      <({String id, String name, int bytes, bool isDirectory})>[];
  int rowBytes = 0;
  double bestWorst = double.infinity;

  for (final ({String id, String name, int bytes, bool isDirectory}) node in nodes) {
    final int nextBytes = rowBytes + math.max(node.bytes, 1);
    final double nextWorst = _worst(row.length + 1, nextBytes, total, area, wide);
    if (row.isNotEmpty && nextWorst > bestWorst) {
      break;
    }
    row.add(node);
    rowBytes = nextBytes;
    bestWorst = nextWorst;
  }

  final double rowFraction = rowBytes / total;
  final Rect rowRect = wide
      ? Rect.fromLTWH(area.left, area.top, area.width * rowFraction, area.height)
      : Rect.fromLTWH(area.left, area.top, area.width, area.height * rowFraction);

  double cursor = 0;
  for (int i = 0; i < row.length; i++) {
    final item = row[i];
    final double share = math.max(item.bytes, 1) / rowBytes;
    final Rect tile = wide
        ? Rect.fromLTWH(rowRect.left, rowRect.top + cursor * rowRect.height, rowRect.width, rowRect.height * share)
        : Rect.fromLTWH(rowRect.left + cursor * rowRect.width, rowRect.top, rowRect.width * share, rowRect.height);
    cursor += share;
    out.add(TreemapTile(
      id: item.id,
      name: item.name,
      bytes: item.bytes,
      rect: tile.deflate(0.0015),
      colorIndex: i % Tokens.categoryPalette.length,
      isDirectory: item.isDirectory,
    ));
  }

  final List<({String id, String name, int bytes, bool isDirectory})> rest = nodes.sublist(row.length);
  if (rest.isEmpty) {
    return;
  }

  final int restTotal = rest.fold<int>(0, (int sum, n) => sum + math.max(n.bytes, 1));
  final Rect remaining = wide
      ? Rect.fromLTWH(area.left + rowRect.width, area.top, area.width - rowRect.width, area.height)
      : Rect.fromLTWH(area.left, area.top + rowRect.height, area.width, area.height - rowRect.height);
  _squarify(rest, restTotal, remaining, out);
}

double _worst(int count, int rowBytes, int total, Rect area, bool wide) {
  if (count == 0 || rowBytes == 0 || total == 0) {
    return double.infinity;
  }
  final double side = wide ? area.height : area.width;
  final double other = wide ? area.width : area.height;
  final double rowThickness = other * (rowBytes / total);
  if (rowThickness <= 0) {
    return double.infinity;
  }
  // Aspect ratio of the average tile in the row — lower is squarer.
  final double avgLength = side * ((rowBytes / count) / rowBytes);
  return math.max(avgLength / rowThickness, rowThickness / math.max(avgLength, 1e-9));
}

class TreemapPainter extends CustomPainter {
  TreemapPainter({required this.tiles, this.selectedId, this.hoveredId});

  final List<TreemapTile> tiles;
  final String? selectedId;
  final String? hoveredId;

  @override
  void paint(Canvas canvas, Size size) {
    for (final TreemapTile tile in tiles) {
      final Rect rect = Rect.fromLTWH(
        tile.rect.left * size.width,
        tile.rect.top * size.height,
        tile.rect.width * size.width,
        tile.rect.height * size.height,
      );
      final Color base = Tokens.categoryPalette[tile.colorIndex];
      final bool hot = tile.id == selectedId || tile.id == hoveredId;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()..color = base.withValues(alpha: hot ? 0.85 : 0.55),
      );

      if (rect.width > 56 && rect.height > 28) {
        final TextPainter label = TextPainter(
          text: TextSpan(
            text: tile.name,
            style: TextStyle(
              color: Tokens.textPrimary.withValues(alpha: 0.92),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          maxLines: 1,
          ellipsis: '…',
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: rect.width - 10);
        label.paint(canvas, Offset(rect.left + 6, rect.top + 6));
      }
    }
  }

  @override
  bool shouldRepaint(TreemapPainter oldDelegate) =>
      oldDelegate.tiles != tiles ||
      oldDelegate.selectedId != selectedId ||
      oldDelegate.hoveredId != hoveredId;
}
