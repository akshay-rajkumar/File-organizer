import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_linux/ordo_linux.dart';

const int _kMinSelectableLargeThresholdBytes = 25 * 1024 * 1024;
const int kDefaultLargeFileThresholdBytes = 50 * 1024 * 1024;

const List<int> kLargeFileThresholdOptionsBytes = [
  25 * 1024 * 1024,
  50 * 1024 * 1024,
  100 * 1024 * 1024,
  250 * 1024 * 1024,
  500 * 1024 * 1024,
];

class DesktopCleanerController extends ChangeNotifier {
  DesktopCleanerController({
    LinuxStorageTools? storageTools,
    required this.homeDirProvider,
    this.xdgDataHomeProvider,
    this.xdgCacheHomeProvider,
    this.explicitRootsProvider,
    Future<LinuxVolumeStats?> Function(String homeDir)? customStatsProvider,
    Future<CleanScanResult> Function(
      String homeDir,
      void Function(String phase, int scannedCount) onProgress,
      bool Function() isCancelled,
    )? customScanner,
    Future<CleanExecutionReport> Function(List<CleanableItem> items)?
        customExecutor,
  })  : _storageTools = storageTools ?? LinuxStorageTools(),
        _statsProvider = customStatsProvider,
        _scanRunner = customScanner,
        _deleteRunner = customExecutor;

  final LinuxStorageTools _storageTools;
  final String Function() homeDirProvider;
  final String Function()? xdgDataHomeProvider;
  final String Function()? xdgCacheHomeProvider;
  final List<String>? Function()? explicitRootsProvider;
  final Future<LinuxVolumeStats?> Function(String homeDir)? _statsProvider;
  final Future<CleanScanResult> Function(
    String homeDir,
    void Function(String phase, int scannedCount) onProgress,
    bool Function() isCancelled,
  )? _scanRunner;
  final Future<CleanExecutionReport> Function(List<CleanableItem> items)?
      _deleteRunner;

  LinuxVolumeStats? _volumeStats;
  CleanScanResult? _rawScanResult;
  int _largeFileThresholdBytes = kDefaultLargeFileThresholdBytes;

  final Set<String> _selectedPaths = <String>{};
  bool _protectOldestDuplicate = true;

  bool _isScanning = false;
  bool _isDeleting = false;
  bool _cancelRequested = false;
  String _scanPhase = '';
  int _filesScanned = 0;
  int _deleteProcessedCount = 0;
  int _deleteTotalCount = 0;
  int _deleteReclaimedBytesSoFar = 0;
  String _deleteCurrentFile = '';
  String? _errorMessage;
  String? _lastNotice;
  SendPort? _activeCancelPort;

  LinuxVolumeStats? get volumeStats => _volumeStats;
  int get largeFileThresholdBytes => _largeFileThresholdBytes;
  bool get isScanning => _isScanning;
  bool get isDeleting => _isDeleting;
  String get scanPhase => _scanPhase;
  int get filesScanned => _filesScanned;
  int get deleteProcessedCount => _deleteProcessedCount;
  int get deleteTotalCount => _deleteTotalCount;
  int get deleteReclaimedBytesSoFar => _deleteReclaimedBytesSoFar;
  String get deleteCurrentFile => _deleteCurrentFile;
  String? get errorMessage => _errorMessage;
  String? get lastNotice => _lastNotice;
  bool get protectOldestDuplicate => _protectOldestDuplicate;
  Set<String> get selectedPaths => Set<String>.unmodifiable(_selectedPaths);

  CleanScanResult? get scanResult {
    final raw = _rawScanResult;
    if (raw == null) return null;

    final filteredLarge = raw.largeFiles
        .where((item) => item.sizeBytes >= _largeFileThresholdBytes)
        .toList(growable: false);

    final rawBuckets = raw.breakdown?.categoryBytes ??
        const <StorageMediaBucket, int>{};
    final scannedSum = rawBuckets.values.fold<int>(0, (s, v) => s + v);
    final stats = _volumeStats;
    final breakdown = StorageBreakdown(
      totalBytes: stats != null && stats.totalBytes > 0
          ? stats.totalBytes
          : scannedSum,
      freeBytes: stats != null ? stats.availableBytes : 0,
      usedBytes: stats != null && stats.usedBytes > 0
          ? stats.usedBytes
          : scannedSum,
      categoryBytes: rawBuckets,
    );

    return CleanScanResult(
      scannedAt: raw.scannedAt,
      scanDuration: raw.scanDuration,
      breakdown: breakdown,
      junkItems: raw.junkItems,
      installerItems: raw.installerItems,
      emptyFolders: raw.emptyFolders,
      duplicateGroups: raw.duplicateGroups,
      largeFiles: filteredLarge,
      cacheBuckets: raw.cacheBuckets,
    );
  }

  StorageBreakdown? get overviewBreakdown {
    final scanned = scanResult?.breakdown;
    if (scanned != null) return scanned;
    final stats = _volumeStats;
    if (stats == null) return null;
    return StorageBreakdown(
      totalBytes: stats.totalBytes,
      freeBytes: stats.availableBytes,
      usedBytes: stats.usedBytes,
      categoryBytes: const {},
    );
  }

  List<CleanableItem> get junkAndEmptyItems {
    final result = scanResult;
    if (result == null) return const [];
    return [...result.junkItems, ...result.emptyFolders];
  }

  Future<void> refreshStorageStats() async {
    try {
      final homeDir = homeDirProvider();
      _volumeStats = _statsProvider != null
          ? await _statsProvider(homeDir)
          : await _storageTools.getStorageStats(homeDir);
      notifyListeners();
    } catch (_) {
      // Non-fatal if df is unavailable.
    }
  }

  Future<bool> revealInFileManager(String path) {
    return _storageTools.revealInFileManager(path);
  }

  Future<void> startScan() async {
    if (_isScanning || _isDeleting) return;
    _isScanning = true;
    _cancelRequested = false;
    _errorMessage = null;
    _lastNotice = null;
    _scanPhase = 'Preparing storage scan...';
    _filesScanned = 0;
    notifyListeners();

    await refreshStorageStats();
    final homeDir = homeDirProvider();

    try {
      final result = _scanRunner != null
          ? await _scanRunner(
              homeDir,
              (phase, count) {
                _scanPhase = phase;
                _filesScanned = count;
                notifyListeners();
              },
              () => _cancelRequested,
            )
          : await _runScanInBackgroundIsolate(homeDir);

      if (!_cancelRequested) {
        _rawScanResult = result;
        _selectedPaths.clear();
        // Safe defaults: pre-select junk, thumbnails, and empty folders only.
        // Installers, large files, and user caches/Trash stay unchecked by default.
        for (final item in result.junkItems) {
          _selectedPaths.add(item.path);
        }
        for (final dir in result.emptyFolders) {
          _selectedPaths.add(dir.path);
        }
      }
    } catch (e) {
      if (!_cancelRequested) {
        _errorMessage = 'Storage scan failed: $e';
      }
    } finally {
      _isScanning = false;
      _activeCancelPort = null;
      _scanPhase = '';
      notifyListeners();
    }
  }

  void cancelScan() {
    if (!_isScanning) return;
    _cancelRequested = true;
    _activeCancelPort?.send(true);
    _scanPhase = 'Cancelling...';
    notifyListeners();
  }

  Future<CleanScanResult> _runScanInBackgroundIsolate(String homeDir) async {
    final receivePort = ReceivePort();
    final completer = Completer<CleanScanResult>();
    Isolate? isolate;

    late final StreamSubscription<dynamic> sub;
    sub = receivePort.listen((message) {
      if (message is SendPort) {
        _activeCancelPort = message;
        if (_cancelRequested) {
          message.send(true);
        }
        return;
      }
      if (message is Map<dynamic, dynamic>) {
        final type = message['type'];
        if (type == 'progress') {
          _scanPhase = (message['phase'] as String?) ?? '';
          _filesScanned = (message['count'] as int?) ?? 0;
          notifyListeners();
        } else if (type == 'done') {
          if (!completer.isCompleted) {
            completer.complete(message['result'] as CleanScanResult);
          }
        } else if (type == 'error') {
          if (!completer.isCompleted) {
            completer.completeError(
              StateError((message['error'] as String?) ?? 'Scan failed'),
            );
          }
        }
      }
    });

    try {
      isolate = await Isolate.spawn<_LinuxScanIsolateRequest>(
        _linuxCleanerScanIsolateMain,
        _LinuxScanIsolateRequest(
          replyPort: receivePort.sendPort,
          homeDir: homeDir,
          xdgDataHome: xdgDataHomeProvider?.call(),
          xdgCacheHome: xdgCacheHomeProvider?.call(),
          explicitRoots: explicitRootsProvider?.call(),
        ),
        errorsAreFatal: true,
      );
      return await completer.future;
    } finally {
      await sub.cancel();
      receivePort.close();
      isolate?.kill(priority: Isolate.immediate);
    }
  }

  void setLargeFileThreshold(int bytes) {
    if (_largeFileThresholdBytes == bytes) return;
    _largeFileThresholdBytes = bytes;
    final allowed =
        (scanResult?.largeFiles ?? const <CleanableItem>[])
            .map((e) => e.path)
            .toSet();
    final allRawLarge =
        (_rawScanResult?.largeFiles ?? const <CleanableItem>[])
            .map((e) => e.path)
            .toSet();
    for (final path in allRawLarge) {
      if (!allowed.contains(path)) {
        _selectedPaths.remove(path);
      }
    }
    notifyListeners();
  }

  bool isSelected(String path) => _selectedPaths.contains(path);

  void toggleItemSelection(String path) {
    if (_selectedPaths.contains(path)) {
      _selectedPaths.remove(path);
    } else {
      _selectedPaths.add(path);
    }
    _lastNotice = null;
    notifyListeners();
  }

  void selectAll(Iterable<CleanableItem> items) {
    for (final item in items) {
      _selectedPaths.add(item.path);
    }
    _lastNotice = null;
    notifyListeners();
  }

  void deselectAll(Iterable<CleanableItem> items) {
    for (final item in items) {
      _selectedPaths.remove(item.path);
    }
    _lastNotice = null;
    notifyListeners();
  }

  int selectedCountFor(Iterable<CleanableItem> items) {
    var count = 0;
    for (final item in items) {
      if (_selectedPaths.contains(item.path)) count++;
    }
    return count;
  }

  int selectedBytesFor(Iterable<CleanableItem> items) {
    var total = 0;
    for (final item in items) {
      if (_selectedPaths.contains(item.path)) total += item.sizeBytes;
    }
    return total;
  }

  List<CleanableItem> selectedItemsFrom(Iterable<CleanableItem> items) {
    return items
        .where((item) => _selectedPaths.contains(item.path))
        .toList(growable: false);
  }

  // ---- Duplicate safety invariant & "Keep Oldest, Select Copies" ----

  bool get isKeepOldestSelectCopiesActive {
    final groups = scanResult?.duplicateGroups ?? const [];
    if (groups.isEmpty) return false;
    for (final group in groups) {
      if (group.files.length < 2) continue;
      if (_selectedPaths.contains(group.files.first.path)) return false;
      for (final copy in group.files.skip(1)) {
        if (!_selectedPaths.contains(copy.path)) return false;
      }
    }
    return true;
  }

  void applyKeepOldestSelectCopies(bool selectCopies) {
    final groups = scanResult?.duplicateGroups ?? const [];
    _lastNotice = null;
    for (final group in groups) {
      if (group.files.isEmpty) continue;
      _selectedPaths.remove(group.files.first.path);
      for (final copy in group.files.skip(1)) {
        if (selectCopies) {
          _selectedPaths.add(copy.path);
        } else {
          _selectedPaths.remove(copy.path);
        }
      }
    }
    notifyListeners();
  }

  void setProtectOldestDuplicate(bool protect) {
    if (_protectOldestDuplicate == protect) return;
    _protectOldestDuplicate = protect;
    _lastNotice = null;
    if (protect) {
      final groups = scanResult?.duplicateGroups ?? const [];
      for (final group in groups) {
        final selectedInGroup = group.files
            .where((f) => _selectedPaths.contains(f.path))
            .toList(growable: false);
        if (selectedInGroup.length >= group.files.length &&
            group.files.isNotEmpty) {
          _selectedPaths.remove(group.files.first.path);
        }
      }
    }
    notifyListeners();
  }

  bool toggleDuplicateItem(DuplicateGroup group, CleanableItem item) {
    _lastNotice = null;
    if (_selectedPaths.contains(item.path)) {
      _selectedPaths.remove(item.path);
      notifyListeners();
      return true;
    }

    if (_protectOldestDuplicate && group.files.length > 1) {
      final unselectedInGroup = group.files
          .where((f) => !_selectedPaths.contains(f.path))
          .length;
      if (unselectedInGroup <= 1) {
        _lastNotice = 'At least 1 copy is protected per duplicate group.';
        notifyListeners();
        return false;
      }
    }

    _selectedPaths.add(item.path);
    notifyListeners();
    return true;
  }

  List<CleanableItem> allDuplicateItems() {
    final groups = scanResult?.duplicateGroups ?? const [];
    return [for (final g in groups) ...g.files];
  }

  // ---- User Caches & Trash buckets ----

  List<CleanableItem> allCacheAndTrashItems() {
    final buckets = scanResult?.cacheBuckets ?? const {};
    return [for (final list in buckets.values) ...list];
  }

  bool isBucketFullySelected(String bucketName) {
    final items = scanResult?.cacheBuckets[bucketName] ?? const [];
    if (items.isEmpty) return false;
    return items.every((e) => _selectedPaths.contains(e.path));
  }

  void toggleCacheBucket(String bucketName) {
    final items = scanResult?.cacheBuckets[bucketName] ?? const [];
    if (items.isEmpty) return;
    if (isBucketFullySelected(bucketName)) {
      deselectAll(items);
    } else {
      selectAll(items);
    }
  }

  // ---- Safe Deletion Execution ----

  Future<CleanExecutionReport?> deleteSelected(
    List<CleanableItem> itemsToDelete, {
    CleanDeleteProgress? onProgress,
  }) async {
    if (_isDeleting || itemsToDelete.isEmpty) return null;
    _isDeleting = true;
    _deleteProcessedCount = 0;
    _deleteTotalCount = itemsToDelete.length;
    _deleteReclaimedBytesSoFar = 0;
    _deleteCurrentFile = itemsToDelete.first.name;
    _errorMessage = null;
    notifyListeners();

    try {
      final report = _deleteRunner != null
          ? await _deleteRunner(itemsToDelete)
          : await _runDeleteInBackgroundIsolate(
              itemsToDelete,
              onProgress: onProgress,
            );

      final deletedSet = report.deletedPaths.toSet();
      if (deletedSet.isNotEmpty) {
        _pruneDeletedPaths(deletedSet);
        await refreshStorageStats();
      }
      return report;
    } catch (e) {
      _errorMessage = 'Failed deleting selected items: $e';
      return null;
    } finally {
      _isDeleting = false;
      notifyListeners();
    }
  }

  Future<CleanExecutionReport> _runDeleteInBackgroundIsolate(
    List<CleanableItem> itemsToDelete, {
    CleanDeleteProgress? onProgress,
  }) async {
    final receivePort = ReceivePort();
    final completer = Completer<CleanExecutionReport>();
    Isolate? isolate;

    late final StreamSubscription<dynamic> sub;
    sub = receivePort.listen((message) {
      if (message is Map<dynamic, dynamic>) {
        final type = message['type'];
        if (type == 'progress') {
          _deleteProcessedCount = (message['deleted'] as int?) ?? 0;
          _deleteTotalCount =
              (message['total'] as int?) ?? itemsToDelete.length;
          _deleteCurrentFile = (message['file'] as String?) ?? '';
          _deleteReclaimedBytesSoFar = (message['bytes'] as int?) ?? 0;
          onProgress?.call(
            _deleteProcessedCount,
            _deleteTotalCount,
            _deleteCurrentFile,
            _deleteReclaimedBytesSoFar,
          );
          notifyListeners();
        } else if (type == 'done') {
          if (!completer.isCompleted) {
            completer.complete(message['report'] as CleanExecutionReport);
          }
        } else if (type == 'error') {
          if (!completer.isCompleted) {
            completer.completeError(
              StateError((message['error'] as String?) ?? 'Delete failed'),
            );
          }
        }
      }
    });

    try {
      isolate = await Isolate.spawn<_LinuxDeleteIsolateRequest>(
        _linuxCleanerDeleteIsolateMain,
        _LinuxDeleteIsolateRequest(
          replyPort: receivePort.sendPort,
          items: List<CleanableItem>.unmodifiable(itemsToDelete),
        ),
        errorsAreFatal: true,
      );
      return await completer.future;
    } finally {
      await sub.cancel();
      receivePort.close();
      isolate?.kill(priority: Isolate.immediate);
    }
  }

  void _pruneDeletedPaths(Set<String> deleted) {
    _selectedPaths.removeAll(deleted);
    final raw = _rawScanResult;
    if (raw == null) return;

    final newJunk = raw.junkItems
        .where((e) => !deleted.contains(e.path))
        .toList(growable: false);
    final newInstallers = raw.installerItems
        .where((e) => !deleted.contains(e.path))
        .toList(growable: false);
    final newEmpty = raw.emptyFolders
        .where((e) => !deleted.contains(e.path))
        .toList(growable: false);
    final newLarge = raw.largeFiles
        .where((e) => !deleted.contains(e.path))
        .toList(growable: false);

    final newGroups = <DuplicateGroup>[];
    for (final group in raw.duplicateGroups) {
      final remaining = group.files
          .where((e) => !deleted.contains(e.path))
          .toList(growable: false);
      if (remaining.length >= 2) {
        newGroups.add(
          DuplicateGroup(
            sha256: group.sha256,
            fileSizeBytes: group.fileSizeBytes,
            files: remaining,
          ),
        );
      }
    }

    final newCaches = <String, List<CleanableItem>>{};
    for (final entry in raw.cacheBuckets.entries) {
      final remaining = entry.value
          .where((e) => !deleted.contains(e.path))
          .toList(growable: false);
      if (remaining.isNotEmpty) {
        newCaches[entry.key] = remaining;
      }
    }

    _rawScanResult = raw.copyWith(
      junkItems: newJunk,
      installerItems: newInstallers,
      emptyFolders: newEmpty,
      duplicateGroups: newGroups,
      largeFiles: newLarge,
      cacheBuckets: newCaches,
    );
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unitIdx = 0;
    while (value >= 1024 && unitIdx < units.length - 1) {
      value /= 1024;
      unitIdx++;
    }
    if (unitIdx == 0) return '$bytes B';
    if (unitIdx <= 1) return '${value.toStringAsFixed(0)} ${units[unitIdx]}';
    return '${value.toStringAsFixed(1)} ${units[unitIdx]}';
  }
}

class _LinuxScanIsolateRequest {
  const _LinuxScanIsolateRequest({
    required this.replyPort,
    required this.homeDir,
    this.xdgDataHome,
    this.xdgCacheHome,
    this.explicitRoots,
  });

  final SendPort replyPort;
  final String homeDir;
  final String? xdgDataHome;
  final String? xdgCacheHome;
  final List<String>? explicitRoots;
}

Future<void> _linuxCleanerScanIsolateMain(
  _LinuxScanIsolateRequest request,
) async {
  var cancelled = false;
  final cancelPort = ReceivePort();
  cancelPort.listen((_) {
    cancelled = true;
  });
  request.replyPort.send(cancelPort.sendPort);

  try {
    final result = await LinuxCleanerScanner().scan(
      homeDir: request.homeDir,
      xdgDataHome: request.xdgDataHome,
      xdgCacheHome: request.xdgCacheHome,
      explicitRoots: request.explicitRoots,
      largeFileThresholdBytes: _kMinSelectableLargeThresholdBytes,
      isCancelled: () => cancelled,
      onProgress: (phase, count) {
        request.replyPort.send({
          'type': 'progress',
          'phase': phase,
          'count': count,
        });
      },
    );
    if (!cancelled) {
      request.replyPort.send({'type': 'done', 'result': result});
    }
  } catch (e) {
    request.replyPort.send({'type': 'error', 'error': e.toString()});
  } finally {
    cancelPort.close();
  }
}

class _LinuxDeleteIsolateRequest {
  const _LinuxDeleteIsolateRequest({
    required this.replyPort,
    required this.items,
  });

  final SendPort replyPort;
  final List<CleanableItem> items;
}

Future<void> _linuxCleanerDeleteIsolateMain(
  _LinuxDeleteIsolateRequest request,
) async {
  try {
    final report = SafeCleanerExecutor().executeSync(
      request.items,
      onProgress: (deletedSoFar, totalCount, fileName, reclaimedBytes) {
        request.replyPort.send({
          'type': 'progress',
          'deleted': deletedSoFar,
          'total': totalCount,
          'file': fileName,
          'bytes': reclaimedBytes,
        });
      },
    );
    request.replyPort.send({'type': 'done', 'report': report});
  } catch (e) {
    request.replyPort.send({'type': 'error', 'error': e.toString()});
  }
}
