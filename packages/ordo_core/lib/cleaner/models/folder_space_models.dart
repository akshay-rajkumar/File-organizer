import 'cleanable_item.dart';

class FolderSpaceNode {
  const FolderSpaceNode({
    required this.path,
    required this.name,
    required this.totalBytes,
    required this.directFilesBytes,
    required this.fileCount,
    required this.directFileCount,
    required this.folderCount,
    this.lastModified,
    this.subFolders = const [],
    this.directFiles = const [],
  });

  final String path;
  final String name;
  final int totalBytes;
  final int directFilesBytes;
  final int fileCount;
  final int directFileCount;
  final int folderCount;
  final DateTime? lastModified;
  final List<FolderSpaceNode> subFolders;
  final List<CleanableItem> directFiles;

  /// Finds the descendant node (or self) matching [targetPath].
  FolderSpaceNode? findNodeByPath(String targetPath) {
    if (path == targetPath) return this;
    for (final sub in subFolders) {
      if (targetPath == sub.path ||
          targetPath.startsWith('${sub.path}/') ||
          sub.path == '/') {
        final match = sub.findNodeByPath(targetPath);
        if (match != null) return match;
      }
    }
    return null;
  }

  /// Recalculates affected parent folder sizes and counts in memory immediately
  /// after [deletedPaths] are deleted without needing a full-disk rescan.
  FolderSpaceNode removeDeletedPaths(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return this;

    final nextDirectFiles = directFiles
        .where((f) => !deletedPaths.contains(f.path))
        .toList(growable: false)
      ..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));

    final nextSubFolders = <FolderSpaceNode>[];
    for (final sub in subFolders) {
      if (deletedPaths.contains(sub.path)) continue;
      nextSubFolders.add(sub.removeDeletedPaths(deletedPaths));
    }
    nextSubFolders.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));

    final nextDirectBytes =
        nextDirectFiles.fold<int>(0, (sum, item) => sum + item.sizeBytes);
    var nextTotalBytes = nextDirectBytes;
    var nextFileCount = nextDirectFiles.length;
    var nextFolderCount = nextSubFolders.length;
    DateTime? latest = lastModified;

    for (final f in nextDirectFiles) {
      if (latest == null || f.modifiedAt.isAfter(latest)) {
        latest = f.modifiedAt;
      }
    }
    for (final sub in nextSubFolders) {
      nextTotalBytes += sub.totalBytes;
      nextFileCount += sub.fileCount;
      nextFolderCount += sub.folderCount;
      final subMod = sub.lastModified;
      if (subMod != null && (latest == null || subMod.isAfter(latest))) {
        latest = subMod;
      }
    }

    return FolderSpaceNode(
      path: path,
      name: name,
      totalBytes: nextTotalBytes,
      directFilesBytes: nextDirectBytes,
      fileCount: nextFileCount,
      directFileCount: nextDirectFiles.length,
      folderCount: nextFolderCount,
      lastModified: latest,
      subFolders: List<FolderSpaceNode>.unmodifiable(nextSubFolders),
      directFiles: List<CleanableItem>.unmodifiable(nextDirectFiles),
    );
  }

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'totalBytes': totalBytes,
        'directFilesBytes': directFilesBytes,
        'fileCount': fileCount,
        'directFileCount': directFileCount,
        'folderCount': folderCount,
        'lastModified': lastModified?.toUtc().toIso8601String(),
        'subFolders': subFolders.map((e) => e.toJson()).toList(growable: false),
        'directFiles':
            directFiles.map((e) => e.toJson()).toList(growable: false),
      };

  factory FolderSpaceNode.fromJson(Map<String, dynamic> json) {
    final rawLastMod = json['lastModified'] as String?;
    return FolderSpaceNode(
      path: json['path'] as String,
      name: json['name'] as String,
      totalBytes: (json['totalBytes'] as num? ?? 0).toInt(),
      directFilesBytes: (json['directFilesBytes'] as num? ?? 0).toInt(),
      fileCount: (json['fileCount'] as num? ?? 0).toInt(),
      directFileCount: (json['directFileCount'] as num? ?? 0).toInt(),
      folderCount: (json['folderCount'] as num? ?? 0).toInt(),
      lastModified:
          rawLastMod != null ? DateTime.parse(rawLastMod).toUtc() : null,
      subFolders: List<FolderSpaceNode>.unmodifiable(
        ((json['subFolders'] as List?) ?? const []).map(
          (e) => FolderSpaceNode.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      ),
      directFiles: List<CleanableItem>.unmodifiable(
        ((json['directFiles'] as List?) ?? const []).map(
          (e) => CleanableItem.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      ),
    );
  }
}

class FolderSpaceScanResult {
  const FolderSpaceScanResult({
    required this.root,
    this.recentHeavyFiles = const [],
    required this.scanDuration,
    required this.totalScannedFiles,
  });

  final FolderSpaceNode root;
  final List<CleanableItem> recentHeavyFiles;
  final Duration scanDuration;
  final int totalScannedFiles;

  int get recentHeavyTotalBytes =>
      recentHeavyFiles.fold<int>(0, (sum, item) => sum + item.sizeBytes);

  FolderSpaceScanResult removeDeletedPaths(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return this;
    final nextRoot = root.removeDeletedPaths(deletedPaths);
    final nextRecent = recentHeavyFiles
        .where((item) => !deletedPaths.contains(item.path))
        .toList(growable: false);
    return FolderSpaceScanResult(
      root: nextRoot,
      recentHeavyFiles: List<CleanableItem>.unmodifiable(nextRecent),
      scanDuration: scanDuration,
      totalScannedFiles: nextRoot.fileCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'root': root.toJson(),
        'recentHeavyFiles':
            recentHeavyFiles.map((e) => e.toJson()).toList(growable: false),
        'scanDurationMs': scanDuration.inMilliseconds,
        'totalScannedFiles': totalScannedFiles,
      };

  factory FolderSpaceScanResult.fromJson(Map<String, dynamic> json) {
    return FolderSpaceScanResult(
      root: FolderSpaceNode.fromJson(
        Map<String, dynamic>.from(json['root'] as Map),
      ),
      recentHeavyFiles: List<CleanableItem>.unmodifiable(
        ((json['recentHeavyFiles'] as List?) ?? const []).map(
          (e) => CleanableItem.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      ),
      scanDuration: Duration(
        milliseconds: (json['scanDurationMs'] as num? ?? 0).toInt(),
      ),
      totalScannedFiles: (json['totalScannedFiles'] as num? ?? 0).toInt(),
    );
  }
}
