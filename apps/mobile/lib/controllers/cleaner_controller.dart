import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:tidyflow_android/tidyflow_android.dart';
import 'package:tidyflow_core/tidyflow_core.dart';

const int _kMinSelectableLargeThresholdBytes = 25 * 1024 * 1024;
const int kDefaultLargeFileThresholdBytes = 50 * 1024 * 1024;

const List<int> kLargeFileThresholdOptionsBytes = [
  25 * 1024 * 1024,
  50 * 1024 * 1024,
  100 * 1024 * 1024,
  250 * 1024 * 1024,
];

class CleanerController extends ChangeNotifier {
  CleanerController({
    AndroidStorageBridge? storageBridge,
    required this.storageRootProvider,
    Future<CleanScanResult> Function(
      String rootPath,
      void Function(String phase, int scannedCount) onProgress,
      bool Function() isCancelled,
    )? customScanner,
    Future<CleanExecutionReport> Function(List<CleanableItem> items)?
        customExecutor,
  })  : _bridge = storageBridge ?? AndroidStorageBridge(),
        _scanRunner = customScanner,
        _deleteRunner = customExecutor;

  final AndroidStorageBridge _bridge;
  final String Function() storageRootProvider;
  final Future<CleanScanResult> Function(
    String rootPath,
    void Function(String phase, int scannedCount) onProgress,
    bool Function() isCancelled,
  )? _scanRunner;
  final Future<CleanExecutionReport> Function(List<CleanableItem> items)?
      _deleteRunner;

  StorageVolumeStats? _volumeStats;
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

  StorageVolumeStats? get volumeStats => _volumeStats;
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

  /// Current scan result with `largeFiles` dynamically filtered by
  /// [largeFileThresholdBytes] and [volumeStats] merged into [breakdown].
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
      apkItems: raw.apkItems,
      emptyFolders: raw.emptyFolders,
      duplicateGroups: raw.duplicateGroups,
      largeFiles: filteredLarge,
      whatsappBuckets: raw.whatsappBuckets,
    );
  }

  /// Overview breakdown shown before or after a scan using `StatFs` volume
  /// metrics combined with scanned media bucket sizes when available.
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
      _volumeStats = await _bridge.getStorageStats();
      notifyListeners();
    } catch (_) {
      // Non-fatal on devices/tests without native StatFs channel.
    }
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
    final rootPath = storageRootProvider();

    try {
      final result = _scanRunner != null
          ? await _scanRunner(
              rootPath,
              (phase, count) {
                _scanPhase = phase;
                _filesScanned = count;
                notifyListeners();
              },
              () => _cancelRequested,
            )
          : await _runScanInBackgroundIsolate(rootPath);

      if (!_cancelRequested) {
        _rawScanResult = result;
        _selectedPaths.clear();
        // Safe defaults: pre-select junk, thumbnails, and empty folders only.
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

  Future<CleanScanResult> _runScanInBackgroundIsolate(String rootPath) async {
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
      isolate = await Isolate.spawn<_ScanIsolateRequest>(
        _cleanerScanIsolateMain,
        _ScanIsolateRequest(
          replyPort: receivePort.sendPort,
          rootPath: rootPath,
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
    // Drop selections that are now below the chosen threshold.
    final allowed =
        (scanResult?.largeFiles ?? const <CleanableItem>[])
            .map((e) => e.path)
            .toSet();
    final allRawLarge =
        (_rawScanResult?.largeFiles ?? const <CleanableItem>[])
            .map((e) => e.path)
            .toSet();
    for (final p in allRawLarge) {
      if (!allowed.contains(p)) {
        _selectedPaths.remove(p);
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

  /// Toggles a single file within [group]. When [protectOldestDuplicate] is
  /// enabled, at least 1 copy in the cluster always remains unselected.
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
        _lastNotice =
            'At least 1 copy is protected per duplicate group.';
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

  // ---- WhatsApp buckets ----

  List<CleanableItem> allWhatsAppItems() {
    final buckets = scanResult?.whatsappBuckets ?? const {};
    return [for (final list in buckets.values) ...list];
  }

  bool isBucketFullySelected(String bucketName) {
    final items = scanResult?.whatsappBuckets[bucketName] ?? const [];
    if (items.isEmpty) return false;
    return items.every((e) => _selectedPaths.contains(e.path));
  }

  void toggleWhatsAppBucket(String bucketName) {
    final items = scanResult?.whatsappBuckets[bucketName] ?? const [];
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
        final filePathsOnly = itemsToDelete
            .where((e) => !e.isDirectory && deletedSet.contains(e.path))
            .map((e) => e.path)
            .toList(growable: false);
        if (filePathsOnly.isNotEmpty) {
          try {
            await _bridge.notifyFilesDeleted(filePathsOnly);
          } catch (_) {
            // Best-effort MediaStore notification.
          }
        }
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
          _deleteTotalCount = (message['total'] as int?) ?? itemsToDelete.length;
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
      isolate = await Isolate.spawn<_DeleteIsolateRequest>(
        _cleanerDeleteIsolateMain,
        _DeleteIsolateRequest(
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
    final newApks = raw.apkItems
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

    final newWhatsApp = <String, List<CleanableItem>>{};
    for (final entry in raw.whatsappBuckets.entries) {
      final remaining = entry.value
          .where((e) => !deleted.contains(e.path))
          .toList(growable: false);
      if (remaining.isNotEmpty) {
        newWhatsApp[entry.key] = remaining;
      }
    }

    _rawScanResult = CleanScanResult(
      scannedAt: raw.scannedAt,
      scanDuration: raw.scanDuration,
      breakdown: raw.breakdown,
      junkItems: newJunk,
      apkItems: newApks,
      emptyFolders: newEmpty,
      duplicateGroups: newGroups,
      largeFiles: newLarge,
      whatsappBuckets: newWhatsApp,
    );
  }

  Future<bool> openSystemStorageSettings() async {
    try {
      return await _bridge.openSystemStorageSettings();
    } catch (e) {
      _errorMessage = 'Could not open system storage settings: $e';
      notifyListeners();
      return false;
    }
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
    if (unitIdx == 0) return '${bytes.toString()} B';
    if (unitIdx <= 1) return '${value.toStringAsFixed(0)} ${units[unitIdx]}';
    return '${value.toStringAsFixed(1)} ${units[unitIdx]}';
  }
}

class _ScanIsolateRequest {
  const _ScanIsolateRequest({
    required this.replyPort,
    required this.rootPath,
  });

  final SendPort replyPort;
  final String rootPath;
}

Future<void> _cleanerScanIsolateMain(_ScanIsolateRequest request) async {
  var cancelled = false;
  final cancelPort = ReceivePort();
  cancelPort.listen((_) {
    cancelled = true;
  });
  request.replyPort.send(cancelPort.sendPort);

  final sw = Stopwatch()..start();
  try {
    void sendProgress(String phase, int count) {
      request.replyPort.send({
        'type': 'progress',
        'phase': phase,
        'count': count,
      });
    }

    final junkOut = JunkAndClutterScanner().scanSync(
      request.rootPath,
      isCancelled: () => cancelled,
      onProgress: sendProgress,
    );
    if (cancelled) {
      cancelPort.close();
      return;
    }

    final duplicateGroups = await GlobalDuplicateScanner().scan(
      request.rootPath,
      isCancelled: () => cancelled,
      onProgress: sendProgress,
    );
    if (cancelled) {
      cancelPort.close();
      return;
    }

    final largeFiles = LargeFilesScanner().scanSync(
      request.rootPath,
      thresholdBytes: _kMinSelectableLargeThresholdBytes,
      isCancelled: () => cancelled,
      onProgress: sendProgress,
    );
    if (cancelled) {
      cancelPort.close();
      return;
    }

    final whatsappBuckets = WhatsAppMediaScanner().scanSync(
      request.rootPath,
      isCancelled: () => cancelled,
      onProgress: sendProgress,
    );
    if (cancelled) {
      cancelPort.close();
      return;
    }

    sw.stop();
    final scannedSum =
        junkOut.categoryBytes.values.fold<int>(0, (s, v) => s + v);
    final result = CleanScanResult(
      scannedAt: DateTime.now(),
      scanDuration: sw.elapsed,
      breakdown: StorageBreakdown(
        totalBytes: scannedSum,
        freeBytes: 0,
        usedBytes: scannedSum,
        categoryBytes: junkOut.categoryBytes,
      ),
      junkItems: junkOut.junkItems,
      apkItems: junkOut.apkItems,
      emptyFolders: junkOut.emptyFolders,
      duplicateGroups: duplicateGroups,
      largeFiles: largeFiles,
      whatsappBuckets: whatsappBuckets,
    );
    request.replyPort.send({'type': 'done', 'result': result});
  } catch (e) {
    request.replyPort.send({'type': 'error', 'error': e.toString()});
  } finally {
    cancelPort.close();
  }
}

class _DeleteIsolateRequest {
  const _DeleteIsolateRequest({
    required this.replyPort,
    required this.items,
  });

  final SendPort replyPort;
  final List<CleanableItem> items;
}

Future<void> _cleanerDeleteIsolateMain(_DeleteIsolateRequest request) async {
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
