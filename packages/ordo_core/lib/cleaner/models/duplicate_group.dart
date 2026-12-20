import 'cleanable_item.dart';

class DuplicateGroup {
  const DuplicateGroup({
    required this.sha256,
    required this.fileSizeBytes,
    required this.files,
  });

  final String sha256;
  final int fileSizeBytes;

  /// Ordered oldest-first so index `0` represents the default "Keep Original".
  final List<CleanableItem> files;

  int get reclaimableBytes =>
      files.length > 1 ? fileSizeBytes * (files.length - 1) : 0;

  Map<String, dynamic> toJson() => {
        'sha256': sha256,
        'fileSizeBytes': fileSizeBytes,
        'files': files.map((f) => f.toJson()).toList(growable: false),
      };

  factory DuplicateGroup.fromJson(Map<String, dynamic> json) {
    final rawFiles = (json['files'] as List? ?? const [])
        .map((e) => CleanableItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return DuplicateGroup(
      sha256: json['sha256'] as String,
      fileSizeBytes: (json['fileSizeBytes'] as num? ?? 0).toInt(),
      files: List<CleanableItem>.unmodifiable(rawFiles),
    );
  }
}
