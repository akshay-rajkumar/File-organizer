import 'cleanable_item.dart';

enum SwipeDecision { keep, trash }

class SwipePhotoItem {
  const SwipePhotoItem({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.albumName,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modifiedAt;
  final String albumName;

  /// Checkpoint key tying review state to both file path and modification timestamp.
  String get checkpointKey =>
      '$path|${modifiedAt.toUtc().millisecondsSinceEpoch}';

  CleanableItem toCleanableItem({String reason = 'Queued in Swipe Clean'}) =>
      CleanableItem(
        path: path,
        name: name,
        sizeBytes: sizeBytes,
        modifiedAt: modifiedAt,
        category: CleanCategory.largeFiles,
        reason: reason,
        groupId: albumName,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'sizeBytes': sizeBytes,
        'modifiedAt': modifiedAt.toUtc().toIso8601String(),
        'albumName': albumName,
      };

  factory SwipePhotoItem.fromJson(Map<String, dynamic> json) => SwipePhotoItem(
        path: json['path'] as String,
        name: json['name'] as String,
        sizeBytes: (json['sizeBytes'] as num? ?? 0).toInt(),
        modifiedAt: DateTime.parse(json['modifiedAt'] as String).toUtc(),
        albumName: json['albumName'] as String? ?? 'Photos',
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SwipePhotoItem &&
          other.path == path &&
          other.sizeBytes == sizeBytes &&
          other.modifiedAt == modifiedAt &&
          other.albumName == albumName);

  @override
  int get hashCode => Object.hash(path, sizeBytes, modifiedAt, albumName);
}

class SwipeBucket {
  const SwipeBucket({
    required this.id,
    required this.title,
    required this.items,
    required this.totalBytes,
    required this.reviewedCount,
    required this.unreviewedCount,
    this.subtitle,
  });

  final String id;
  final String title;
  final String? subtitle;
  final List<SwipePhotoItem> items;
  final int totalBytes;
  final int reviewedCount;
  final int unreviewedCount;

  double get progress =>
      items.isEmpty ? 0.0 : (reviewedCount / items.length).clamp(0.0, 1.0);

  SwipePhotoItem? get coverPhoto => items.isEmpty ? null : items.first;

  List<SwipePhotoItem> unreviewedItems(Set<String> reviewedKeys) => items
      .where((item) => !reviewedKeys.contains(item.checkpointKey))
      .toList(growable: false);
}

class SwipeHistoryEntry {
  const SwipeHistoryEntry({
    required this.item,
    required this.decision,
    required this.decidedAt,
  });

  final SwipePhotoItem item;
  final SwipeDecision decision;
  final DateTime decidedAt;
}

class SwipeScanResult {
  const SwipeScanResult({
    required this.albumBuckets,
    required this.monthBuckets,
    required this.allPhotos,
    required this.totalReviewedCount,
    required this.totalUnreviewedCount,
    required this.scanDuration,
  });

  final List<SwipeBucket> albumBuckets;
  final List<SwipeBucket> monthBuckets;
  final List<SwipePhotoItem> allPhotos;
  final int totalReviewedCount;
  final int totalUnreviewedCount;
  final Duration scanDuration;
}
