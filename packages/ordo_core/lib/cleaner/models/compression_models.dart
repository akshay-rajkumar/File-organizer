import 'dart:math' as math;

enum CompressionPreset {
  archival,
  balanced,
  highSavings;

  String get label => switch (this) {
        CompressionPreset.archival => 'Archival',
        CompressionPreset.balanced => 'Balanced',
        CompressionPreset.highSavings => 'Max Savings',
      };

  int get imageMaxDimension => switch (this) {
        CompressionPreset.archival => 2560,
        CompressionPreset.balanced => 1920,
        CompressionPreset.highSavings => 1280,
      };

  int get imageQuality => switch (this) {
        CompressionPreset.archival => 88,
        CompressionPreset.balanced => 80,
        CompressionPreset.highSavings => 68,
      };

  int get videoMaxHeight => switch (this) {
        CompressionPreset.archival => 1080,
        CompressionPreset.balanced => 720,
        CompressionPreset.highSavings => 540,
      };

  int get videoTargetBitrateBps => switch (this) {
        CompressionPreset.archival => 4500000,
        CompressionPreset.balanced => 2200000,
        CompressionPreset.highSavings => 1100000,
      };

  String get imageDescription =>
      '${imageMaxDimension}px max · $imageQuality% quality';

  String get videoDescription => switch (this) {
        CompressionPreset.archival => '1080p H.264 · ~4.5 Mbps high clarity',
        CompressionPreset.balanced => '720p H.264 · Best size-to-quality balance',
        CompressionPreset.highSavings => '540p H.264 · Maximum space savings',
      };
}

enum CompressionOutputFormat {
  keepOriginal,
  webp,
  jpeg;

  String get label => switch (this) {
        CompressionOutputFormat.keepOriginal => 'Keep Format',
        CompressionOutputFormat.webp => 'WebP (Smallest)',
        CompressionOutputFormat.jpeg => 'JPEG',
      };
}

enum CompressionSaveMode {
  saveCopy,
  replaceOriginal;

  String get label => switch (this) {
        CompressionSaveMode.saveCopy => 'Save as Copy',
        CompressionSaveMode.replaceOriginal => 'Replace Original',
      };
}

class CompressionResult {
  const CompressionResult({
    required this.sourcePath,
    required this.outputPath,
    required this.originalBytes,
    required this.compressedBytes,
    required this.savedBytes,
    required this.savingsPercent,
    required this.skippedAlreadyOptimal,
    this.error,
  });

  final String sourcePath;
  final String? outputPath;
  final int originalBytes;
  final int compressedBytes;
  final int savedBytes;
  final double savingsPercent;
  final bool skippedAlreadyOptimal;
  final String? error;

  bool get succeeded => error == null && !skippedAlreadyOptimal && savedBytes > 0;

  factory CompressionResult.fromSizes({
    required String sourcePath,
    String? outputPath,
    required int originalBytes,
    required int compressedBytes,
    bool skippedAlreadyOptimal = false,
    String? error,
  }) {
    if (error != null || skippedAlreadyOptimal) {
      return CompressionResult(
        sourcePath: sourcePath,
        outputPath: outputPath,
        originalBytes: originalBytes,
        compressedBytes: originalBytes,
        savedBytes: 0,
        savingsPercent: 0.0,
        skippedAlreadyOptimal: skippedAlreadyOptimal,
        error: error,
      );
    }
    final clampedCompressed = math.max(0, compressedBytes);
    final saved = math.max(0, originalBytes - clampedCompressed);
    final pct = originalBytes > 0 ? (saved / originalBytes) * 100.0 : 0.0;
    return CompressionResult(
      sourcePath: sourcePath,
      outputPath: outputPath,
      originalBytes: originalBytes,
      compressedBytes: clampedCompressed,
      savedBytes: saved,
      savingsPercent: pct,
      skippedAlreadyOptimal: saved <= 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'sourcePath': sourcePath,
        'outputPath': outputPath,
        'originalBytes': originalBytes,
        'compressedBytes': compressedBytes,
        'savedBytes': savedBytes,
        'savingsPercent': savingsPercent,
        'skippedAlreadyOptimal': skippedAlreadyOptimal,
        'error': error,
      };

  factory CompressionResult.fromJson(Map<String, dynamic> json) {
    final originalBytes = (json['originalBytes'] as num? ?? 0).toInt();
    final compressedBytes = (json['compressedBytes'] as num? ?? 0).toInt();
    final savedBytes = (json['savedBytes'] as num?)?.toInt() ??
        math.max(0, originalBytes - compressedBytes);
    final savingsPercent = (json['savingsPercent'] as num?)?.toDouble() ??
        (originalBytes > 0 ? (savedBytes / originalBytes) * 100.0 : 0.0);
    return CompressionResult(
      sourcePath: json['sourcePath'] as String,
      outputPath: json['outputPath'] as String?,
      originalBytes: originalBytes,
      compressedBytes: compressedBytes,
      savedBytes: savedBytes,
      savingsPercent: savingsPercent,
      skippedAlreadyOptimal: json['skippedAlreadyOptimal'] as bool? ?? false,
      error: json['error'] as String?,
    );
  }
}

class CompressionBatchReport {
  const CompressionBatchReport(this.results);

  final List<CompressionResult> results;

  int get compressedCount => results.where((r) => r.succeeded).length;
  int get skippedCount =>
      results.where((r) => r.skippedAlreadyOptimal && r.error == null).length;
  int get failedCount => results.where((r) => r.error != null).length;

  int get totalOriginalBytes =>
      results.fold<int>(0, (s, r) => s + r.originalBytes);
  int get totalCompressedBytes =>
      results.fold<int>(0, (s, r) => s + r.compressedBytes);
  int get totalSavedBytes => results.fold<int>(0, (s, r) => s + r.savedBytes);

  double get overallSavingsPercent => totalOriginalBytes > 0
      ? (totalSavedBytes / totalOriginalBytes) * 100.0
      : 0.0;
}
