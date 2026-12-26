import 'package:path/path.dart' as p;

import 'cleanable_item.dart';

enum ScreenshotAgeBucket {
  last7Days('Last 7 days'),
  days7To30('7–30 days'),
  days30To90('30–90 days'),
  olderThan90Days('Older than 90 days');

  const ScreenshotAgeBucket(this.label);

  final String label;
}

class ScreenshotItem {
  const ScreenshotItem({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.ageBucket,
    required this.parentFolder,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modifiedAt;
  final ScreenshotAgeBucket ageBucket;
  final String parentFolder;

  CleanableItem toCleanableItem() => CleanableItem(
        path: path,
        name: name,
        sizeBytes: sizeBytes,
        modifiedAt: modifiedAt,
        category: CleanCategory.junkAndTemp,
        reason: 'Screenshot (${ageBucket.label}) in $parentFolder',
        groupId: ageBucket.name,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'sizeBytes': sizeBytes,
        'modifiedAt': modifiedAt.toUtc().toIso8601String(),
        'ageBucket': ageBucket.name,
        'parentFolder': parentFolder,
      };

  factory ScreenshotItem.fromJson(Map<String, dynamic> json) {
    final rawBucket = json['ageBucket'] as String? ?? 'last7Days';
    final bucket = ScreenshotAgeBucket.values.firstWhere(
      (b) => b.name == rawBucket,
      orElse: () => ScreenshotAgeBucket.last7Days,
    );
    return ScreenshotItem(
      path: json['path'] as String,
      name: json['name'] as String,
      sizeBytes: (json['sizeBytes'] as num? ?? 0).toInt(),
      modifiedAt: DateTime.parse(json['modifiedAt'] as String).toUtc(),
      ageBucket: bucket,
      parentFolder: json['parentFolder'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScreenshotItem &&
          other.path == path &&
          other.name == name &&
          other.sizeBytes == sizeBytes &&
          other.modifiedAt == modifiedAt &&
          other.ageBucket == ageBucket &&
          other.parentFolder == parentFolder);

  @override
  int get hashCode =>
      Object.hash(path, name, sizeBytes, modifiedAt, ageBucket, parentFolder);
}

class ScreenshotScanResult {
  const ScreenshotScanResult({
    this.items = const [],
    this.buckets = const {},
    this.totalBytes = 0,
    this.olderThan30DaysCount = 0,
    this.olderThan30DaysBytes = 0,
  });

  final List<ScreenshotItem> items;
  final Map<ScreenshotAgeBucket, List<ScreenshotItem>> buckets;
  final int totalBytes;
  final int olderThan30DaysCount;
  final int olderThan30DaysBytes;

  ScreenshotScanResult removeDeletedPaths(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return this;
    final deletedNorm = {
      for (final raw in deletedPaths)
        p.posix.normalize(raw.replaceAll('\\', '/')),
    };
    final remaining = items
        .where(
          (item) =>
              !deletedPaths.contains(item.path) &&
              !deletedNorm.contains(
                p.posix.normalize(item.path.replaceAll('\\', '/')),
              ),
        )
        .toList(growable: false);
    return ScreenshotScanResult.fromItems(remaining);
  }

  factory ScreenshotScanResult.fromItems(List<ScreenshotItem> items) {
    final byBucket = <ScreenshotAgeBucket, List<ScreenshotItem>>{
      for (final b in ScreenshotAgeBucket.values) b: <ScreenshotItem>[],
    };
    var totalBytes = 0;
    var oldCount = 0;
    var oldBytes = 0;

    for (final item in items) {
      byBucket[item.ageBucket]!.add(item);
      totalBytes += item.sizeBytes;
      if (item.ageBucket == ScreenshotAgeBucket.days30To90 ||
          item.ageBucket == ScreenshotAgeBucket.olderThan90Days) {
        oldCount++;
        oldBytes += item.sizeBytes;
      }
    }

    for (final list in byBucket.values) {
      list.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    }

    final sortedAll = List<ScreenshotItem>.from(items)
      ..sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));

    return ScreenshotScanResult(
      items: List<ScreenshotItem>.unmodifiable(sortedAll),
      buckets: Map<ScreenshotAgeBucket, List<ScreenshotItem>>.unmodifiable({
        for (final e in byBucket.entries)
          e.key: List<ScreenshotItem>.unmodifiable(e.value),
      }),
      totalBytes: totalBytes,
      olderThan30DaysCount: oldCount,
      olderThan30DaysBytes: oldBytes,
    );
  }

  Map<String, dynamic> toJson() => {
        'items': items.map((e) => e.toJson()).toList(growable: false),
        'totalBytes': totalBytes,
        'olderThan30DaysCount': olderThan30DaysCount,
        'olderThan30DaysBytes': olderThan30DaysBytes,
      };

  factory ScreenshotScanResult.fromJson(Map<String, dynamic> json) {
    final parsedItems = ((json['items'] as List?) ?? const [])
        .map(
          (e) => ScreenshotItem.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList(growable: false);
    return ScreenshotScanResult.fromItems(parsedItems);
  }
}
