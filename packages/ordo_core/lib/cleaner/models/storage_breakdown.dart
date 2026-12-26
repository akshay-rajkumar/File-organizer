enum StorageMediaBucket {
  images('Images'),
  videos('Videos'),
  audio('Audio'),
  documents('Documents'),
  apks('APKs'),
  archives('Archives'),
  other('Other');

  const StorageMediaBucket(this.label);

  final String label;

  static StorageMediaBucket fromExtension(
    String ext, {
    bool includeLinuxInstallers = false,
  }) {
    final normalized = ext.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    return switch (normalized) {
      'jpg' ||
      'jpeg' ||
      'png' ||
      'webp' ||
      'gif' ||
      'heic' ||
      'avif' ||
      'bmp' ||
      'svg' =>
        StorageMediaBucket.images,
      'mp4' ||
      'mkv' ||
      'mov' ||
      'avi' ||
      'webm' ||
      '3gp' =>
        StorageMediaBucket.videos,
      'mp3' ||
      'wav' ||
      'flac' ||
      'ogg' ||
      'opus' ||
      'm4a' ||
      'aac' =>
        StorageMediaBucket.audio,
      'pdf' ||
      'doc' ||
      'docx' ||
      'txt' ||
      'md' ||
      'rtf' ||
      'odt' ||
      'xls' ||
      'xlsx' ||
      'ppt' ||
      'pptx' ||
      'csv' =>
        StorageMediaBucket.documents,
      'apk' || 'apks' || 'xapk' => StorageMediaBucket.apks,
      'deb' ||
      'rpm' ||
      'appimage' ||
      'flatpakref' ||
      'snap' ||
      'run'
          when includeLinuxInstallers =>
        StorageMediaBucket.apks,
      'zip' ||
      'tar' ||
      'gz' ||
      'tgz' ||
      'xz' ||
      'bz2' ||
      'rar' ||
      '7z' =>
        StorageMediaBucket.archives,
      _ => StorageMediaBucket.other,
    };
  }
}

class StorageBreakdown {
  const StorageBreakdown({
    required this.totalBytes,
    required this.freeBytes,
    required this.usedBytes,
    required this.categoryBytes,
  });

  final int totalBytes;
  final int freeBytes;
  final int usedBytes;
  final Map<StorageMediaBucket, int> categoryBytes;

  int get countedMediaBytes =>
      categoryBytes.values.fold<int>(0, (sum, v) => sum + v);

  StorageBreakdown copyWith({
    int? totalBytes,
    int? freeBytes,
    int? usedBytes,
    Map<StorageMediaBucket, int>? categoryBytes,
  }) {
    return StorageBreakdown(
      totalBytes: totalBytes ?? this.totalBytes,
      freeBytes: freeBytes ?? this.freeBytes,
      usedBytes: usedBytes ?? this.usedBytes,
      categoryBytes: categoryBytes ?? this.categoryBytes,
    );
  }

  Map<String, dynamic> toJson() => {
        'totalBytes': totalBytes,
        'freeBytes': freeBytes,
        'usedBytes': usedBytes,
        'categoryBytes': {
          for (final entry in categoryBytes.entries)
            entry.key.name: entry.value,
        },
      };

  factory StorageBreakdown.fromJson(Map<String, dynamic> json) {
    final rawMap = (json['categoryBytes'] as Map?) ?? const {};
    final parsed = <StorageMediaBucket, int>{};
    for (final bucket in StorageMediaBucket.values) {
      final raw = rawMap[bucket.name];
      if (raw is num) {
        parsed[bucket] = raw.toInt();
      }
    }
    return StorageBreakdown(
      totalBytes: (json['totalBytes'] as num? ?? 0).toInt(),
      freeBytes: (json['freeBytes'] as num? ?? 0).toInt(),
      usedBytes: (json['usedBytes'] as num? ?? 0).toInt(),
      categoryBytes: Map<StorageMediaBucket, int>.unmodifiable(parsed),
    );
  }
}
