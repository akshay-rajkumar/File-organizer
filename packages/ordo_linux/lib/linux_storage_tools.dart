import 'dart:async';
import 'dart:io';

import 'package:ordo_core/ordo_core.dart';
import 'package:path/path.dart' as p;

import 'xdg_paths.dart';

typedef StorageProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

typedef DetachedProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  ProcessStartMode mode,
});

class LinuxVolumeStats {
  const LinuxVolumeStats({
    required this.totalBytes,
    required this.usedBytes,
    required this.availableBytes,
  });

  final int totalBytes;
  final int usedBytes;
  final int availableBytes;
}

class LinuxStorageTools {
  LinuxStorageTools({
    StorageProcessRunner? processRunner,
    DetachedProcessStarter? detachedStarter,
  })  : _runProcess = processRunner ?? Process.run,
        _startDetached = detachedStarter ?? _defaultDetachedStart;

  final StorageProcessRunner _runProcess;
  final DetachedProcessStarter _startDetached;

  static Future<Process> _defaultDetachedStart(
    String executable,
    List<String> arguments, {
    ProcessStartMode mode = ProcessStartMode.detached,
  }) {
    return Process.start(executable, arguments, mode: mode);
  }

  /// Queries filesystem capacity using `df -B1 --output=size,used,avail <path>`.
  /// Returns `null` if the directory does not exist or `df` fails.
  Future<LinuxVolumeStats?> getStorageStats(String directoryPath) async {
    try {
      final target = Directory(directoryPath).existsSync()
          ? directoryPath
          : p.dirname(directoryPath);
      if (!Directory(target).existsSync()) return null;

      final result = await _runProcess(
        'df',
        ['-B1', '--output=size,used,avail', target],
      ).timeout(const Duration(seconds: 3));

      if (result.exitCode != 0) return null;
      return parseDfOutput(result.stdout.toString());
    } catch (_) {
      return null;
    }
  }

  static LinuxVolumeStats? parseDfOutput(String stdoutText) {
    final lines = stdoutText
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.length < 2) return null;

    final cols = lines.last.split(RegExp(r'\s+'));
    if (cols.length < 3) return null;

    final total = int.tryParse(cols[0]);
    final used = int.tryParse(cols[1]);
    final avail = int.tryParse(cols[2]);
    if (total == null || used == null || avail == null) return null;
    return LinuxVolumeStats(
      totalBytes: total,
      usedBytes: used,
      availableBytes: avail,
    );
  }

  /// Reveals [path] in the desktop file manager using detached `xdg-open`
  /// on its parent directory without blocking the UI.
  Future<bool> revealInFileManager(String path) async {
    try {
      final isDir = Directory(path).existsSync();
      final targetDir = isDir ? path : p.dirname(path);
      if (!Directory(targetDir).existsSync()) return false;
      await _startDetached(
        'xdg-open',
        [targetDir],
        mode: ProcessStartMode.detached,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Runs the Linux-native multi-stage cleaner scan cleanly across user folders,
/// Downloads installers, global SHA-256 duplicates, large files, and Linux
/// user caches/Trash. Suitable for calling inside a background Dart isolate.
class LinuxCleanerScanner {
  LinuxCleanerScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static List<String> resolveScanRoots(
    String homeDir, {
    bool includeDesktop = true,
  }) {
    final folderNames = <String>[
      'Downloads',
      'Documents',
      'Pictures',
      'Videos',
      'Music',
      if (includeDesktop) 'Desktop',
    ];
    final roots = <String>[];
    for (final name in folderNames) {
      final candidate = p.join(homeDir, name);
      if (!CleanerGuard.isProtectedPath(candidate) &&
          Directory(candidate).existsSync()) {
        roots.add(candidate);
      }
    }
    return roots;
  }

  Future<CleanScanResult> scan({
    required String homeDir,
    String? xdgDataHome,
    String? xdgCacheHome,
    List<String>? explicitRoots,
    int largeFileThresholdBytes = 25 * 1024 * 1024,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) async {
    final sw = Stopwatch()..start();
    final effectiveRoots = explicitRoots ??
        () {
          final standard = resolveScanRoots(homeDir);
          if (standard.isNotEmpty) return standard;
          return Directory(homeDir).existsSync() ? [homeDir] : const <String>[];
        }();

    final duplicateRoots = explicitRoots ??
        () {
          final mediaAndDocs = resolveScanRoots(homeDir, includeDesktop: false);
          if (mediaAndDocs.isNotEmpty) return mediaAndDocs;
          return effectiveRoots;
        }();

    onProgress?.call('Scanning temporary files & installers', 0);
    final junkOut = JunkAndClutterScanner(
      guard: guard,
      includeLinuxInstallers: true,
      includeLinuxSwapAndTilde: true,
    ).scanSync(
      homeDir,
      explicitRoots: effectiveRoots,
      isCancelled: isCancelled,
      onProgress: onProgress,
    );
    if (isCancelled?.call() == true) {
      return CleanScanResult(
        scannedAt: DateTime.now().toUtc(),
        scanDuration: sw.elapsed,
      );
    }

    onProgress?.call('Inspecting Trash & caches', junkOut.filesScanned);
    final xdg = XdgPaths(environment: {'HOME': homeDir});
    final cacheBuckets = LinuxCacheAndTrashScanner(guard: guard).scanSync(
      homeDir,
      xdgDataHome: xdgDataHome ?? xdg.dataHome,
      xdgCacheHome: xdgCacheHome ?? xdg.cacheHome,
      isCancelled: isCancelled,
      onProgress: onProgress,
    );
    if (isCancelled?.call() == true) {
      return CleanScanResult(
        scannedAt: DateTime.now().toUtc(),
        scanDuration: sw.elapsed,
      );
    }

    onProgress?.call('Computing SHA-256 duplicates', junkOut.filesScanned);
    final duplicates = await GlobalDuplicateScanner(guard: guard).scan(
      homeDir,
      explicitRoots: duplicateRoots,
      isCancelled: isCancelled,
      onProgress: onProgress,
    );
    if (isCancelled?.call() == true) {
      return CleanScanResult(
        scannedAt: DateTime.now().toUtc(),
        scanDuration: sw.elapsed,
      );
    }

    onProgress?.call('Checking large files', junkOut.filesScanned);
    final largeFiles = LargeFilesScanner(guard: guard).scanSync(
      homeDir,
      thresholdBytes: largeFileThresholdBytes,
      explicitRoots: effectiveRoots,
      isCancelled: isCancelled,
      onProgress: onProgress,
    );

    final countedBytes =
        junkOut.categoryBytes.values.fold<int>(0, (s, v) => s + v);
    sw.stop();

    return CleanScanResult(
      scannedAt: DateTime.now().toUtc(),
      scanDuration: sw.elapsed,
      breakdown: StorageBreakdown(
        totalBytes: countedBytes,
        freeBytes: 0,
        usedBytes: countedBytes,
        categoryBytes: junkOut.categoryBytes,
      ),
      junkItems: junkOut.junkItems,
      installerItems: junkOut.installerItems,
      emptyFolders: junkOut.emptyFolders,
      duplicateGroups: duplicates,
      largeFiles: largeFiles,
      cacheBuckets: cacheBuckets,
    );
  }
}
