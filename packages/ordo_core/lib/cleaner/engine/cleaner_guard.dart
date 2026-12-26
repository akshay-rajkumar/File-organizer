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
    'videos',
    'music',
    'desktop',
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
    'Videos',
    'Music',
    'Desktop',
    'DCIM',
  };

  static const List<String> _systemRootPrefixes = [
    '/bin',
    '/boot',
    '/dev',
    '/etc',
    '/lib',
    '/lib64',
    '/opt',
    '/proc',
    '/root',
    '/run',
    '/sbin',
    '/srv',
    '/sys',
    '/usr',
    '/var',
    '/system',
    '/vendor',
    '/product',
    '/data',
    '/oem',
    '/apex',
  ];

  static const Set<String> _sensitiveDotDirectories = {
    '.ssh',
    '.gnupg',
    '.pki',
    '.config',
    '.git',
  };

  /// Returns `true` when [rawPath] points to a protected OS system directory,
  /// Android scoped directory (`/Android/data`, `/Android/obb`, `/Android/sandbox`),
  /// sensitive user credential/config folder (`~/.ssh`, `~/.gnupg`, `~/.pki`,
  /// `~/.config`, `~/.local/share/keyrings`, `~/.local/share/ordo`, `.git/`),
  /// path traversal sequence, or `.nomedia` sentinel file.
  static bool isProtectedPath(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty || trimmed.contains('\x00')) return true;

    final forward = trimmed.replaceAll('\\', '/');
    final parts = forward.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.contains('..')) return true;

    final norm = p.posix.normalize(forward);
    if (norm == '/') return true;
    if (p.posix.basename(norm) == '.nomedia') return true;

    for (final segment in parts) {
      if (_sensitiveDotDirectories.contains(segment)) {
        return true;
      }
    }

    for (final protectedRel in const [
      '/Android/data',
      '/Android/obb',
      '/Android/sandbox',
      '/.local/share/keyrings',
      '/.local/share/ordo',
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
    final parentDir = p.posix.dirname(normDir);
    if (parentDir == '/storage/emulated/0') return true;
    final home = Platform.environment['HOME']?.trim();
    if (home != null && home.isNotEmpty) {
      final normHome = p.posix.normalize(home.replaceAll('\\', '/'));
      if (parentDir == normHome) return true;
    }
    return false;
  }

  /// Resolves [rawPath] to its canonical path by following symbolic links
  /// safely and normalizing separators, falling back to normalized POSIX path
  /// if the entity does not exist or cannot be resolved.
  static String canonicalPathOf(String rawPath) {
    final norm = p.posix.normalize(rawPath.replaceAll('\\', '/'));
    try {
      return p.posix.normalize(
        File(rawPath).resolveSymbolicLinksSync().replaceAll('\\', '/'),
      );
    } on FileSystemException {
      try {
        return p.posix.normalize(
          Directory(rawPath).resolveSymbolicLinksSync().replaceAll('\\', '/'),
        );
      } on FileSystemException {
        return norm;
      }
    }
  }

  /// Resolves standard user-visible folders (`Download`, `Documents`,
  /// `Pictures`, `Movies`, `Music`, `DCIM`) under [rootPath], deduplicating
  /// symlinked roots cleanly. Falls back to `[rootPath]` when running against
  /// a standalone test directory.
  static List<String> resolveUserVisibleRoots(String rootPath) {
    final found = <String>[];
    final seenRoots = <String>{};
    for (final name in userVisibleFolderNames) {
      final candidate = p.join(rootPath, name);
      if (!isProtectedPath(candidate) && Directory(candidate).existsSync()) {
        if (seenRoots.add(canonicalPathOf(candidate))) {
          found.add(candidate);
        }
      }
    }
    if (found.isNotEmpty) return found;
    return [rootPath];
  }
}
