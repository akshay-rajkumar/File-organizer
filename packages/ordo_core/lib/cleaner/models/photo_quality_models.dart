import 'cleanable_item.dart';

enum BlurSensitivity {
  strict,
  balanced,
  sensitive;

  String get label => switch (this) {
        BlurSensitivity.strict => 'Strict',
        BlurSensitivity.balanced => 'Balanced',
        BlurSensitivity.sensitive => 'Sensitive',
      };

  /// Laplacian variance cutoff for downscaled 128px buffers.
  double get threshold => switch (this) {
        BlurSensitivity.strict => 45.0,
        BlurSensitivity.balanced => 65.0,
        BlurSensitivity.sensitive => 85.0,
      };
}

class PhotoFingerprint {
  const PhotoFingerprint({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.width,
    required this.height,
    required this.dHash64,
    required this.sharpnessScore,
    required this.parentFolder,
    this.edgeDensity = 1.0,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modifiedAt;
  final int width;
  final int height;
  final int dHash64;
  final double sharpnessScore;
  final String parentFolder;
  final double edgeDensity;

  int get pixelCount => width * height;

  CleanableItem toCleanableItem({
    required String reason,
    CleanCategory category = CleanCategory.largeFiles,
    String? groupId,
  }) =>
      CleanableItem(
        path: path,
        name: name,
        sizeBytes: sizeBytes,
        modifiedAt: modifiedAt,
        category: category,
        reason: reason,
        groupId: groupId,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'sizeBytes': sizeBytes,
        'modifiedAt': modifiedAt.toUtc().toIso8601String(),
        'width': width,
        'height': height,
        'dHash64Hex': BigInt.from(dHash64).toUnsigned(64).toRadixString(16),
        'sharpnessScore': sharpnessScore,
        'parentFolder': parentFolder,
        'edgeDensity': edgeDensity,
      };

  factory PhotoFingerprint.fromJson(Map<String, dynamic> json) {
    final rawHash = json['dHash64Hex'];
    final int dHash;
    if (rawHash is String && rawHash.isNotEmpty) {
      dHash = BigInt.parse(rawHash, radix: 16).toSigned(64).toInt();
    } else {
      dHash = (json['dHash64'] as num? ?? 0).toInt();
    }
    return PhotoFingerprint(
      path: json['path'] as String,
      name: json['name'] as String,
      sizeBytes: (json['sizeBytes'] as num? ?? 0).toInt(),
      modifiedAt: DateTime.parse(json['modifiedAt'] as String).toUtc(),
      width: (json['width'] as num? ?? 0).toInt(),
      height: (json['height'] as num? ?? 0).toInt(),
      dHash64: dHash,
      sharpnessScore: (json['sharpnessScore'] as num? ?? 0).toDouble(),
      parentFolder: json['parentFolder'] as String? ?? '',
      edgeDensity: (json['edgeDensity'] as num? ?? 1.0).toDouble(),
    );
  }
}

class SimilarPhotoGroup {
  const SimilarPhotoGroup({
    required this.groupId,
    required this.photos,
    required this.bestShot,
    required this.reclaimableBytes,
  });

  final String groupId;
  final List<PhotoFingerprint> photos;
  final PhotoFingerprint bestShot;
  final int reclaimableBytes;

  List<PhotoFingerprint> get nonBestPhotos =>
      photos.where((p) => p.path != bestShot.path).toList(growable: false);
}

class PhotoQualityScanResult {
  const PhotoQualityScanResult({
    required this.similarGroups,
    required this.blurryPhotos,
    required this.totalAnalyzedCount,
    required this.scanDuration,
    required this.totalSimilarReclaimableBytes,
    required this.totalBlurryBytes,
    this.allFingerprints = const [],
  });

  final List<SimilarPhotoGroup> similarGroups;
  final List<PhotoFingerprint> blurryPhotos;
  final int totalAnalyzedCount;
  final Duration scanDuration;
  final int totalSimilarReclaimableBytes;
  final int totalBlurryBytes;
  final List<PhotoFingerprint> allFingerprints;

  int get totalSimilarRedundantCount =>
      similarGroups.fold<int>(0, (s, g) => s + (g.photos.length - 1));

  PhotoQualityScanResult removeDeletedPaths(Set<String> deleted) {
    if (deleted.isEmpty) return this;
    final nextFingerprints = allFingerprints
        .where((p) => !deleted.contains(p.path))
        .toList(growable: false);
    final nextBlurry = blurryPhotos
        .where((p) => !deleted.contains(p.path))
        .toList(growable: false);
    final nextGroups = <SimilarPhotoGroup>[];
    for (final group in similarGroups) {
      final remaining = group.photos
          .where((p) => !deleted.contains(p.path))
          .toList(growable: false);
      if (remaining.length >= 2) {
        final nextBest = remaining.any((p) => p.path == group.bestShot.path)
            ? group.bestShot
            : remaining.first;
        final ordered = [
          nextBest,
          for (final p in remaining)
            if (p.path != nextBest.path) p,
        ];
        final reclaim = ordered
            .skip(1)
            .fold<int>(0, (sum, p) => sum + p.sizeBytes);
        nextGroups.add(
          SimilarPhotoGroup(
            groupId: group.groupId,
            photos: ordered,
            bestShot: nextBest,
            reclaimableBytes: reclaim,
          ),
        );
      }
    }
    final nextSimilarBytes = nextGroups.fold<int>(
      0,
      (sum, g) => sum + g.reclaimableBytes,
    );
    final nextBlurryBytes = nextBlurry.fold<int>(
      0,
      (sum, p) => sum + p.sizeBytes,
    );
    return PhotoQualityScanResult(
      similarGroups: nextGroups,
      blurryPhotos: nextBlurry,
      totalAnalyzedCount: nextFingerprints.isNotEmpty
          ? nextFingerprints.length
          : (totalAnalyzedCount - deleted.length).clamp(0, totalAnalyzedCount),
      scanDuration: scanDuration,
      totalSimilarReclaimableBytes: nextSimilarBytes,
      totalBlurryBytes: nextBlurryBytes,
      allFingerprints: nextFingerprints,
    );
  }
}
