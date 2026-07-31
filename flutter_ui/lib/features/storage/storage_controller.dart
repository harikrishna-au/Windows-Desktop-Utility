import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/engine_connection.dart';
import '../../core/ipc/ipc_contract.dart';

class VolumeInfo {
  const VolumeInfo({
    required this.id,
    required this.path,
    required this.label,
    required this.totalBytes,
    required this.freeBytes,
  });

  final String id;
  final String path;
  final String label;
  final int totalBytes;
  final int freeBytes;

  factory VolumeInfo.fromJson(Map<String, Object?> json) => VolumeInfo(
        id: json['id'] as String? ?? '',
        path: json['path'] as String? ?? '',
        label: json['label'] as String? ?? json['path'] as String? ?? '',
        totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
        freeBytes: (json['freeBytes'] as num?)?.toInt() ?? 0,
      );
}

class ScanChild {
  const ScanChild({
    required this.id,
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.allocatedBytes,
    required this.childCount,
  });

  final String id;
  final String name;
  final String path;
  final bool isDirectory;
  final int allocatedBytes;
  final int childCount;

  factory ScanChild.fromJson(Map<String, Object?> json) => ScanChild(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        path: json['path'] as String? ?? '',
        isDirectory: json['isDirectory'] as bool? ?? false,
        allocatedBytes: (json['allocatedBytes'] as num?)?.toInt() ?? 0,
        childCount: (json['childCount'] as num?)?.toInt() ?? 0,
      );
}

enum StoragePhase { idle, loadingVolumes, scanning, ready, failed }

class StorageController extends ChangeNotifier {
  StorageController(this._connection) {
    _events = _connection.events.listen(_onEvent);
  }

  final EngineConnection _connection;
  late final StreamSubscription<EngineEvent> _events;

  StoragePhase phase = StoragePhase.idle;
  List<VolumeInfo> volumes = const <VolumeInfo>[];
  String? scanId;
  String? rootNodeId;
  final List<String> breadcrumbIds = <String>[];
  final List<String> breadcrumbNames = <String>[];
  List<ScanChild> children = const <ScanChild>[];
  int nodesIndexed = 0;
  int allocatedBytes = 0;
  String? currentPath;
  String? error;
  bool cancelled = false;

  Future<void> loadVolumes() async {
    phase = StoragePhase.loadingVolumes;
    error = null;
    notifyListeners();
    try {
      final List<Map<String, Object?>> raw = await _connection.client.enumerateVolumes();
      volumes = raw.map(VolumeInfo.fromJson).toList(growable: false);
      phase = StoragePhase.idle;
    } on Object catch (e) {
      error = '$e';
      phase = StoragePhase.failed;
    }
    notifyListeners();
  }

  Future<void> startScan(VolumeInfo volume) async {
    phase = StoragePhase.scanning;
    error = null;
    cancelled = false;
    children = const <ScanChild>[];
    breadcrumbIds
      ..clear()
      ..add('pending');
    breadcrumbNames
      ..clear()
      ..add(volume.label);
    nodesIndexed = 0;
    allocatedBytes = 0;
    notifyListeners();

    try {
      final Map<String, Object?> started = await _connection.client.startScan(volume.path);
      scanId = started['scanId'] as String?;
      rootNodeId = started['rootNodeId'] as String?;
      breadcrumbIds
        ..clear()
        ..add(rootNodeId!);
      await _refreshChildren();
    } on Object catch (e) {
      error = '$e';
      phase = StoragePhase.failed;
      notifyListeners();
    }
  }

  Future<void> cancel() async {
    if (scanId == null) {
      return;
    }
    await _connection.client.cancelScan(scanId!);
    cancelled = true;
  }

  Future<void> drillInto(ScanChild child) async {
    if (!child.isDirectory || scanId == null) {
      return;
    }
    breadcrumbIds.add(child.id);
    breadcrumbNames.add(child.name);
    await _refreshChildren();
  }

  Future<void> goToBreadcrumb(int index) async {
    if (index < 0 || index >= breadcrumbIds.length) {
      return;
    }
    breadcrumbIds.removeRange(index + 1, breadcrumbIds.length);
    breadcrumbNames.removeRange(index + 1, breadcrumbNames.length);
    await _refreshChildren();
  }

  Future<void> _refreshChildren() async {
    if (scanId == null || breadcrumbIds.isEmpty) {
      return;
    }
    final Map<String, Object?> page = await _connection.client.getChildren(
      scanId: scanId!,
      parentId: breadcrumbIds.last,
      limit: 80,
    );
    final List<Object?> raw = (page['children'] as List<Object?>?) ?? const <Object?>[];
    children = raw
        .whereType<Map<String, Object?>>()
        .map(ScanChild.fromJson)
        .toList(growable: false);
    notifyListeners();
  }

  void _onEvent(EngineEvent event) {
    if (event.type == EngineEventTypes.scanProgress) {
      nodesIndexed = (event.params['nodesIndexed'] as num?)?.toInt() ?? nodesIndexed;
      allocatedBytes = (event.params['allocatedBytes'] as num?)?.toInt() ?? allocatedBytes;
      currentPath = event.params['currentPath'] as String?;
      notifyListeners();
      unawaited(_refreshChildren());
    } else if (event.type == EngineEventTypes.scanComplete) {
      cancelled = event.params['cancelled'] as bool? ?? false;
      nodesIndexed = (event.params['nodesIndexed'] as num?)?.toInt() ?? nodesIndexed;
      allocatedBytes = (event.params['allocatedBytes'] as num?)?.toInt() ?? allocatedBytes;
      error = event.params['error'] as String?;
      phase = error != null ? StoragePhase.failed : StoragePhase.ready;
      notifyListeners();
      unawaited(_refreshChildren());
    }
  }

  @override
  void dispose() {
    unawaited(_events.cancel());
    super.dispose();
  }
}
