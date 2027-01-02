import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ordo_core/ordo_core.dart';

class StandardDirectoryEntry {
  const StandardDirectoryEntry({
    required this.id,
    required this.name,
    required this.path,
    required this.exists,
  });

  final String id;
  final String name;
  final String path;
  final bool exists;

  factory StandardDirectoryEntry.fromMap(Map<dynamic, dynamic> map) {
    return StandardDirectoryEntry(
      id: (map['id'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'Folder',
      path: (map['path'] as String?) ?? '/storage/emulated/0',
      exists: (map['exists'] as bool?) ?? false,
    );
  }
}

class StorageVolumeStats {
  const StorageVolumeStats({
    required this.totalBytes,
    required this.availableBytes,
    required this.usedBytes,
  });

  final int totalBytes;
  final int availableBytes;
  final int usedBytes;

  factory StorageVolumeStats.fromMap(Map<dynamic, dynamic> map) {
    final total = (map['totalBytes'] as num?)?.toInt() ?? 0;
    final available = (map['availableBytes'] as num?)?.toInt() ?? 0;
    final used = (map['usedBytes'] as num?)?.toInt() ??
        (total - available).clamp(0, total);
    return StorageVolumeStats(
      totalBytes: total,
      availableBytes: available,
      usedBytes: used,
    );
  }
}

/// Validates cloud endpoints on Android where cleartext HTTP traffic is disabled
/// via `network_security_config.xml`.
String? validateHttpsEndpointUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) {
    return 'Endpoint URL cannot be empty.';
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.trim().isEmpty) {
    return 'Enter a valid HTTPS URL (e.g. https://api.openai.com/v1).';
  }
  if (uri.scheme.toLowerCase() != 'https') {
    return 'Cleartext HTTP is disabled on Android. Use https:// instead.';
  }
  return null;
}

class VideoThumbnailResult {
  const VideoThumbnailResult({
    required this.thumbPath,
    required this.durationMs,
  });

  final String thumbPath;
  final int durationMs;

  factory VideoThumbnailResult.fromMap(Map<dynamic, dynamic> map) {
    return VideoThumbnailResult(
      thumbPath: (map['thumbPath'] as String?) ?? '',
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class StorageVolumeEntry {
  const StorageVolumeEntry({
    required this.id,
    required this.label,
    required this.kind,
    required this.path,
    required this.isRemovable,
    required this.totalBytes,
    required this.availableBytes,
    required this.usedBytes,
  });

  final String id;
  final String label;
  final String kind; // internal | sd | usb
  final String path;
  final bool isRemovable;
  final int totalBytes;
  final int availableBytes;
  final int usedBytes;

  factory StorageVolumeEntry.fromMap(Map<dynamic, dynamic> map) {
    final total = (map['totalBytes'] as num?)?.toInt() ?? 0;
    final avail = (map['availableBytes'] as num?)?.toInt() ?? 0;
    final used = (map['usedBytes'] as num?)?.toInt() ??
        (total - avail).clamp(0, total);
    return StorageVolumeEntry(
      id: (map['id'] as String?) ?? '',
      label: (map['label'] as String?) ?? 'Storage',
      kind: (map['kind'] as String?) ?? 'internal',
      path: (map['path'] as String?) ?? '/storage/emulated/0',
      isRemovable: (map['isRemovable'] as bool?) ?? false,
      totalBytes: total,
      availableBytes: avail,
      usedBytes: used,
    );
  }
}

class PdfDocumentInfo {
  const PdfDocumentInfo({
    required this.ok,
    required this.pageCount,
    required this.firstPageAspectRatio,
    required this.isEncrypted,
    this.error,
  });

  final bool ok;
  final int pageCount;
  final double firstPageAspectRatio;
  final bool isEncrypted;
  final String? error;

  factory PdfDocumentInfo.fromMap(Map<dynamic, dynamic> map) {
    return PdfDocumentInfo(
      ok: (map['ok'] as bool?) ?? false,
      pageCount: (map['pageCount'] as num?)?.toInt() ?? 0,
      firstPageAspectRatio:
          (map['firstPageAspectRatio'] as num?)?.toDouble() ?? 0.75,
      isEncrypted: (map['isEncrypted'] as bool?) ?? false,
      error: map['error'] as String?,
    );
  }
}

class AudioPlaybackState {
  const AudioPlaybackState({
    required this.ok,
    required this.durationMs,
    required this.positionMs,
    required this.isPlaying,
    this.completed = false,
    this.error,
  });

  final bool ok;
  final int durationMs;
  final int positionMs;
  final bool isPlaying;
  final bool completed;
  final String? error;

  factory AudioPlaybackState.fromMap(Map<dynamic, dynamic> map) {
    return AudioPlaybackState(
      ok: (map['ok'] as bool?) ?? false,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      isPlaying: (map['isPlaying'] as bool?) ?? false,
      completed: (map['completed'] as bool?) ?? false,
      error: map['error'] as String?,
    );
  }
}

class OpenFileResult {
  const OpenFileResult({required this.opened, this.errorMessage});

  final bool opened;
  final String? errorMessage;
}

enum DevicePerformanceTier { low, standard, high }

class DevicePerformanceProfile {
  const DevicePerformanceProfile({
    required this.sdkInt,
    required this.totalRamMb,
    required this.isLowRamDevice,
    required this.supportsVulkan11,
    required this.tier,
  });

  final int sdkInt;
  final int totalRamMb;
  final bool isLowRamDevice;
  final bool supportsVulkan11;
  final DevicePerformanceTier tier;

  static const DevicePerformanceProfile standardFallback =
      DevicePerformanceProfile(
    sdkInt: 34,
    totalRamMb: 6144,
    isLowRamDevice: false,
    supportsVulkan11: true,
    tier: DevicePerformanceTier.standard,
  );

  int get imageCacheMaxEntries => switch (tier) {
        DevicePerformanceTier.low => 80,
        DevicePerformanceTier.standard => 150,
        DevicePerformanceTier.high => 250,
      };

  int get imageCacheMaxBytes => switch (tier) {
        DevicePerformanceTier.low => 40 << 20,
        DevicePerformanceTier.standard => 75 << 20,
        DevicePerformanceTier.high => 120 << 20,
      };

  int get gridCacheWidth => switch (tier) {
        DevicePerformanceTier.low => 220,
        DevicePerformanceTier.standard => 280,
        DevicePerformanceTier.high => 320,
      };

  int get swipeImageMaxDimension => switch (tier) {
        DevicePerformanceTier.low => 1080,
        DevicePerformanceTier.standard => 1280,
        DevicePerformanceTier.high => 1440,
      };

  int get photoBatchSize => switch (tier) {
        DevicePerformanceTier.low => 20,
        DevicePerformanceTier.standard => 30,
        DevicePerformanceTier.high => 40,
      };

  factory DevicePerformanceProfile.fromMap(Map<dynamic, dynamic> map) {
    final rawTier = map['tier'] as String? ?? 'standard';
    final tier = switch (rawTier) {
      'low' => DevicePerformanceTier.low,
      'high' => DevicePerformanceTier.high,
      _ => DevicePerformanceTier.standard,
    };
    return DevicePerformanceProfile(
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 34,
      totalRamMb: (map['totalRamMb'] as num?)?.toInt() ?? 6144,
      isLowRamDevice: (map['isLowRamDevice'] as bool?) ?? false,
      supportsVulkan11: (map['supportsVulkan11'] as bool?) ?? true,
      tier: tier,
    );
  }
}

class VideoCompressionProgress {
  const VideoCompressionProgress({
    required this.sourcePath,
    required this.progressPercent,
  });

  final String sourcePath;
  final int progressPercent;
}

/// Platform bridge to `OrdoAndroidPlugin` (`com.ordo.android/storage`).
class AndroidStorageBridge {
  AndroidStorageBridge({
    MethodChannel? channel,
    EventChannel? progressChannel,
  })  : _channel = channel ?? defaultChannel,
        _progressChannel = progressChannel ?? defaultProgressChannel;

  static const MethodChannel defaultChannel =
      MethodChannel('com.ordo.android/storage');
  static const EventChannel defaultProgressChannel =
      EventChannel('com.ordo.android/media_progress');

  final MethodChannel _channel;
  final EventChannel _progressChannel;
  final Map<String, VideoThumbnailResult?> _thumbMemoryCache = {};
  final Map<String, Future<VideoThumbnailResult?>> _inflightThumbs = {};
  DevicePerformanceProfile? _cachedProfile;

  Future<DevicePerformanceProfile> getDevicePerformanceProfile() async {
    final cached = _cachedProfile;
    if (cached != null) return cached;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getDevicePerformanceProfile',
      );
      final profile = raw != null
          ? DevicePerformanceProfile.fromMap(raw)
          : DevicePerformanceProfile.standardFallback;
      _cachedProfile = profile;
      return profile;
    } catch (_) {
      return DevicePerformanceProfile.standardFallback;
    }
  }

  Stream<VideoCompressionProgress> get videoCompressionProgressStream =>
      _progressChannel.receiveBroadcastStream().map((event) {
        final map = Map<dynamic, dynamic>.from(event as Map);
        return VideoCompressionProgress(
          sourcePath: map['sourcePath'] as String? ?? '',
          progressPercent: (map['progress'] as num? ?? 0).toInt(),
        );
      });

  Future<bool> hasAllFilesAccess() async {
    final granted = await _channel.invokeMethod<bool>('hasAllFilesAccess');
    return granted ?? false;
  }

  Future<bool> requestAllFilesAccess() async {
    final opened = await _channel.invokeMethod<bool>('requestAllFilesAccess');
    return opened ?? false;
  }

  Future<List<StandardDirectoryEntry>> getStandardDirectories() async {
    final raw = await _channel
        .invokeMethod<List<dynamic>>('getStandardDirectories');
    if (raw == null) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(StandardDirectoryEntry.fromMap)
        .toList(growable: false);
  }

  Future<int> scanMediaFiles(List<String> paths) async {
    return _invokeMediaPathMethod('scanMediaFiles', paths);
  }

  Future<int> notifyFilesDeleted(List<String> paths) async {
    return _invokeMediaPathMethod('notifyFilesDeleted', paths);
  }

  /// Syncs moved files with Android's MediaStore + MediaScanner: removes stale
  /// entries for `oldPath` and re-indexes `newPath` immediately so Gallery /
  /// File Manager never show 0-byte ghost or corrupted entries.
  Future<int> notifyFilesMoved(
    List<({String oldPath, String newPath})> moves,
  ) async {
    final payload = [
      for (final m in moves)
        if (m.oldPath.trim().isNotEmpty || m.newPath.trim().isNotEmpty)
          {'oldPath': m.oldPath.trim(), 'newPath': m.newPath.trim()},
    ];
    if (payload.isEmpty) return 0;
    try {
      final count = await _channel.invokeMethod<int>('notifyFilesMoved', {
        'moves': payload,
      });
      return count ?? payload.length;
    } catch (_) {
      return 0;
    }
  }

  /// Sets system gesture exclusion rectangles (clamped to Android's 200dp
  /// vertical edge limit on native side) in physical pixels, or clears with `[]`.
  Future<bool> setSwipeGestureExclusionRects(
    List<({int left, int top, int right, int bottom})> rects,
  ) async {
    try {
      final applied = await _channel.invokeMethod<bool>(
        'setSwipeGestureExclusionRects',
        {
          'rects': [
            for (final r in rects)
              {
                'left': r.left,
                'top': r.top,
                'right': r.right,
                'bottom': r.bottom,
              },
          ],
        },
      );
      return applied ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<int> _invokeMediaPathMethod(String method, List<String> paths) async {
    final clean = paths
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (clean.isEmpty) return 0;
    final count = await _channel.invokeMethod<int>(method, {
      'paths': clean,
    });
    return count ?? clean.length;
  }

  Future<StorageVolumeStats?> getStorageStats() async {
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'getStorageStats',
    );
    if (raw == null) return null;
    return StorageVolumeStats.fromMap(raw);
  }

  Future<bool> openSystemStorageSettings() async {
    final opened =
        await _channel.invokeMethod<bool>('openSystemStorageSettings');
    return opened ?? false;
  }

  Future<OpenFileResult> openFileWith(String path, {String? mimeType}) async {
    try {
      final opened = await _channel.invokeMethod<bool>('openFileWith', {
        'path': path,
        if (mimeType != null) 'mimeType': mimeType,
      });
      return OpenFileResult(opened: opened ?? false);
    } on PlatformException catch (e) {
      final msg = switch (e.code) {
        'NO_APP_FOUND' => 'No app installed to open this file',
        'FILE_NOT_FOUND' => 'File no longer exists',
        _ => e.message ?? 'Could not open file',
      };
      return OpenFileResult(opened: false, errorMessage: msg);
    }
  }

  Future<VideoThumbnailResult?> getVideoThumbnail(
    String path, {
    int maxSize = 320,
  }) async {
    final cacheKey = '$path@$maxSize';
    if (_thumbMemoryCache.containsKey(cacheKey)) {
      return _thumbMemoryCache[cacheKey];
    }
    final existingFuture = _inflightThumbs[cacheKey];
    if (existingFuture != null) return existingFuture;

    final future = () async {
      try {
        final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
          'getVideoThumbnail',
          {'path': path, 'maxSize': maxSize},
        );
        if (raw == null) {
          _thumbMemoryCache[cacheKey] = null;
          return null;
        }
        final res = VideoThumbnailResult.fromMap(raw);
        if (res.thumbPath.isEmpty) {
          _thumbMemoryCache[cacheKey] = null;
          return null;
        }
        _thumbMemoryCache[cacheKey] = res;
        return res;
      } catch (_) {
        return null;
      } finally {
        _inflightThumbs.remove(cacheKey);
      }
    }();

    _inflightThumbs[cacheKey] = future;
    return future;
  }

  void evictVideoThumbnailCache(Iterable<String> deletedPaths) {
    final set = deletedPaths.toSet();
    _thumbMemoryCache.removeWhere(
      (key, _) => set.any((p) => key.startsWith('$p@')),
    );
  }

  void evictAllVideoThumbnailCache() {
    _thumbMemoryCache.clear();
  }

  Future<List<PhotoFingerprint>> analyzePhotosBatch(List<String> paths) async {
    if (paths.isEmpty) return const [];
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'analyzePhotosBatch',
      {'paths': paths},
    );
    if (raw == null) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => PhotoFingerprint.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  Future<CompressionResult> compressImage({
    required String sourcePath,
    required CompressionPreset preset,
    CompressionOutputFormat outputFormat = CompressionOutputFormat.keepOriginal,
    CompressionSaveMode saveMode = CompressionSaveMode.saveCopy,
  }) async {
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'compressImage',
      {
        'sourcePath': sourcePath,
        'maxDimension': preset.imageMaxDimension,
        'quality': preset.imageQuality,
        'outputFormat': outputFormat.name,
        'saveMode': saveMode.name,
      },
    );
    if (raw == null) {
      return CompressionResult.fromSizes(
        sourcePath: sourcePath,
        originalBytes: 0,
        compressedBytes: 0,
        error: 'Empty compressor response.',
      );
    }
    return CompressionResult.fromJson(Map<String, dynamic>.from(raw));
  }

  Future<CompressionResult> compressVideo({
    required String sourcePath,
    required CompressionPreset preset,
    CompressionSaveMode saveMode = CompressionSaveMode.saveCopy,
  }) async {
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'compressVideo',
      {
        'sourcePath': sourcePath,
        'maxHeight': preset.videoMaxHeight,
        'targetBitrateBps': preset.videoTargetBitrateBps,
        'saveMode': saveMode.name,
      },
    );
    if (raw == null) {
      return CompressionResult.fromSizes(
        sourcePath: sourcePath,
        originalBytes: 0,
        compressedBytes: 0,
        error: 'Empty video compressor response.',
      );
    }
    return CompressionResult.fromJson(Map<String, dynamic>.from(raw));
  }

  Future<bool> cancelVideoCompression() async {
    final cancelled =
        await _channel.invokeMethod<bool>('cancelVideoCompression');
    return cancelled ?? false;
  }

  Future<ExtractedContent> extractFileContent({
    required String sourcePath,
    String? sourceUri,
    String? mimeType,
    int maxChars = 16000,
    int maxPages = 3,
  }) async {
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'extractFileContent',
      {
        'sourcePath': sourcePath,
        'sourceUri': sourceUri,
        'maxChars': maxChars,
        'maxPages': maxPages,
      },
    );
    if (raw == null) {
      return ExtractedContent(
        sourcePath: sourcePath,
        fileName: sourcePath.split('/').last,
        extension: '',
        fileSizeBytes: 0,
        modifiedAt: DateTime.now(),
        extractionSource: ExtractionSource.filenameOnly,
        mimeType: mimeType,
        warningMessage: 'Empty native extractor response.',
      );
    }

    final srcStr = (raw['extractionSource'] as String?) ?? 'filenameOnly';
    final source = switch (srcStr) {
      'pdfEmbeddedText' => ExtractionSource.pdfEmbeddedText,
      'pdfPageOcr' => ExtractionSource.pdfPageOcr,
      'imageOcr' => ExtractionSource.imageOcr,
      'plainText' => ExtractionSource.plainText,
      'unsupported' => ExtractionSource.unsupported,
      _ => ExtractionSource.filenameOnly,
    };

    final rawLayoutBlocks = raw['layoutBlocks'] as List<dynamic>? ?? const [];
    final layoutBlocks = <LayoutBlock>[
      for (final item in rawLayoutBlocks)
        if (item is Map<dynamic, dynamic>) LayoutBlock.fromMap(item),
    ];
    final rawMeta = raw['metadataFields'] as Map<dynamic, dynamic>? ?? const {};
    final metadataFields = <String, String>{
      for (final entry in rawMeta.entries)
        if (entry.value != null) entry.key.toString(): entry.value.toString(),
    };

    return ExtractedContent(
      sourcePath: (raw['sourcePath'] as String?) ?? sourcePath,
      fileName: (raw['fileName'] as String?) ?? sourcePath.split('/').last,
      extension: (raw['extension'] as String?) ?? '',
      mimeType: mimeType,
      fileSizeBytes: (raw['fileSizeBytes'] as num?)?.toInt() ?? 0,
      modifiedAt: DateTime.fromMillisecondsSinceEpoch(
        (raw['modifiedAtMs'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      ),
      extractionSource: source,
      rawText: (raw['rawText'] as String?) ?? '',
      titleLines: (raw['titleLines'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      headings: (raw['headings'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      ocrBlocks: (raw['ocrBlocks'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      layoutBlocks: layoutBlocks,
      secondaryTextBlocks:
          (raw['secondaryTextBlocks'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      metadataFields: metadataFields,
      extractionStagesRun:
          (raw['extractionStagesRun'] as List<dynamic>? ?? const ['stage1'])
              .map((e) => e.toString())
              .toList(),
      processingMs: (raw['processingMs'] as num?)?.toInt() ?? 0,
      pageCount: (raw['pageCount'] as num?)?.toInt() ?? 0,
      isTruncated: (raw['isTruncated'] as bool?) ?? false,
      isEncrypted: (raw['isEncrypted'] as bool?) ?? false,
      isUnsupported: (raw['isUnsupported'] as bool?) ?? false,
      warningMessage: raw['warningMessage'] as String?,
    );
  }

  Future<bool> canRenameDirectly(
    String sourcePath, {
    String? sourceUri,
  }) async {
    final can = await _channel.invokeMethod<bool>(
      'canRenameDirectly',
      {
        'sourcePath': sourcePath,
        'sourceUri': sourceUri,
      },
    );
    return can ?? false;
  }

  Future<SafeRenameOutcome> safeRenameFile(SafeRenameRequest request) async {
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'safeRenameFile',
      {
        'sourcePath': request.sourcePath,
        'sourceUri': request.sourceUri,
        'newFileName': request.newFileName,
        'expectedFileSizeBytes': request.expectedFileSizeBytes,
      },
    );
    final fallbackOld = request.sourcePath.split('/').last;
    if (raw == null) {
      return SafeRenameOutcome(
        success: false,
        sourcePath: request.sourcePath,
        oldFileName: fallbackOld,
        newFileName: request.newFileName,
        errorCode: 'EMPTY_RESPONSE',
        errorMessage: 'Empty native safe rename response.',
      );
    }
    return SafeRenameOutcome(
      success: (raw['success'] as bool?) ?? false,
      sourcePath: (raw['sourcePath'] as String?) ?? request.sourcePath,
      newPath: raw['newPath'] as String?,
      sourceUri: raw['sourceUri'] as String?,
      newUri: raw['newUri'] as String?,
      oldFileName: (raw['oldFileName'] as String?) ?? fallbackOld,
      newFileName: (raw['newFileName'] as String?) ?? request.newFileName,
      mechanism: (raw['mechanism'] as String?) ?? 'android_native',
      requiresUserConsent: (raw['requiresUserConsent'] as bool?) ?? false,
      errorCode: raw['errorCode'] as String?,
      errorMessage: raw['errorMessage'] as String?,
      fileSizeBytes: (raw['fileSizeBytes'] as num?)?.toInt(),
    );
  }

  Future<List<StorageVolumeEntry>> getStorageVolumes() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getStorageVolumes');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(StorageVolumeEntry.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<OpenFileResult> shareFiles(List<String> paths) async {
    if (paths.isEmpty) {
      return const OpenFileResult(opened: false, errorMessage: 'No files selected.');
    }
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareFiles',
        {'paths': paths},
      );
      return OpenFileResult(opened: ok ?? true);
    } on PlatformException catch (e) {
      return OpenFileResult(
        opened: false,
        errorMessage: e.message ?? 'Could not share selected files.',
      );
    }
  }

  Future<PdfDocumentInfo> getPdfInfo(String path) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getPdfInfo',
        {'path': path},
      );
      if (raw == null) {
        return const PdfDocumentInfo(
          ok: false,
          pageCount: 0,
          firstPageAspectRatio: 0.75,
          isEncrypted: false,
          error: 'Could not read PDF metadata.',
        );
      }
      return PdfDocumentInfo.fromMap(raw);
    } catch (e) {
      return PdfDocumentInfo(
        ok: false,
        pageCount: 0,
        firstPageAspectRatio: 0.75,
        isEncrypted: false,
        error: 'Unable to open PDF: $e',
      );
    }
  }

  Future<String?> renderPdfPage({
    required String path,
    required int pageIndex,
    int maxWidthPx = 1080,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'renderPdfPage',
        {
          'path': path,
          'pageIndex': pageIndex,
          'maxWidthPx': maxWidthPx,
        },
      );
      return raw?['imagePath'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<AudioPlaybackState> prepareAudio(String path) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'prepareAudio',
        {'path': path},
      );
      if (raw == null) {
        return const AudioPlaybackState(
          ok: false,
          durationMs: 0,
          positionMs: 0,
          isPlaying: false,
          error: 'Empty audio response.',
        );
      }
      return AudioPlaybackState.fromMap(raw);
    } catch (e) {
      return AudioPlaybackState(
        ok: false,
        durationMs: 0,
        positionMs: 0,
        isPlaying: false,
        error: e.toString(),
      );
    }
  }

  Future<AudioPlaybackState> playAudio() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('playAudio');
      return raw != null
          ? AudioPlaybackState.fromMap(raw)
          : const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    } catch (_) {
      return const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    }
  }

  Future<AudioPlaybackState> pauseAudio() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('pauseAudio');
      return raw != null
          ? AudioPlaybackState.fromMap(raw)
          : const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    } catch (_) {
      return const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    }
  }

  Future<AudioPlaybackState> seekAudio(int positionMs) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'seekAudio',
        {'positionMs': positionMs},
      );
      return raw != null
          ? AudioPlaybackState.fromMap(raw)
          : const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    } catch (_) {
      return const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    }
  }

  Future<AudioPlaybackState> getAudioState() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getAudioState');
      return raw != null
          ? AudioPlaybackState.fromMap(raw)
          : const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    } catch (_) {
      return const AudioPlaybackState(ok: false, durationMs: 0, positionMs: 0, isPlaying: false);
    }
  }

  Future<void> stopAudio() async {
    try {
      await _channel.invokeMethod<bool>('stopAudio');
    } catch (_) {}
  }
}
