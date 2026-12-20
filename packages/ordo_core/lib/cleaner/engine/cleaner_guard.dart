import 'dart:io';

import 'package:path/path.dart' as p;

typedef CleanScanProgress = void Function(String phase, int scannedCount);
typedef IsScanCancelled = bool Function();

class CleanerGuard {
  const CleanerGuard({
    this.minFileAge = const Duration(seconds: 60),
    DateTime Function()? clock,
  }) : _clock = clock;

  final Duration minFileAge;
  final DateTime Function()? _clock;

  DateTime get now => (_clock?.call() ?? DateTime.now()).toUtc();

  static const Set<String> standardFolderNamesLower = {
    'download',
    'downloads',
    'dcim',
    'documents',
    'pictures',
    'movies',
    'music',
    'alarms',
    'notifications',
    'ringtones',
    'podcasts',
    'android',
  };

  static const Set<String> userVisibleFolderNames = {
    'Download',
    'Downloads',
    'Documents',
    'Pictures',
    'Movies',
    'Music',
    'DCIM',
  };

  static const List<String> _systemRootPrefixes = [
    '/system',
    '/vendor',
    '/product',
    '/data',
    '/proc',
    '/sys',
    '/dev',
    '/oem',
    '/apex',
    '/sbin',
    '/etc',
  ];

  /// Returns `true` when [rawPath] points to a protected Android scoped
  /// directory (`/Android/data`, `/Android/obb`, `/Android/sandbox`), OS
  /// system partition, traversal sequence, or `.nomedia` sentinel file.
  static bool isProtectedPath(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty || trimmed.contains('\x00')) return true;

    final forward = trimmed.replaceAll('\\', '/');
    final parts = forward.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.contains('..')) return true;

    final norm = p.posix.normalize(forward);
    if (p.posix.basename(norm) == '.nomedia') return true;

    for (final protectedRel in const [
      '/Android/data',
      '/Android/obb',
      '/Android/sandbox',
    ]) {
      if (norm.contains('$protectedRel/') || norm.endsWith(protectedRel)) {
        return true;
      }
    }

    for (final sysPrefix in _systemRootPrefixes) {
      if (norm == sysPrefix || norm.startsWith('$sysPrefix/')) {
        return true;
      }
    }

    return false;
  }

  bool isTooRecent(DateTime modifiedAt) {
    return now.difference(modifiedAt.toUtc()) < minFileAge;
  }

  static bool isStandardRootDirectory(String dirPath, {String? rootPath}) {
    final normDir = p.posix.normalize(dirPath.replaceAll('\\', '/'));
    if (rootPath != null) {
      final normRoot = p.posix.normalize(rootPath.replaceAll('\\', '/'));
      if (normDir == normRoot) return true;
    }
    final name = p.posix.basename(normDir).toLowerCase();
    if (!standardFolderNamesLower.contains(name)) return false;

    if (rootPath != null) {
      final normRoot = p.posix.normalize(rootPath.replaceAll('\\', '/'));
      return p.posix.dirname(normDir) == normRoot;
    }
    return p.posix.dirname(normDir) == '/storage/emulated/0';
  }

  /// Resolves standard user-visible folders (`Download`, `Documents`,
  /// `Pictures`, `Movies`, `Music`, `DCIM`) under [rootPath]. Falls back to
  /// `[rootPath]` directly when running against a standalone test directory.
  static List<String> resolveUserVisibleRoots(String rootPath) {
    final found = <String>[];
    for (final name in userVisibleFolderNames) {
      final candidate = p.join(rootPath, name);
      if (!isProtectedPath(candidate) && Directory(candidate).existsSync()) {
        found.add(candidate);
      }
    }
    if (found.isNotEmpty) return found;
    return [rootPath];
  }
}
