import 'dart:io';

/// Finds the engine executable.
///
/// A "we could not find the engine" failure is one of the few that can happen before any UI
/// exists, so it must be explained precisely: [EngineNotFoundException] lists every location
/// that was searched rather than saying the file is missing.
abstract final class EngineLocator {
  /// Overrides the search entirely. Used by the integration tests and by anyone running the UI
  /// against a locally built engine.
  static const String environmentVariable = 'WINUTILITY_ENGINE_PATH';

  static String get executableName =>
      Platform.isWindows ? 'WinUtility.Engine.exe' : 'WinUtility.Engine';

  /// Returns the first existing candidate, in priority order.
  static File locate({String? repositoryRoot}) {
    final List<String> searched = <String>[];

    for (final String candidate in candidates(repositoryRoot: repositoryRoot)) {
      searched.add(candidate);
      final File file = File(candidate);
      if (file.existsSync()) {
        return file;
      }
    }

    throw EngineNotFoundException(searched);
  }

  static List<String> candidates({String? repositoryRoot}) {
    final List<String> paths = <String>[];

    final String? override = Platform.environment[environmentVariable];
    if (override != null && override.isNotEmpty) {
      paths.add(override);
    }

    // Installed layout: the engine ships next to the UI executable.
    final String appDirectory = File(Platform.resolvedExecutable).parent.path;
    paths
      ..add(_join(<String>[appDirectory, executableName]))
      ..add(_join(<String>[appDirectory, 'engine', executableName]));

    // Development layouts, relative to the repository root.
    final String root = repositoryRoot ?? _findRepositoryRoot();
    const List<List<String>> developmentLayouts = <List<String>>[
      <String>['engine', 'WinUtility.Engine', 'bin', 'Release', 'net8.0'],
      <String>['engine', 'WinUtility.Engine', 'bin', 'Debug', 'net8.0'],
    ];

    for (final List<String> layout in developmentLayouts) {
      paths.add(_join(<String>[root, ...layout, executableName]));
      // NativeAOT publishes into a runtime-identifier subfolder.
      for (final String rid in _runtimeIdentifiers) {
        paths.add(_join(<String>[root, ...layout, rid, 'publish', executableName]));
      }
    }

    return paths;
  }

  static List<String> get _runtimeIdentifiers {
    if (Platform.isWindows) {
      return const <String>['win-x64', 'win-arm64'];
    }
    if (Platform.isMacOS) {
      return const <String>['osx-arm64', 'osx-x64'];
    }
    return const <String>['linux-x64', 'linux-arm64'];
  }

  /// Walks up from the current directory looking for the repository marker, so the UI can be
  /// launched from `flutter_ui/` or from the repository root with the same result.
  static String _findRepositoryRoot() {
    Directory directory = Directory.current;

    for (int depth = 0; depth < 8; depth++) {
      final bool hasEngine = Directory(_join(<String>[directory.path, 'engine'])).existsSync();
      final bool hasUi = Directory(_join(<String>[directory.path, 'flutter_ui'])).existsSync();
      if (hasEngine && hasUi) {
        return directory.path;
      }

      final Directory parent = directory.parent;
      if (parent.path == directory.path) {
        break;
      }
      directory = parent;
    }

    return Directory.current.path;
  }

  static String _join(List<String> parts) => parts.join(Platform.pathSeparator);
}

class EngineNotFoundException implements Exception {
  const EngineNotFoundException(this.searchedPaths);

  final List<String> searchedPaths;

  @override
  String toString() =>
      'The engine executable (${EngineLocator.executableName}) was not found.\n'
      'Searched:\n${searchedPaths.map((String path) => '  - $path').join('\n')}\n'
      'Build it with scripts/build_engine.sh, or set '
      '${EngineLocator.environmentVariable} to its full path.';
}
