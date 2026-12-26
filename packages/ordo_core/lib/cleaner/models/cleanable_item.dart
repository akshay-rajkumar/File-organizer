enum CleanCategory {
  junkAndTemp,
  obsoleteApks,
  obsoleteInstallers,
  emptyFolders,
  duplicates,
  largeFiles,
  whatsappMedia,
  userCachesAndTrash,
}

class CleanableItem {
  const CleanableItem({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.category,
    required this.reason,
    this.groupId,
    this.isDirectory = false,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modifiedAt;
  final CleanCategory category;
  final String reason;
  final String? groupId;
  final bool isDirectory;

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'sizeBytes': sizeBytes,
        'modifiedAt': modifiedAt.toUtc().toIso8601String(),
        'category': category.name,
        'reason': reason,
        'groupId': groupId,
        'isDirectory': isDirectory,
      };

  factory CleanableItem.fromJson(Map<String, dynamic> json) {
    final rawCat = json['category'] as String? ?? 'junkAndTemp';
    final category = CleanCategory.values.firstWhere(
      (c) => c.name == rawCat,
      orElse: () => CleanCategory.junkAndTemp,
    );
    return CleanableItem(
      path: json['path'] as String,
      name: json['name'] as String,
      sizeBytes: (json['sizeBytes'] as num? ?? 0).toInt(),
      modifiedAt: DateTime.parse(json['modifiedAt'] as String).toUtc(),
      category: category,
      reason: json['reason'] as String? ?? '',
      groupId: json['groupId'] as String?,
      isDirectory: json['isDirectory'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CleanableItem &&
          other.path == path &&
          other.name == name &&
          other.sizeBytes == sizeBytes &&
          other.modifiedAt == modifiedAt &&
          other.category == category &&
          other.reason == reason &&
          other.groupId == groupId &&
          other.isDirectory == isDirectory);

  @override
  int get hashCode => Object.hash(
        path,
        name,
        sizeBytes,
        modifiedAt,
        category,
        reason,
        groupId,
        isDirectory,
      );
}
