import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../app/engine_connection.dart';
import '../../design/components/app_button.dart';
import '../../design/components/page_frame.dart';
import '../../design/components/status_chip.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';

/// Secure delete with an explicit confirmation step. No single-action path reaches execution.
class SecureDeleteScreen extends StatefulWidget {
  const SecureDeleteScreen({required this.connection, this.dragActive = false, super.key});

  final EngineConnection connection;
  final bool dragActive;

  @override
  State<SecureDeleteScreen> createState() => _SecureDeleteScreenState();
}

class _SecureDeleteScreenState extends State<SecureDeleteScreen> {
  final TextEditingController _pathController = TextEditingController();
  final List<String> _paths = <String>[];
  List<_Prepared> _prepared = const <_Prepared>[];
  bool _confirming = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  void _addPath() {
    final String path = _pathController.text.trim();
    if (path.isEmpty || _paths.contains(path)) {
      return;
    }
    setState(() {
      _paths.add(path);
      _pathController.clear();
      _prepared = const <_Prepared>[];
      _confirming = false;
      _message = null;
    });
  }

  Future<void> _prepare() async {
    if (_paths.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final Map<String, Object?> result = await widget.connection.client.prepareDelete(_paths);
      final List<Object?> files = (result['files'] as List<Object?>?) ?? const <Object?>[];
      setState(() {
        _prepared = files.whereType<Map<String, Object?>>().map(_Prepared.fromJson).toList();
        _confirming = true;
        _busy = false;
      });
    } on Object catch (e) {
      setState(() {
        _busy = false;
        _message = '$e';
      });
    }
  }

  Future<void> _execute() async {
    final List<String> ready =
        _prepared.where((_Prepared p) => p.accessible).map((_Prepared p) => p.path).toList();
    if (ready.isEmpty) {
      setState(() => _message = 'Nothing accessible to overwrite.');
      return;
    }
    setState(() {
      _busy = true;
      _message = 'Overwriting…';
    });
    try {
      final Map<String, Object?> result = await widget.connection.client.executeSecureDelete(ready);
      final int succeeded = (result['succeeded'] as num?)?.toInt() ?? 0;
      final int failed = (result['failed'] as num?)?.toInt() ?? 0;
      setState(() {
        _busy = false;
        _confirming = false;
        _paths.clear();
        _prepared = const <_Prepared>[];
        _message = 'Done. $succeeded deleted, $failed failed.';
      });
    } on Object catch (e) {
      setState(() {
        _busy = false;
        _message = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Secure delete',
      blurb: 'Overwrite files in place so they cannot be recovered afterwards.',
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 220,
            child: _DropTarget(active: widget.dragActive),
          ),
          const SizedBox(height: Tokens.space5),
          Text('Add a file path', style: AppText.heading),
          const SizedBox(height: Tokens.space2),
          Text(
            'Drag-and-drop is the intended path on Windows. Here you can also paste an absolute path. '
            'Nothing is deleted until you confirm.',
            style: AppText.secondary,
          ),
          const SizedBox(height: Tokens.space3),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _pathController,
                  style: AppText.code(color: Tokens.textPrimary),
                  decoration: InputDecoration(
                    hintText: r'C:\Users\…\file.txt',
                    hintStyle: AppText.code(),
                    filled: true,
                    fillColor: Tokens.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Tokens.radiusMd),
                      borderSide: const BorderSide(color: Tokens.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Tokens.radiusMd),
                      borderSide: const BorderSide(color: Tokens.line),
                    ),
                  ),
                  onSubmitted: (_) => _addPath(),
                ),
              ),
              const SizedBox(width: Tokens.space3),
              AppButton(label: 'Add', onPressed: _addPath),
            ],
          ),
          if (_paths.isNotEmpty) ...<Widget>[
            const SizedBox(height: Tokens.space4),
            for (final String path in _paths)
              Padding(
                padding: const EdgeInsets.only(bottom: Tokens.space2),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text(path, style: AppText.code())),
                    AppButton(
                      label: 'Remove',
                      tone: ButtonTone.quiet,
                      onPressed: () => setState(() {
                        _paths.remove(path);
                        _confirming = false;
                      }),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: Tokens.space3),
            AppButton(
              label: 'Review files',
              tone: ButtonTone.primary,
              busy: _busy && !_confirming,
              onPressed: _busy ? null : _prepare,
            ),
          ],
          if (_confirming) ...<Widget>[
            const SizedBox(height: Tokens.space6),
            Text('Confirm overwrite', style: AppText.heading),
            const SizedBox(height: Tokens.space2),
            Text(
              'These files will be overwritten multiple times and then deleted. This cannot be undone.',
              style: AppText.secondary,
            ),
            const SizedBox(height: Tokens.space4),
            for (final _Prepared file in _prepared)
              Padding(
                padding: const EdgeInsets.only(bottom: Tokens.space3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    StatusChip(
                      file.accessible ? 'Ready' : 'Blocked',
                      tone: file.accessible ? ChipTone.success : ChipTone.danger,
                    ),
                    const SizedBox(width: Tokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(file.path, style: AppText.code(color: Tokens.textPrimary)),
                          if (!file.accessible)
                            Text(
                              file.lockHolder != null
                                  ? '${file.error ?? 'In use'} — held by ${file.lockHolder}'
                                  : file.error ?? 'Not accessible',
                              style: AppText.caption.copyWith(color: Tokens.danger),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: Tokens.space3),
            Row(
              children: <Widget>[
                AppButton(
                  label: 'Overwrite and delete',
                  tone: ButtonTone.danger,
                  busy: _busy,
                  onPressed: _busy ? null : _execute,
                ),
                const SizedBox(width: Tokens.space3),
                AppButton(
                  label: 'Cancel',
                  tone: ButtonTone.quiet,
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _confirming = false;
                            _prepared = const <_Prepared>[];
                          }),
                ),
              ],
            ),
          ],
          if (_message != null) ...<Widget>[
            const SizedBox(height: Tokens.space4),
            Text(_message!, style: AppText.secondary),
          ],
        ],
      ),
    );
  }
}

class _Prepared {
  const _Prepared({
    required this.path,
    required this.accessible,
    this.lockHolder,
    this.error,
  });

  final String path;
  final bool accessible;
  final String? lockHolder;
  final String? error;

  factory _Prepared.fromJson(Map<String, Object?> json) => _Prepared(
        path: json['path'] as String? ?? '',
        accessible: json['accessible'] as bool? ?? false,
        lockHolder: json['lockHolder'] as String?,
        error: json['error'] as String?,
      );
}

class _DropTarget extends StatelessWidget {
  const _DropTarget({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Tokens.medium,
      curve: Tokens.ease,
      decoration: BoxDecoration(
        color: active ? Tokens.accentQuiet : Tokens.surface.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(Tokens.radiusXl),
      ),
      child: CustomPaint(
        painter: _DashedBorderPainter(
          color: active ? Tokens.accent : Tokens.lineStrong,
          radius: Tokens.radiusXl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  Icons.file_download_outlined,
                  size: 34,
                  color: active ? Tokens.accent : Tokens.textTertiary,
                ),
                const SizedBox(height: Tokens.space4),
                Text(
                  active ? 'Release to add these files' : 'Drop files here',
                  style: AppText.heading,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: Tokens.space2),
                Text(
                  'Or paste a path below. You will always confirm before anything is overwritten.',
                  style: AppText.secondary,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const double _dash = 7;
  static const double _gap = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final Path outline = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    for (final PathMetric metric in outline.computeMetrics()) {
      double travelled = 0;
      while (travelled < metric.length) {
        final double end = (travelled + _dash).clamp(0, metric.length);
        canvas.drawPath(metric.extractPath(travelled, end), stroke);
        travelled = end + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color || old.radius != radius;
}
