class FileEntry {
  const FileEntry({
    required this.path,
    required this.name,
    required this.extension,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.isSymlink,
    required this.isHidden,
  });

  final String path;
  final String name;
  final String extension;
  final int sizeBytes;
  final DateTime modifiedAt;
  final bool isSymlink;
  final bool isHidden;

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'extension': extension,
        'sizeBytes': sizeBytes,
        'modifiedAt': modifiedAt.toUtc().toIso8601String(),
        'isSymlink': isSymlink,
        'isHidden': isHidden,
      };

  factory FileEntry.fromJson(Map<String, dynamic> json) {
    return FileEntry(
      path: json['path'] as String,
      name: json['name'] as String,
      extension: (json['extension'] as String).toLowerCase(),
      sizeBytes: (json['sizeBytes'] as num).toInt(),
      modifiedAt: DateTime.parse(json['modifiedAt'] as String).toUtc(),
      isSymlink: json['isSymlink'] as bool,
      isHidden: json['isHidden'] as bool,
    );
  }

  FileEntry copyWith({
    String? path,
    String? name,
    String? extension,
    int? sizeBytes,
    DateTime? modifiedAt,
    bool? isSymlink,
    bool? isHidden,
  }) {
    return FileEntry(
      path: path ?? this.path,
      name: name ?? this.name,
      extension: extension ?? this.extension,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      isSymlink: isSymlink ?? this.isSymlink,
      isHidden: isHidden ?? this.isHidden,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is FileEntry &&
            other.path == path &&
            other.name == name &&
            other.extension == extension &&
            other.sizeBytes == sizeBytes &&
            other.modifiedAt.toUtc() == modifiedAt.toUtc() &&
            other.isSymlink == isSymlink &&
            other.isHidden == isHidden);
  }

  @override
  int get hashCode => Object.hash(
        path,
        name,
        extension,
        sizeBytes,
        modifiedAt.toUtc(),
        isSymlink,
        isHidden,
      );
}
