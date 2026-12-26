import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

import '../models/photo_quality_models.dart';
import 'cleaner_guard.dart';
import 'screenshot_scanner.dart';

/// Fast 64-bit Hamming distance between two perceptual hashes using
/// Brian Kernighan's bit-clearing loop (safe on signed 64-bit Dart ints).
int hammingDistance64(int a, int b) {
  var x = a ^ b;
  var count = 0;
  while (x != 0) {
    x &= x - 1;
    count++;
  }
  return count;
}

class SimilarPhotoClusterer {
  const SimilarPhotoClusterer({
    this.maxHammingDistance = 8,
    this.burstMaxHammingDistance = 10,
    this.burstTimeWindow = const Duration(seconds: 15),
  });

  final int maxHammingDistance;
  final int burstMaxHammingDistance;
  final Duration burstTimeWindow;

  List<SimilarPhotoGroup> cluster(List<PhotoFingerprint> photos) {
    if (photos.length < 2) return const [];

    final n = photos.length;
    final uf = _UnionFind(n);

    for (var i = 0; i < n; i++) {
      final a = photos[i];
      for (var j = i + 1; j < n; j++) {
        final b = photos[j];
        final dist = hammingDistance64(a.dHash64, b.dHash64);
        if (dist <= maxHammingDistance) {
          uf.union(i, j);
          continue;
        }
        if (dist <= burstMaxHammingDistance &&
            a.parentFolder.isNotEmpty &&
            a.parentFolder == b.parentFolder &&
            a.modifiedAt.difference(b.modifiedAt).abs() <= burstTimeWindow) {
          uf.union(i, j);
        }
      }
    }

    final components = <int, List<PhotoFingerprint>>{};
    for (var i = 0; i < n; i++) {
      final root = uf.find(i);
      components.putIfAbsent(root, () => <PhotoFingerprint>[]).add(photos[i]);
    }

    final groups = <SimilarPhotoGroup>[];
    for (final entry in components.entries) {
      if (entry.value.length < 2) continue;
      final ordered = orderWithBestShotFirst(entry.value);
      final best = ordered.first;
      final reclaimable = ordered
          .skip(1)
          .fold<int>(0, (sum, item) => sum + item.sizeBytes);
      final groupHex = BigInt.from(best.dHash64)
          .toUnsigned(64)
          .toRadixString(16)
          .padLeft(16, '0');
      groups.add(
        SimilarPhotoGroup(
          groupId: 'sim_${entry.key}_$groupHex',
          photos: ordered,
          bestShot: best,
          reclaimableBytes: reclaimable,
        ),
      );
    }

    groups.sort((a, b) => b.reclaimableBytes.compareTo(a.reclaimableBytes));
    return groups;
  }

  /// Deterministic Best Shot ranking inside a similar-photo cluster:
  /// 1. Sharpness (55% normalized within cluster)
  /// 2. Resolution / pixel count (30% normalized within cluster — prefers
  ///    original camera photos over WhatsApp-compressed copies)
  /// 3. File size (15% normalized within cluster)
  /// 4. Earlier timestamp as tie-breaker.
  static PhotoFingerprint pickBestShot(List<PhotoFingerprint> cluster) =>
      orderWithBestShotFirst(cluster).first;

  static List<PhotoFingerprint> orderWithBestShotFirst(
    List<PhotoFingerprint> cluster,
  ) {
    if (cluster.length <= 1) return List<PhotoFingerprint>.unmodifiable(cluster);

    var maxSharpness = 0.0;
    var maxPixels = 1;
    var maxBytes = 1;
    for (final item in cluster) {
      if (item.sharpnessScore > maxSharpness) maxSharpness = item.sharpnessScore;
      if (item.pixelCount > maxPixels) maxPixels = item.pixelCount;
      if (item.sizeBytes > maxBytes) maxBytes = item.sizeBytes;
    }

    double scoreOf(PhotoFingerprint item) {
      final sharpNorm =
          maxSharpness > 0 ? (item.sharpnessScore / maxSharpness).clamp(0.0, 1.0) : 0.0;
      final pixelNorm = (item.pixelCount / maxPixels).clamp(0.0, 1.0);
      final bytesNorm = (item.sizeBytes / maxBytes).clamp(0.0, 1.0);
      return (sharpNorm * 0.55) + (pixelNorm * 0.30) + (bytesNorm * 0.15);
    }

    final sorted = List<PhotoFingerprint>.from(cluster);
    sorted.sort((a, b) {
      final scoreCmp = scoreOf(b).compareTo(scoreOf(a));
      if (scoreCmp != 0) return scoreCmp;
      final sharpCmp = b.sharpnessScore.compareTo(a.sharpnessScore);
      if (sharpCmp != 0) return sharpCmp;
      final pixelCmp = b.pixelCount.compareTo(a.pixelCount);
      if (pixelCmp != 0) return pixelCmp;
      final sizeCmp = b.sizeBytes.compareTo(a.sizeBytes);
      if (sizeCmp != 0) return sizeCmp;
      final timeCmp = a.modifiedAt.compareTo(b.modifiedAt);
      if (timeCmp != 0) return timeCmp;
      return a.path.compareTo(b.path);
    });
    return List<PhotoFingerprint>.unmodifiable(sorted);
  }
}

class BlurryPhotoFilter {
  const BlurryPhotoFilter({
    this.blurThreshold = 65.0,
    this.minEdgeDensity = 0.035,
  });

  final double blurThreshold;
  final double minEdgeDensity;

  static const Set<String> cameraPhotoExtensions = {
    'jpg',
    'jpeg',
    'heic',
    'webp',
  };

  static bool isEligibleCameraPhoto(PhotoFingerprint photo) {
    final norm = photo.path.replaceAll('\\', '/');
    final lowerNorm = norm.toLowerCase();
    final lowerName = photo.name.toLowerCase();

    // Exclude screenshots and PNG UI graphics to avoid flagging white text screenshots.
    if (lowerNorm.contains('/screenshots/') ||
        ScreenshotScanner.fallbackScreenshotRegex.hasMatch(lowerName)) {
      return false;
    }

    final dot = lowerName.lastIndexOf('.');
    if (dot <= 0 || dot == lowerName.length - 1) return false;
    final ext = lowerName.substring(dot + 1);
    if (!cameraPhotoExtensions.contains(ext)) {
      return false;
    }

    return lowerNorm.contains('/dcim/') ||
        lowerNorm.contains('/pictures/') ||
        lowerNorm.contains('/whatsapp images') ||
        lowerNorm.contains('/download');
  }

  List<PhotoFingerprint> filter(
    List<PhotoFingerprint> photos, {
    double? thresholdOverride,
  }) {
    final threshold = thresholdOverride ?? blurThreshold;
    final blurry = <PhotoFingerprint>[];
    for (final photo in photos) {
      if (!isEligibleCameraPhoto(photo)) continue;
      // Uniform graphic backgrounds / blank walls fail edge density guard cleanly.
      if (photo.edgeDensity < minEdgeDensity) continue;
      if (photo.sharpnessScore < threshold) {
        blurry.add(photo);
      }
    }
    blurry.sort((a, b) {
      final sharpCmp = a.sharpnessScore.compareTo(b.sharpnessScore);
      if (sharpCmp != 0) return sharpCmp;
      return b.sizeBytes.compareTo(a.sizeBytes);
    });
    return List<PhotoFingerprint>.unmodifiable(blurry);
  }
}

class PhotoQualityAnalyzer {
  const PhotoQualityAnalyzer({
    this.clusterer = const SimilarPhotoClusterer(),
    this.blurFilter = const BlurryPhotoFilter(),
  });

  final SimilarPhotoClusterer clusterer;
  final BlurryPhotoFilter blurFilter;

  PhotoQualityScanResult analyze(
    List<PhotoFingerprint> fingerprints, {
    Duration scanDuration = Duration.zero,
    double? blurThreshold,
  }) {
    final similarGroups = clusterer.cluster(fingerprints);
    final blurryPhotos = blurFilter.filter(
      fingerprints,
      thresholdOverride: blurThreshold,
    );
    final totalSimilarBytes = similarGroups.fold<int>(
      0,
      (sum, group) => sum + group.reclaimableBytes,
    );
    final totalBlurryBytes = blurryPhotos.fold<int>(
      0,
      (sum, item) => sum + item.sizeBytes,
    );
    return PhotoQualityScanResult(
      similarGroups: similarGroups,
      blurryPhotos: blurryPhotos,
      totalAnalyzedCount: fingerprints.length,
      scanDuration: scanDuration,
      totalSimilarReclaimableBytes: totalSimilarBytes,
      totalBlurryBytes: totalBlurryBytes,
      allFingerprints: List<PhotoFingerprint>.unmodifiable(fingerprints),
    );
  }
}

/// Enumerates candidate photo paths across standard user folders safely.
class PhotoCandidateCollector {
  PhotoCandidateCollector({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const Set<String> analyzablePhotoExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
  };

  List<String> collectPathsSync(
    String rootPath, {
    IsScanCancelled? isCancelled,
    int maxPhotos = 4000,
  }) {
    final roots = <String>[
      p.join(rootPath, 'DCIM'),
      p.join(rootPath, 'Pictures'),
      p.join(rootPath, 'Download'),
      p.join(rootPath, 'Downloads'),
      p.joinAll([rootPath, 'WhatsApp', 'Media', 'WhatsApp Images']),
      p.joinAll([
        rootPath,
        'Android',
        'media',
        'com.whatsapp',
        'WhatsApp',
        'Media',
        'WhatsApp Images',
      ]),
    ];

    final seenCanonical = <String>{};
    final candidates = <({String path, DateTime modified})>[];

    void walk(Directory dir) {
      if (isCancelled?.call() == true || candidates.length >= maxPhotos) return;
      if (CleanerGuard.isProtectedPath(dir.path)) return;
      if (!dir.existsSync()) return;

      List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } on FileSystemException {
        return;
      }

      for (final entity in entries) {
        if (isCancelled?.call() == true || candidates.length >= maxPhotos) return;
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
          walk(Directory(entity.path));
          continue;
        }
        if (stat.type != FileSystemEntityType.file) continue;
        if (guard.isTooRecent(stat.modified.toUtc())) continue;

        final dot = name.lastIndexOf('.');
        if (dot <= 0 || dot == name.length - 1) continue;
        final ext = name.substring(dot + 1).toLowerCase();
        if (!analyzablePhotoExtensions.contains(ext)) continue;

        String canon;
        try {
          canon = File(entity.path).resolveSymbolicLinksSync();
        } on FileSystemException {
          canon = p.posix.normalize(entity.path.replaceAll('\\', '/'));
        }
        if (!seenCanonical.add(canon)) continue;

        candidates.add((path: entity.path, modified: stat.modified.toUtc()));
      }
    }

    for (final root in roots) {
      if (isCancelled?.call() == true) break;
      walk(Directory(root));
    }

    // Prioritize recent photos first so burst clusters group cleanly if capped.
    candidates.sort((a, b) => b.modified.compareTo(a.modified));
    return candidates
        .take(math.min(candidates.length, maxPhotos))
        .map((e) => e.path)
        .toList(growable: false);
  }
}

class _UnionFind {
  _UnionFind(int length)
      : _parent = List<int>.generate(length, (i) => i),
        _rank = List<int>.filled(length, 0);

  final List<int> _parent;
  final List<int> _rank;

  int find(int x) {
    while (_parent[x] != x) {
      _parent[x] = _parent[_parent[x]];
      x = _parent[x];
    }
    return x;
  }

  void union(int a, int b) {
    final ra = find(a);
    final rb = find(b);
    if (ra == rb) return;
    if (_rank[ra] < _rank[rb]) {
      _parent[ra] = rb;
    } else if (_rank[ra] > _rank[rb]) {
      _parent[rb] = ra;
    } else {
      _parent[rb] = ra;
      _rank[ra]++;
    }
  }
}
