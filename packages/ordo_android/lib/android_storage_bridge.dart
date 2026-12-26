import 'package:flutter/services.dart';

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

class OpenFileResult {
  const OpenFileResult({required this.opened, this.errorMessage});

  final bool opened;
  final String? errorMessage;
}

/// Platform bridge to `OrdoAndroidPlugin` (`com.ordo.android/storage`).
class AndroidStorageBridge {
  AndroidStorageBridge({MethodChannel? channel})
      : _channel = channel ?? defaultChannel;

  static const MethodChannel defaultChannel =
      MethodChannel('com.ordo.android/storage');

  final MethodChannel _channel;
  final Map<String, VideoThumbnailResult?> _thumbMemoryCache = {};
  final Map<String, Future<VideoThumbnailResult?>> _inflightThumbs = {};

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
}
