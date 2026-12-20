class CleanExecutionReport {
  const CleanExecutionReport({
    required this.deletedCount,
    required this.failedCount,
    required this.reclaimedBytes,
    required this.deletedPaths,
    required this.errors,
  });

  final int deletedCount;
  final int failedCount;
  final int reclaimedBytes;
  final List<String> deletedPaths;
  final List<String> errors;

  Map<String, dynamic> toJson() => {
        'deletedCount': deletedCount,
        'failedCount': failedCount,
        'reclaimedBytes': reclaimedBytes,
        'deletedPaths': deletedPaths,
        'errors': errors,
      };

  factory CleanExecutionReport.fromJson(Map<String, dynamic> json) {
    return CleanExecutionReport(
      deletedCount: (json['deletedCount'] as num? ?? 0).toInt(),
      failedCount: (json['failedCount'] as num? ?? 0).toInt(),
      reclaimedBytes: (json['reclaimedBytes'] as num? ?? 0).toInt(),
      deletedPaths: List<String>.unmodifiable(
        (json['deletedPaths'] as List? ?? const []).map((e) => e.toString()),
      ),
      errors: List<String>.unmodifiable(
        (json['errors'] as List? ?? const []).map((e) => e.toString()),
      ),
    );
  }
}
