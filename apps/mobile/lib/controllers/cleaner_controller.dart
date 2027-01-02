import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

const int _kMinSelectableLargeThresholdBytes = 25 * 1024 * 1024;
const int kDefaultLargeFileThresholdBytes = 50 * 1024 * 1024;
const int kCompressibleVideoMinBytes = 15 * 1024 * 1024;
const int kCompressiblePhotoMinBytes = 2 * 1024 * 1024;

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
    Future<FolderSpaceScanResult> Function(
      String rootPath,
      void Function(String phase, int scannedCount) onProgress,
      bool Function() isCancelled,
    )? customSpaceAnalyzer,
    Future<PhotoQualityScanResult> Function(
      String rootPath,
      void Function(String phase, int analyzed, int total) onProgress,
      bool Function() isCancelled,
    )? customPhotoQualityAnalyzer,
    Future<CompressionResult> Function(
      String sourcePath,
      CompressionPreset preset,
      CompressionOutputFormat outputFormat,
      CompressionSaveMode saveMode,
    )? customImageCompressor,
    Future<CompressionResult> Function(
      String sourcePath,
      CompressionPreset preset,
      CompressionSaveMode saveMode,
    )? customVideoCompressor,
    String? swipeReviewedFilePath,
    this.onCleanupRecorded,
  })  : _bridge = storageBridge ?? AndroidStorageBridge(),
        _scanRunner = customScanner,
        _deleteRunner = customExecutor,
        _spaceRunner = customSpaceAnalyzer,
        _photoAnalyzerRunner = customPhotoQualityAnalyzer,
        _imageCompressorRunner = customImageCompressor,
        _videoCompressorRunner = customVideoCompressor,
        _swipeCheckpointStore = swipeReviewedFilePath != null
            ? SwipeCheckpointStore(filePath: swipeReviewedFilePath)
            : null;

  final AndroidStorageBridge _bridge;
  final String Function() storageRootProvider;
  final Future<CleanScanResult> Function(
    String rootPath,
    void Function(String phase, int scannedCount) onProgress,
    bool Function() isCancelled,
  )? _scanRunner;
  final Future<CleanExecutionReport> Function(List<CleanableItem> items)?
      _deleteRunner;
  final Future<FolderSpaceScanResult> Function(
    String rootPath,
    void Function(String phase, int scannedCount) onProgress,
    bool Function() isCancelled,
  )? _spaceRunner;
  final Future<PhotoQualityScanResult> Function(
    String rootPath,
    void Function(String phase, int analyzed, int total) onProgress,
    bool Function() isCancelled,
  )? _photoAnalyzerRunner;
  final Future<CompressionResult> Function(
    String sourcePath,
    CompressionPreset preset,
    CompressionOutputFormat outputFormat,
    CompressionSaveMode saveMode,
  )? _imageCompressorRunner;
  final Future<CompressionResult> Function(
    String sourcePath,
    CompressionPreset preset,
    CompressionSaveMode saveMode,
  )? _videoCompressorRunner;
  final SwipeCheckpointStore? _swipeCheckpointStore;
  final Future<void> Function(
    int deletedCount,
    int reclaimedBytes,
    List<String> namesPreview,
  )? onCleanupRecorded;

  StorageVolumeStats? _volumeStats;
  CleanScanResult? _rawScanResult;
  FolderSpaceScanResult? _folderSpaceResult;
  PhotoQualityScanResult? _rawPhotoQualityResult;
  SwipeScanResult? _swipeScanResult;
  Set<String> _swipeReviewedKeys = <String>{};
  bool _swipeCheckpointsLoaded = false;
  bool _isScanningSwipe = false;
  String _swipeScanPhase = '';
  List<CleanableItem>? _compressibleVideos;
  List<CleanableItem>? _compressiblePhotos;
  BlurSensitivity _blurSensitivity = BlurSensitivity.balanced;
  int _largeFileThresholdBytes = kDefaultLargeFileThresholdBytes;
  int photoBatchSize = 40;
  int gridCacheWidth = 320;
  int swipeImageMaxDimension = 1440;

  final Set<String> _selectedPaths = <String>{};
  bool _protectOldestDuplicate = true;

  bool _isScanning = false;
  bool _isAnalyzingSpace = false;
  bool _isAnalyzingPhotos = false;
  bool _isLoadingCompressible = false;
  bool _isCompressing = false;
  bool _isDeleting = false;
  bool _cancelRequested = false;
  bool _spaceCancelRequested = false;
  bool _photoCancelRequested = false;
  bool _compressionCancelRequested = false;
  String _scanPhase = '';
  String _spaceScanPhase = '';
  String _photoScanPhase = '';
  int _filesScanned = 0;
  int _spaceScannedFiles = 0;
  int _photoAnalyzedCount = 0;
  int _photoTotalCount = 0;
  int _deleteProcessedCount = 0;
  int _deleteTotalCount = 0;
  int _deleteReclaimedBytesSoFar = 0;
  String _deleteCurrentFile = '';
  String? _errorMessage;
  String? _lastNotice;
  SendPort? _activeCancelPort;
  SendPort? _spaceCancelPort;

  StorageVolumeStats? get volumeStats => _volumeStats;
  FolderSpaceScanResult? get folderSpaceResult => _folderSpaceResult;
  BlurSensitivity get blurSensitivity => _blurSensitivity;
  bool get isAnalyzingPhotos => _isAnalyzingPhotos;
  String get photoScanPhase => _photoScanPhase;
  int get photoAnalyzedCount => _photoAnalyzedCount;
  int get photoTotalCount => _photoTotalCount;
  bool get isLoadingCompressible => _isLoadingCompressible;
  bool get isCompressing => _isCompressing;
  SwipeScanResult? get swipeScanResult => _swipeScanResult;
  Set<String> get swipeReviewedKeys => Set<String>.unmodifiable(_swipeReviewedKeys);
  bool get isScanningSwipe => _isScanningSwipe;
  String get swipeScanPhase => _swipeScanPhase;
  List<CleanableItem> get compressibleVideos =>
      _compressibleVideos ?? const [];
  List<CleanableItem> get compressiblePhotos =>
      _compressiblePhotos ?? const [];

  PhotoQualityScanResult? get photoQualityResult {
    final raw = _rawPhotoQualityResult;
    if (raw == null) return null;
    if (raw.allFingerprints.isEmpty) return raw;
    final filteredBlurry = BlurryPhotoFilter(
      blurThreshold: _blurSensitivity.threshold,
    ).filter(raw.allFingerprints);
    final blurryBytes = filteredBlurry.fold<int>(
      0,
      (sum, item) => sum + item.sizeBytes,
    );
    return PhotoQualityScanResult(
      similarGroups: raw.similarGroups,
      blurryPhotos: filteredBlurry,
      totalAnalyzedCount: raw.totalAnalyzedCount,
      scanDuration: raw.scanDuration,
      totalSimilarReclaimableBytes: raw.totalSimilarReclaimableBytes,
      totalBlurryBytes: blurryBytes,
      allFingerprints: raw.allFingerprints,
    );
  }
  int get largeFileThresholdBytes => _largeFileThresholdBytes;
  bool get isScanning => _isScanning;
  bool get isAnalyzingSpace => _isAnalyzingSpace;
  bool get isDeleting => _isDeleting;
  String get scanPhase => _scanPhase;
  String get spaceScanPhase => _spaceScanPhase;
  int get filesScanned => _filesScanned;
  int get spaceScannedFiles => _spaceScannedFiles;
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
      screenshotScan: raw.screenshotScan,
      redundantArchiveScan: raw.redundantArchiveScan,
      appMediaScan: raw.appMediaScan,
    );
  }

  ScreenshotScanResult? get screenshotScan => scanResult?.screenshotScan;
  RedundantArchiveScanResult? get redundantArchiveScan =>
      scanResult?.redundantArchiveScan;
  AppMediaScanResult? get appMediaScan => scanResult?.appMediaScan;

  Future<OpenFileResult> openFileWith(String path, {String? mimeType}) {
    return _bridge.openFileWith(path, mimeType: mimeType);
  }

  Future<VideoThumbnailResult?> getVideoThumbnail(
    String path, {
    int maxSize = 320,
  }) {
    return _bridge.getVideoThumbnail(path, maxSize: maxSize);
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
          // Notify MediaStore without blocking the Deleting HUD on MediaProvider IPC.
          unawaited(
            _bridge.notifyFilesDeleted(filePathsOnly).catchError((_) => 0),
          );
        }
        if (report.deletedCount > 0 && onCleanupRecorded != null) {
          unawaited(
            onCleanupRecorded!(
              report.deletedCount,
              report.reclaimedBytes,
              itemsToDelete
                  .where((e) => deletedSet.contains(e.path))
                  .map((e) => e.name)
                  .take(5)
                  .toList(),
            ),
          );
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
    final deletedNorm = {
      for (final raw in deleted) p.posix.normalize(raw.replaceAll('\\', '/')),
    };
    bool isDeletedPath(String path) =>
        deleted.contains(path) ||
        deletedNorm.contains(p.posix.normalize(path.replaceAll('\\', '/')));

    _selectedPaths.removeWhere(isDeletedPath);
    final raw = _rawScanResult;
    if (raw != null) {
      final newJunk = raw.junkItems
          .where((e) => !isDeletedPath(e.path))
          .toList(growable: false);
      final newApks = raw.apkItems
          .where((e) => !isDeletedPath(e.path))
          .toList(growable: false);
      final newEmpty = raw.emptyFolders
          .where((e) => !isDeletedPath(e.path))
          .toList(growable: false);
      final newLarge = raw.largeFiles
          .where((e) => !isDeletedPath(e.path))
          .toList(growable: false);

      final newGroups = <DuplicateGroup>[];
      for (final group in raw.duplicateGroups) {
        final remaining = group.files
            .where((e) => !isDeletedPath(e.path))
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
            .where((e) => !isDeletedPath(e.path))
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
        screenshotScan: raw.screenshotScan?.removeDeletedPaths(deleted),
        redundantArchiveScan:
            raw.redundantArchiveScan?.removeDeletedPaths(deleted),
        appMediaScan: raw.appMediaScan?.removeDeletedPaths(deleted),
      );
    }

    _folderSpaceResult = _folderSpaceResult?.removeDeletedPaths(deleted);
    _rawPhotoQualityResult =
        _rawPhotoQualityResult?.removeDeletedPaths(deleted);
    if (_compressibleVideos != null) {
      _compressibleVideos = _compressibleVideos!
          .where((e) => !isDeletedPath(e.path))
          .toList(growable: false);
    }
    if (_compressiblePhotos != null) {
      _compressiblePhotos = _compressiblePhotos!
          .where((e) => !isDeletedPath(e.path))
          .toList(growable: false);
    }
    if (_swipeReviewedKeys.isNotEmpty) {
      final beforeCount = _swipeReviewedKeys.length;
      _swipeReviewedKeys.removeWhere((k) {
        final sep = k.indexOf('|');
        final keyPath = sep >= 0 ? k.substring(0, sep) : k;
        return isDeletedPath(keyPath);
      });
      if (_swipeReviewedKeys.length != beforeCount) {
        unawaited(
          _swipeCheckpointStore?.save(_swipeReviewedKeys) ?? Future<void>.value(),
        );
      }
    }
    final swipe = _swipeScanResult;
    if (swipe != null) {
      final remainingPhotos = swipe.allPhotos
          .where((e) => !isDeletedPath(e.path))
          .toList(growable: false);
      _swipeScanResult = SwipePhotoScanner.buildResultFromPhotos(
        remainingPhotos,
        reviewedKeys: _swipeReviewedKeys,
        scanDuration: swipe.scanDuration,
      );
    }
    _bridge.evictVideoThumbnailCache(deleted);
  }

  /// Syncs deletions performed outside [CleanerController] (e.g. from the File
  /// Details sheet opened inside Folder Space Analyzer).
  Future<void> recordExternalDeletedPaths(Set<String> deleted) async {
    if (deleted.isEmpty) return;
    _pruneDeletedPaths(deleted);
    await refreshStorageStats();
    notifyListeners();
  }

  void selectScreenshotsOlderThan30Days() {
    final scan = screenshotScan;
    if (scan == null) return;
    for (final item in scan.items) {
      if (item.ageBucket == ScreenshotAgeBucket.days30To90 ||
          item.ageBucket == ScreenshotAgeBucket.olderThan90Days) {
        _selectedPaths.add(item.path);
      }
    }
    _lastNotice = null;
    notifyListeners();
  }

  void selectExactRedundantArchives() {
    final scan = redundantArchiveScan;
    if (scan == null) return;
    for (final item in scan.items) {
      if (item.confidence == ArchiveMatchConfidence.exact) {
        _selectedPaths.add(item.archivePath);
      } else {
        _selectedPaths.remove(item.archivePath);
      }
    }
    _lastNotice = null;
    notifyListeners();
  }

  Future<void> analyzeFolderSpace({bool forceRefresh = false}) async {
    if (_isAnalyzingSpace) return;
    if (!forceRefresh && _folderSpaceResult != null) return;

    _isAnalyzingSpace = true;
    _spaceCancelRequested = false;
    _spaceScanPhase = 'Analyzing folder space...';
    _spaceScannedFiles = 0;
    notifyListeners();

    await refreshStorageStats();
    final rootPath = storageRootProvider();

    try {
      final result = _spaceRunner != null
          ? await _spaceRunner(
              rootPath,
              (phase, count) {
                _spaceScanPhase = phase;
                _spaceScannedFiles = count;
                notifyListeners();
              },
              () => _spaceCancelRequested,
            )
          : await _runSpaceAnalysisInIsolate(rootPath);
      if (!_spaceCancelRequested) {
        _folderSpaceResult = result;
      }
    } catch (e) {
      if (!_spaceCancelRequested) {
        _errorMessage = 'Folder space analysis failed: $e';
      }
    } finally {
      _isAnalyzingSpace = false;
      _spaceCancelPort = null;
      _spaceScanPhase = '';
      notifyListeners();
    }
  }

  void cancelSpaceAnalysis() {
    if (!_isAnalyzingSpace) return;
    _spaceCancelRequested = true;
    _spaceCancelPort?.send(true);
    _spaceScanPhase = 'Cancelling...';
    notifyListeners();
  }

  // ---- Similar & Blurry Photo Quality Finder ----

  void setBlurSensitivity(BlurSensitivity sensitivity) {
    if (_blurSensitivity == sensitivity) return;
    _blurSensitivity = sensitivity;
    notifyListeners();
  }

  void selectAllSimilarNonBest() {
    final result = photoQualityResult;
    if (result == null) return;
    for (final group in result.similarGroups) {
      _selectedPaths.remove(group.bestShot.path);
      for (final photo in group.nonBestPhotos) {
        _selectedPaths.add(photo.path);
      }
    }
    _lastNotice = null;
    notifyListeners();
  }

  void keepBestForCluster(SimilarPhotoGroup group) {
    _selectedPaths.remove(group.bestShot.path);
    for (final photo in group.nonBestPhotos) {
      _selectedPaths.add(photo.path);
    }
    _lastNotice = null;
    notifyListeners();
  }

  Future<void> scanPhotoQuality({bool forceRefresh = false}) async {
    if (_isAnalyzingPhotos) return;
    if (!forceRefresh && _rawPhotoQualityResult != null) return;

    _isAnalyzingPhotos = true;
    _photoCancelRequested = false;
    _photoScanPhase = 'Finding photos...';
    _photoAnalyzedCount = 0;
    _photoTotalCount = 0;
    _errorMessage = null;
    notifyListeners();

    final rootPath = storageRootProvider();
    final sw = Stopwatch()..start();

    try {
      if (_photoAnalyzerRunner != null) {
        final result = await _photoAnalyzerRunner(
          rootPath,
          (phase, analyzed, total) {
            _photoScanPhase = phase;
            _photoAnalyzedCount = analyzed;
            _photoTotalCount = total;
            notifyListeners();
          },
          () => _photoCancelRequested,
        );
        if (!_photoCancelRequested) {
          _rawPhotoQualityResult = result;
        }
        return;
      }

      final paths = await _collectPhotoPathsInIsolate(rootPath);
      if (_photoCancelRequested) return;

      _photoTotalCount = paths.length;
      _photoScanPhase = paths.isEmpty
          ? 'No photos found'
          : 'Analyzing ${paths.length} photos...';
      notifyListeners();

      final fingerprints = <PhotoFingerprint>[];
      final batchSize = photoBatchSize.clamp(10, 60);
      for (var i = 0; i < paths.length; i += batchSize) {
        if (_photoCancelRequested) return;
        final end = (i + batchSize) > paths.length ? paths.length : i + batchSize;
        final batch = paths.sublist(i, end);
        final decoded = await _bridge.analyzePhotosBatch(batch);
        fingerprints.addAll(decoded);
        _photoAnalyzedCount = end;
        notifyListeners();
      }
      if (_photoCancelRequested) return;

      _photoScanPhase = 'Clustering similar shots...';
      notifyListeners();

      final elapsed = sw.elapsed;
      final analyzed = await _analyzePhotosInIsolate(fingerprints, elapsed);
      if (!_photoCancelRequested) {
        _rawPhotoQualityResult = analyzed;
      }
    } catch (e) {
      if (!_photoCancelRequested) {
        _errorMessage = 'Photo analysis failed: $e';
      }
    } finally {
      _isAnalyzingPhotos = false;
      _photoScanPhase = '';
      notifyListeners();
    }
  }

  void cancelPhotoQualityScan() {
    if (!_isAnalyzingPhotos) return;
    _photoCancelRequested = true;
    _photoScanPhase = 'Cancelling...';
    notifyListeners();
  }

  // ---- On-Device Image & Video Compression ----

  Future<void> loadCompressibleMediaCandidates({bool forceRefresh = false}) async {
    if (_isLoadingCompressible) return;
    if (!forceRefresh &&
        _compressibleVideos != null &&
        _compressiblePhotos != null) {
      return;
    }

    _isLoadingCompressible = true;
    notifyListeners();

    final rootPath = storageRootProvider();
    try {
      final collected = await _collectCompressibleInIsolate(rootPath);
      _compressibleVideos = collected.videos;
      _compressiblePhotos = collected.photos;
    } catch (e) {
      _errorMessage = 'Could not scan media files: $e';
    } finally {
      _isLoadingCompressible = false;
      notifyListeners();
    }
  }

  Future<CompressionBatchReport> compressMediaBatch({
    required List<CleanableItem> items,
    required CompressionPreset preset,
    CompressionOutputFormat imageFormat = CompressionOutputFormat.keepOriginal,
    CompressionSaveMode saveMode = CompressionSaveMode.saveCopy,
    void Function(
      int completedCount,
      int totalCount,
      int currentItemPercent,
      String currentFileName,
    )? onProgress,
  }) async {
    if (_isCompressing || items.isEmpty) {
      return const CompressionBatchReport([]);
    }

    _isCompressing = true;
    _compressionCancelRequested = false;
    notifyListeners();

    final results = <CompressionResult>[];
    String? activeVideoPath;
    var completed = 0;

    StreamSubscription<VideoCompressionProgress>? progressSub;
    try {
      final hasVideo = items.any((e) => AppMediaScanner.isVideoPath(e.path));
      if (_videoCompressorRunner == null && hasVideo) {
        progressSub = _bridge.videoCompressionProgressStream.listen(
          (event) {
            final currentPath = activeVideoPath;
            if (currentPath != null && event.sourcePath == currentPath) {
              onProgress?.call(
                completed,
                items.length,
                event.progressPercent.clamp(0, 100),
                p.basename(currentPath),
              );
            }
          },
          onError: (_) {},
        );
      }

      for (final item in items) {
        if (_compressionCancelRequested) break;
        final isVideo = AppMediaScanner.isVideoPath(item.path);
        activeVideoPath = isVideo ? item.path : null;
        onProgress?.call(completed, items.length, 0, item.name);

        CompressionResult res;
        if (isVideo) {
          res = _videoCompressorRunner != null
              ? await _videoCompressorRunner(item.path, preset, saveMode)
              : await _bridge.compressVideo(
                  sourcePath: item.path,
                  preset: preset,
                  saveMode: saveMode,
                );
        } else {
          res = _imageCompressorRunner != null
              ? await _imageCompressorRunner(
                  item.path,
                  preset,
                  imageFormat,
                  saveMode,
                )
              : await _bridge.compressImage(
                  sourcePath: item.path,
                  preset: preset,
                  outputFormat: imageFormat,
                  saveMode: saveMode,
                );
        }

        results.add(res);
        completed++;
        activeVideoPath = null;
        onProgress?.call(completed, items.length, 100, item.name);
      }

      // Sync cached lists cleanly when originals were replaced or resized.
      final replacedOriginalPaths = <String>{
        for (final r in results)
          if (r.succeeded && saveMode == CompressionSaveMode.replaceOriginal)
            r.sourcePath,
      };
      if (replacedOriginalPaths.isNotEmpty) {
        _bridge.evictVideoThumbnailCache(replacedOriginalPaths);
        // Refresh compressible sizes/entries in background on next open.
        _compressibleVideos = null;
        _compressiblePhotos = null;
      } else if (results.any((r) => r.succeeded)) {
        _compressibleVideos = null;
        _compressiblePhotos = null;
      }
      await refreshStorageStats();
      return CompressionBatchReport(results);
    } finally {
      try {
        await progressSub?.cancel();
      } catch (_) {
        // Ignore platform EventChannel cancel errors in headless tests.
      }
      _isCompressing = false;
      notifyListeners();
    }
  }

  Future<void> cancelCompression() async {
    _compressionCancelRequested = true;
    try {
      await _bridge.cancelVideoCompression();
    } catch (_) {
      // Ignore if running in mock/image pass.
    }
  }

  // ---- Swipe Clean Photo Triage ----

  Future<void> ensureSwipeCheckpointsLoaded() async {
    if (_swipeCheckpointsLoaded) return;
    _swipeCheckpointsLoaded = true;
    final store = _swipeCheckpointStore;
    if (store != null) {
      _swipeReviewedKeys = await store.load();
    }
  }

  Future<void> scanSwipePhotos({bool forceRefresh = false}) async {
    if (_isScanningSwipe) return;
    if (!forceRefresh && _swipeScanResult != null) return;

    _isScanningSwipe = true;
    _swipeScanPhase = 'Scanning photos by album...';
    notifyListeners();

    try {
      await ensureSwipeCheckpointsLoaded();
      final rootPath = storageRootProvider();
      _swipeScanResult = await _scanSwipePhotosInIsolate(
        rootPath,
        Set<String>.from(_swipeReviewedKeys),
      );
    } catch (e) {
      _errorMessage = 'Swipe photo scan failed: $e';
    } finally {
      _isScanningSwipe = false;
      _swipeScanPhase = '';
      notifyListeners();
    }
  }

  void markSwipePhotoReviewed(String checkpointKey) {
    if (_swipeReviewedKeys.add(checkpointKey)) {
      _rebuildSwipeScanInMemory();
      unawaited(
        _swipeCheckpointStore?.save(_swipeReviewedKeys) ?? Future<void>.value(),
      );
    }
  }

  void unmarkSwipePhotoReviewed(String checkpointKey) {
    if (_swipeReviewedKeys.remove(checkpointKey)) {
      _rebuildSwipeScanInMemory();
      unawaited(
        _swipeCheckpointStore?.save(_swipeReviewedKeys) ?? Future<void>.value(),
      );
    }
  }

  void resetSwipeBucketProgress(SwipeBucket bucket) {
    var removed = false;
    for (final item in bucket.items) {
      if (_swipeReviewedKeys.remove(item.checkpointKey)) {
        removed = true;
      }
    }
    if (!removed) return;
    _rebuildSwipeScanInMemory();
    unawaited(
      _swipeCheckpointStore?.save(_swipeReviewedKeys) ?? Future<void>.value(),
    );
    notifyListeners();
  }

  void _rebuildSwipeScanInMemory() {
    final current = _swipeScanResult;
    if (current == null) return;
    _swipeScanResult = SwipePhotoScanner.buildResultFromPhotos(
      current.allPhotos,
      reviewedKeys: _swipeReviewedKeys,
      scanDuration: current.scanDuration,
    );
  }

  Future<FolderSpaceScanResult> _runSpaceAnalysisInIsolate(
    String rootPath,
  ) async {
    final receivePort = ReceivePort();
    final completer = Completer<FolderSpaceScanResult>();
    Isolate? isolate;

    late final StreamSubscription<dynamic> sub;
    sub = receivePort.listen((message) {
      if (message is SendPort) {
        _spaceCancelPort = message;
        if (_spaceCancelRequested) {
          message.send(true);
        }
        return;
      }
      if (message is Map<dynamic, dynamic>) {
        final type = message['type'];
        if (type == 'progress') {
          _spaceScanPhase = (message['phase'] as String?) ?? '';
          _spaceScannedFiles = (message['count'] as int?) ?? 0;
          notifyListeners();
        } else if (type == 'done') {
          if (!completer.isCompleted) {
            completer.complete(message['result'] as FolderSpaceScanResult);
          }
        } else if (type == 'error') {
          if (!completer.isCompleted) {
            completer.completeError(
              StateError((message['error'] as String?) ?? 'Analysis failed'),
            );
          }
        }
      }
    });

    try {
      isolate = await Isolate.spawn<_ScanIsolateRequest>(
        _folderSpaceIsolateMain,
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

  Future<bool> openSystemStorageSettings() async {
    try {
      return await _bridge.openSystemStorageSettings();
    } catch (e) {
      _errorMessage = 'Could not open system storage settings: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateSwipeGestureExclusionRects(
    List<({int left, int top, int right, int bottom})> rects,
  ) {
    return _bridge.setSwipeGestureExclusionRects(rects);
  }

  static String formatCount(int count) {
    final negative = count < 0;
    final digits = count.abs().toString();
    if (digits.length <= 3) return negative ? '-$digits' : digits;
    final buf = StringBuffer();
    if (negative) buf.write('-');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return buf.toString();
  }

  static String pluralize(int count, String singular, [String? plural]) {
    final word = count == 1 ? singular : (plural ?? '${singular}s');
    return '${formatCount(count)} $word';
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
  final progressThrottleSw = Stopwatch()..start();
  try {
    void sendProgress(String phase, int count) {
      if (progressThrottleSw.elapsedMilliseconds < 85) return;
      progressThrottleSw.reset();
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

    final screenshotScan = ScreenshotScanner().scanSync(
      request.rootPath,
      isCancelled: () => cancelled,
      onProgress: sendProgress,
    );
    if (cancelled) {
      cancelPort.close();
      return;
    }

    final redundantArchiveScan = RedundantArchiveScanner().scanSync(
      request.rootPath,
      isCancelled: () => cancelled,
      onProgress: sendProgress,
    );
    if (cancelled) {
      cancelPort.close();
      return;
    }

    final appMediaScan = AppMediaScanner().scanSync(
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
      screenshotScan: screenshotScan,
      redundantArchiveScan: redundantArchiveScan,
      appMediaScan: appMediaScan,
    );
    request.replyPort.send({'type': 'done', 'result': result});
  } catch (e) {
    request.replyPort.send({'type': 'error', 'error': e.toString()});
  } finally {
    cancelPort.close();
  }
}

Future<void> _folderSpaceIsolateMain(_ScanIsolateRequest request) async {
  var cancelled = false;
  final cancelPort = ReceivePort();
  cancelPort.listen((_) {
    cancelled = true;
  });
  request.replyPort.send(cancelPort.sendPort);

  final progressThrottleSw = Stopwatch()..start();
  try {
    final result = FolderSpaceAnalyzer().analyzeSync(
      request.rootPath,
      rootDisplayName: 'Storage',
      isCancelled: () => cancelled,
      onProgress: (phase, count) {
        if (progressThrottleSw.elapsedMilliseconds < 85) return;
        progressThrottleSw.reset();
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

class _DeleteIsolateRequest {
  const _DeleteIsolateRequest({
    required this.replyPort,
    required this.items,
  });

  final SendPort replyPort;
  final List<CleanableItem> items;
}

Future<void> _cleanerDeleteIsolateMain(_DeleteIsolateRequest request) async {
  final throttleSw = Stopwatch()..start();
  try {
    final report = SafeCleanerExecutor().executeSync(
      request.items,
      onProgress: (deletedSoFar, totalCount, fileName, reclaimedBytes) {
        if (deletedSoFar >= totalCount ||
            throttleSw.elapsedMilliseconds >= 40) {
          throttleSw.reset();
          request.replyPort.send({
            'type': 'progress',
            'deleted': deletedSoFar,
            'total': totalCount,
            'file': fileName,
            'bytes': reclaimedBytes,
          });
        }
      },
    );
    request.replyPort.send({'type': 'done', 'report': report});
  } catch (e) {
    request.replyPort.send({'type': 'error', 'error': e.toString()});
  }
}

class _CollectedMediaPair {
  const _CollectedMediaPair({
    required this.videos,
    required this.photos,
  });

  final List<CleanableItem> videos;
  final List<CleanableItem> photos;
}

_CollectedMediaPair _collectCompressibleCandidatesSync(String rootPath) {
  final seen = <String>{};
  final videos = <CleanableItem>[];
  final photos = <CleanableItem>[];
  final guard = const CleanerGuard();

  void scanDir(Directory dir, int depth) {
    if (depth > 6 || CleanerGuard.isProtectedPath(dir.path)) return;
    if (!dir.existsSync()) return;
    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }

    for (final entity in entries) {
      if (CleanerGuard.isProtectedPath(entity.path)) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.') || name.startsWith('.trashed-')) continue;

      FileStat stat;
      try {
        stat = entity.statSync();
      } on FileSystemException {
        continue;
      }

      if (stat.type == FileSystemEntityType.link) continue;
      if (stat.type == FileSystemEntityType.directory) {
        scanDir(Directory(entity.path), depth + 1);
        continue;
      }
      if (stat.type != FileSystemEntityType.file) continue;
      if (guard.isTooRecent(stat.modified.toUtc())) continue;

      final isVideo = AppMediaScanner.isVideoPath(entity.path);
      final isPhoto = AppMediaScanner.isImagePath(entity.path);
      if (!isVideo && !isPhoto) continue;
      if (isVideo && stat.size < kCompressibleVideoMinBytes) continue;
      if (isPhoto && stat.size < kCompressiblePhotoMinBytes) continue;

      String canon;
      try {
        canon = File(entity.path).resolveSymbolicLinksSync();
      } on FileSystemException {
        canon = p.posix.normalize(entity.path.replaceAll('\\', '/'));
      }
      if (!seen.add(canon)) continue;

      final item = CleanableItem(
        path: entity.path,
        name: name,
        sizeBytes: stat.size,
        modifiedAt: stat.modified.toUtc(),
        category: CleanCategory.largeFiles,
        reason: isVideo ? 'Heavy video' : 'Heavy photo',
      );
      if (isVideo) {
        videos.add(item);
      } else {
        photos.add(item);
      }
    }
  }

  for (final sub in const [
    'DCIM',
    'Movies',
    'Pictures',
    'Download',
    'Downloads',
    'WhatsApp',
    'Telegram',
  ]) {
    scanDir(Directory(p.join(rootPath, sub)), 0);
  }
  final waMedia = Directory(
    p.joinAll([rootPath, 'Android', 'media', 'com.whatsapp', 'WhatsApp', 'Media']),
  );
  if (waMedia.existsSync()) {
    scanDir(waMedia, 0);
  }

  videos.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
  photos.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
  return _CollectedMediaPair(
    videos: List<CleanableItem>.unmodifiable(videos),
    photos: List<CleanableItem>.unmodifiable(photos),
  );
}

Future<List<String>> _collectPhotoPathsInIsolate(String rootPath) =>
    Isolate.run(() => PhotoCandidateCollector().collectPathsSync(rootPath));

Future<PhotoQualityScanResult> _analyzePhotosInIsolate(
  List<PhotoFingerprint> fingerprints,
  Duration scanDuration,
) =>
    Isolate.run(
      () => const PhotoQualityAnalyzer().analyze(
        fingerprints,
        scanDuration: scanDuration,
      ),
    );

Future<_CollectedMediaPair> _collectCompressibleInIsolate(String rootPath) =>
    Isolate.run(() => _collectCompressibleCandidatesSync(rootPath));

Future<SwipeScanResult> _scanSwipePhotosInIsolate(
  String rootPath,
  Set<String> reviewedKeys,
) =>
    Isolate.run(
      () => SwipePhotoScanner().scanSync(
        rootPath,
        reviewedKeys: reviewedKeys,
      ),
    );
