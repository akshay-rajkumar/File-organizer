import 'package:path/path.dart' as p;

import 'cleanable_item.dart';

enum AppMediaBucketType {
  videos('Videos', true),
  sentVideos('Sent Videos', true),
  images('Images', true),
  sentImages('Sent Images', true),
  documents('Documents', false),
  audio('Audio & Voice Notes', false);

  const AppMediaBucketType(this.label, this.isVisual);

  final String label;
  final bool isVisual;
}

enum MediaAppKind {
  whatsapp('WhatsApp'),
  whatsappBusiness('WhatsApp Business'),
  telegram('Telegram'),
  instagram('Instagram'),
  snapchat('Snapchat'),
  downloadsMedia('Downloads Media');

  const MediaAppKind(this.displayName);

  final String displayName;
}

class AppMediaGroup {
  const AppMediaGroup({
    required this.appKind,
    required this.displayName,
    required this.buckets,
  });

  final MediaAppKind appKind;
  final String displayName;
  final Map<AppMediaBucketType, List<CleanableItem>> buckets;

  int get totalItemCount =>
      buckets.values.fold<int>(0, (sum, list) => sum + list.length);

  int get totalBytes => buckets.values
      .expand((list) => list)
      .fold<int>(0, (sum, item) => sum + item.sizeBytes);

  List<CleanableItem> get allItems => [
        for (final list in buckets.values) ...list,
      ];

  int bucketBytes(AppMediaBucketType type) =>
      (buckets[type] ?? const <CleanableItem>[])
          .fold<int>(0, (sum, item) => sum + item.sizeBytes);

  AppMediaGroup? removeDeletedPaths(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return this;
    final deletedNorm = {
      for (final raw in deletedPaths)
        p.posix.normalize(raw.replaceAll('\\', '/')),
    };
    final nextBuckets = <AppMediaBucketType, List<CleanableItem>>{};
    for (final entry in buckets.entries) {
      final remaining = entry.value
          .where(
            (item) =>
                !deletedPaths.contains(item.path) &&
                !deletedNorm.contains(
                  p.posix.normalize(item.path.replaceAll('\\', '/')),
                ),
          )
          .toList(growable: false);
      if (remaining.isNotEmpty) {
        nextBuckets[entry.key] = List<CleanableItem>.unmodifiable(remaining);
      }
    }
    if (nextBuckets.isEmpty) return null;
    return AppMediaGroup(
      appKind: appKind,
      displayName: displayName,
      buckets: Map<AppMediaBucketType, List<CleanableItem>>.unmodifiable(
        nextBuckets,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'appKind': appKind.name,
        'displayName': displayName,
        'buckets': {
          for (final entry in buckets.entries)
            entry.key.name:
                entry.value.map((e) => e.toJson()).toList(growable: false),
        },
      };

  factory AppMediaGroup.fromJson(Map<String, dynamic> json) {
    final rawKind = json['appKind'] as String? ?? 'whatsapp';
    final kind = MediaAppKind.values.firstWhere(
      (k) => k.name == rawKind,
      orElse: () => MediaAppKind.whatsapp,
    );
    final rawBuckets = (json['buckets'] as Map?) ?? const {};
    final parsed = <AppMediaBucketType, List<CleanableItem>>{};
    for (final entry in rawBuckets.entries) {
      final bType = AppMediaBucketType.values.firstWhere(
        (b) => b.name == entry.key.toString(),
        orElse: () => AppMediaBucketType.images,
      );
      parsed[bType] = List<CleanableItem>.unmodifiable(
        (entry.value as List).map(
          (e) => CleanableItem.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      );
    }
    return AppMediaGroup(
      appKind: kind,
      displayName: json['displayName'] as String? ?? kind.displayName,
      buckets: Map<AppMediaBucketType, List<CleanableItem>>.unmodifiable(
        parsed,
      ),
    );
  }
}

class AppMediaScanResult {
  const AppMediaScanResult({this.apps = const []});

  final List<AppMediaGroup> apps;

  int get totalItemCount =>
      apps.fold<int>(0, (sum, app) => sum + app.totalItemCount);

  int get totalBytes => apps.fold<int>(0, (sum, app) => sum + app.totalBytes);

  List<CleanableItem> get allItems => [
        for (final app in apps) ...app.allItems,
      ];

  AppMediaScanResult removeDeletedPaths(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return this;
    final next = <AppMediaGroup>[];
    for (final app in apps) {
      final updated = app.removeDeletedPaths(deletedPaths);
      if (updated != null) {
        next.add(updated);
      }
    }
    return AppMediaScanResult(apps: List<AppMediaGroup>.unmodifiable(next));
  }

  Map<String, dynamic> toJson() => {
        'apps': apps.map((a) => a.toJson()).toList(growable: false),
      };

  factory AppMediaScanResult.fromJson(Map<String, dynamic> json) {
    final parsed = ((json['apps'] as List?) ?? const [])
        .map(
          (e) => AppMediaGroup.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .where((g) => g.totalItemCount > 0)
        .toList(growable: false);
    return AppMediaScanResult(apps: List<AppMediaGroup>.unmodifiable(parsed));
  }
}
