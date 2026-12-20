import 'cleanable_item.dart';
import 'duplicate_group.dart';
import 'storage_breakdown.dart';

class CleanScanResult {
  const CleanScanResult({
    required this.scannedAt,
    required this.scanDuration,
    this.breakdown,
    this.junkItems = const [],
    this.apkItems = const [],
    this.emptyFolders = const [],
    this.duplicateGroups = const [],
    this.largeFiles = const [],
    this.whatsappBuckets = const {},
  });

  final DateTime scannedAt;
  final Duration scanDuration;
  final StorageBreakdown? breakdown;
  final List<CleanableItem> junkItems;
  final List<CleanableItem> apkItems;
  final List<CleanableItem> emptyFolders;
  final List<DuplicateGroup> duplicateGroups;
  final List<CleanableItem> largeFiles;
  final Map<String, List<CleanableItem>> whatsappBuckets;

  int get junkReclaimableBytes =>
      junkItems.fold<int>(0, (sum, i) => sum + i.sizeBytes);

  int get apkReclaimableBytes =>
      apkItems.fold<int>(0, (sum, i) => sum + i.sizeBytes);

  int get duplicateReclaimableBytes =>
      duplicateGroups.fold<int>(0, (sum, g) => sum + g.reclaimableBytes);

  int get largeFilesReclaimableBytes =>
      largeFiles.fold<int>(0, (sum, i) => sum + i.sizeBytes);

  int get whatsappItemCount =>
      whatsappBuckets.values.fold<int>(0, (sum, list) => sum + list.length);

  int get whatsappReclaimableBytes => whatsappBuckets.values
      .expand((list) => list)
      .fold<int>(0, (sum, i) => sum + i.sizeBytes);

  /// Conservative total across unique paths found in clutter, APKs, and
  /// excess duplicate copies (excluding arbitrary user large files unless chosen).
  int get safeSuggestedReclaimableBytes {
    final seenPaths = <String>{};
    var total = 0;
    for (final item in [...junkItems, ...apkItems]) {
      if (seenPaths.add(item.path)) {
        total += item.sizeBytes;
      }
    }
    for (final group in duplicateGroups) {
      for (var i = 1; i < group.files.length; i++) {
        final copy = group.files[i];
        if (seenPaths.add(copy.path)) {
          total += copy.sizeBytes;
        }
      }
    }
    return total;
  }

  /// Total unique bytes across all cleanable categories including large files
  /// and WhatsApp media.
  int get totalReclaimableBytes {
    final seenPaths = <String>{};
    var total = 0;

    void addUnique(CleanableItem item) {
      if (item.isDirectory) return;
      if (seenPaths.add(item.path)) {
        total += item.sizeBytes;
      }
    }

    for (final item in junkItems) {
      addUnique(item);
    }
    for (final item in apkItems) {
      addUnique(item);
    }
    for (final group in duplicateGroups) {
      for (var i = 1; i < group.files.length; i++) {
        addUnique(group.files[i]);
      }
    }
    for (final item in largeFiles) {
      addUnique(item);
    }
    for (final bucket in whatsappBuckets.values) {
      for (final item in bucket) {
        addUnique(item);
      }
    }
    return total;
  }

  CleanScanResult copyWith({
    DateTime? scannedAt,
    Duration? scanDuration,
    StorageBreakdown? breakdown,
    List<CleanableItem>? junkItems,
    List<CleanableItem>? apkItems,
    List<CleanableItem>? emptyFolders,
    List<DuplicateGroup>? duplicateGroups,
    List<CleanableItem>? largeFiles,
    Map<String, List<CleanableItem>>? whatsappBuckets,
  }) {
    return CleanScanResult(
      scannedAt: scannedAt ?? this.scannedAt,
      scanDuration: scanDuration ?? this.scanDuration,
      breakdown: breakdown ?? this.breakdown,
      junkItems: junkItems ?? this.junkItems,
      apkItems: apkItems ?? this.apkItems,
      emptyFolders: emptyFolders ?? this.emptyFolders,
      duplicateGroups: duplicateGroups ?? this.duplicateGroups,
      largeFiles: largeFiles ?? this.largeFiles,
      whatsappBuckets: whatsappBuckets ?? this.whatsappBuckets,
    );
  }

  Map<String, dynamic> toJson() => {
        'scannedAt': scannedAt.toUtc().toIso8601String(),
        'scanDurationMs': scanDuration.inMilliseconds,
        'breakdown': breakdown?.toJson(),
        'junkItems': junkItems.map((e) => e.toJson()).toList(growable: false),
        'apkItems': apkItems.map((e) => e.toJson()).toList(growable: false),
        'emptyFolders':
            emptyFolders.map((e) => e.toJson()).toList(growable: false),
        'duplicateGroups':
            duplicateGroups.map((e) => e.toJson()).toList(growable: false),
        'largeFiles': largeFiles.map((e) => e.toJson()).toList(growable: false),
        'whatsappBuckets': {
          for (final entry in whatsappBuckets.entries)
            entry.key: entry.value.map((e) => e.toJson()).toList(growable: false),
        },
      };

  factory CleanScanResult.fromJson(Map<String, dynamic> json) {
    List<CleanableItem> parseList(String key) {
      return ((json[key] as List?) ?? const [])
          .map(
            (e) => CleanableItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(growable: false);
    }

    final rawBuckets = (json['whatsappBuckets'] as Map?) ?? const {};
    final parsedBuckets = <String, List<CleanableItem>>{};
    for (final entry in rawBuckets.entries) {
      parsedBuckets[entry.key.toString()] = (entry.value as List)
          .map(
            (e) => CleanableItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(growable: false);
    }

    final rawBreakdown = json['breakdown'];
    return CleanScanResult(
      scannedAt: DateTime.parse(json['scannedAt'] as String).toUtc(),
      scanDuration: Duration(
        milliseconds: (json['scanDurationMs'] as num? ?? 0).toInt(),
      ),
      breakdown: rawBreakdown is Map
          ? StorageBreakdown.fromJson(Map<String, dynamic>.from(rawBreakdown))
          : null,
      junkItems: List.unmodifiable(parseList('junkItems')),
      apkItems: List.unmodifiable(parseList('apkItems')),
      emptyFolders: List.unmodifiable(parseList('emptyFolders')),
      duplicateGroups: List.unmodifiable(
        ((json['duplicateGroups'] as List?) ?? const []).map(
          (e) => DuplicateGroup.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      ),
      largeFiles: List.unmodifiable(parseList('largeFiles')),
      whatsappBuckets: Map.unmodifiable(parsedBuckets),
    );
  }
}
