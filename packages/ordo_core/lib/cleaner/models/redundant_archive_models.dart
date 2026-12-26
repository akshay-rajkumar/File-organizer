import 'package:path/path.dart' as p;

import 'cleanable_item.dart';

enum ArchiveMatchConfidence {
  exact('Exact match'),
  partial('Partial match · verify folder');

  const ArchiveMatchConfidence(this.label);

  final String label;
}

class RedundantArchiveItem {
  const RedundantArchiveItem({
    required this.archivePath,
    required this.archiveName,
    required this.archiveSizeBytes,
    required this.archiveModifiedAt,
    required this.extractedFolderPath,
    required this.extractedFolderName,
    required this.extractedFolderBytes,
    required this.extractedFileCount,
    required this.confidence,
    this.warningLabel,
  });

  final String archivePath;
  final String archiveName;
  final int archiveSizeBytes;
  final DateTime archiveModifiedAt;
  final String extractedFolderPath;
  final String extractedFolderName;
  final int extractedFolderBytes;
  final int extractedFileCount;
  final ArchiveMatchConfidence confidence;
  final String? warningLabel;

  /// Converts ONLY the archive file itself to a deletable [CleanableItem].
  /// The extracted folder path is NEVER marked for deletion.
  CleanableItem toCleanableItem() => CleanableItem(
        path: archivePath,
        name: archiveName,
        sizeBytes: archiveSizeBytes,
        modifiedAt: archiveModifiedAt,
        category: CleanCategory.junkAndTemp,
        reason: 'Extracted to $extractedFolderName/ ($extractedFileCount files)',
        groupId: extractedFolderPath,
      );

  Map<String, dynamic> toJson() => {
        'archivePath': archivePath,
        'archiveName': archiveName,
        'archiveSizeBytes': archiveSizeBytes,
        'archiveModifiedAt': archiveModifiedAt.toUtc().toIso8601String(),
        'extractedFolderPath': extractedFolderPath,
        'extractedFolderName': extractedFolderName,
        'extractedFolderBytes': extractedFolderBytes,
        'extractedFileCount': extractedFileCount,
        'confidence': confidence.name,
        'warningLabel': warningLabel,
      };

  factory RedundantArchiveItem.fromJson(Map<String, dynamic> json) {
    final rawConf = json['confidence'] as String? ?? 'exact';
    final conf = ArchiveMatchConfidence.values.firstWhere(
      (c) => c.name == rawConf,
      orElse: () => ArchiveMatchConfidence.exact,
    );
    return RedundantArchiveItem(
      archivePath: json['archivePath'] as String,
      archiveName: json['archiveName'] as String,
      archiveSizeBytes: (json['archiveSizeBytes'] as num? ?? 0).toInt(),
      archiveModifiedAt:
          DateTime.parse(json['archiveModifiedAt'] as String).toUtc(),
      extractedFolderPath: json['extractedFolderPath'] as String,
      extractedFolderName: json['extractedFolderName'] as String,
      extractedFolderBytes: (json['extractedFolderBytes'] as num? ?? 0).toInt(),
      extractedFileCount: (json['extractedFileCount'] as num? ?? 0).toInt(),
      confidence: conf,
      warningLabel: json['warningLabel'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RedundantArchiveItem &&
          other.archivePath == archivePath &&
          other.archiveSizeBytes == archiveSizeBytes &&
          other.extractedFolderPath == extractedFolderPath &&
          other.confidence == confidence);

  @override
  int get hashCode => Object.hash(
        archivePath,
        archiveSizeBytes,
        extractedFolderPath,
        confidence,
      );
}

class RedundantArchiveScanResult {
  const RedundantArchiveScanResult({
    this.items = const [],
    this.totalReclaimableBytes = 0,
  });

  final List<RedundantArchiveItem> items;
  final int totalReclaimableBytes;

  RedundantArchiveScanResult removeDeletedPaths(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return this;
    final deletedNorm = {
      for (final raw in deletedPaths)
        p.posix.normalize(raw.replaceAll('\\', '/')),
    };
    final remaining = items
        .where(
          (item) =>
              !deletedPaths.contains(item.archivePath) &&
              !deletedNorm.contains(
                p.posix.normalize(item.archivePath.replaceAll('\\', '/')),
              ),
        )
        .toList(growable: false);
    return RedundantArchiveScanResult.fromItems(remaining);
  }

  factory RedundantArchiveScanResult.fromItems(
    List<RedundantArchiveItem> items,
  ) {
    final sorted = List<RedundantArchiveItem>.from(items)
      ..sort((a, b) => b.archiveSizeBytes.compareTo(a.archiveSizeBytes));
    final total = sorted.fold<int>(0, (sum, e) => sum + e.archiveSizeBytes);
    return RedundantArchiveScanResult(
      items: List<RedundantArchiveItem>.unmodifiable(sorted),
      totalReclaimableBytes: total,
    );
  }

  Map<String, dynamic> toJson() => {
        'items': items.map((e) => e.toJson()).toList(growable: false),
        'totalReclaimableBytes': totalReclaimableBytes,
      };

  factory RedundantArchiveScanResult.fromJson(Map<String, dynamic> json) {
    final parsed = ((json['items'] as List?) ?? const [])
        .map(
          (e) => RedundantArchiveItem.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList(growable: false);
    return RedundantArchiveScanResult.fromItems(parsed);
  }
}
