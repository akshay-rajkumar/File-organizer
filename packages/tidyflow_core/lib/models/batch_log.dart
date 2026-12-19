class ExecutedMove {
  const ExecutedMove({
    required this.sourcePath,
    required this.destinationPath,
    required this.succeeded,
    this.errorMessage,
  });

  final String sourcePath;
  final String destinationPath;
  final bool succeeded;
  final String? errorMessage;

  Map<String, dynamic> toJson() => {
        'sourcePath': sourcePath,
        'destinationPath': destinationPath,
        'succeeded': succeeded,
        'errorMessage': errorMessage,
      };

  factory ExecutedMove.fromJson(Map<String, dynamic> json) {
    return ExecutedMove(
      sourcePath: json['sourcePath'] as String,
      destinationPath: json['destinationPath'] as String,
      succeeded: json['succeeded'] as bool,
      errorMessage: json['errorMessage'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExecutedMove &&
          other.sourcePath == sourcePath &&
          other.destinationPath == destinationPath &&
          other.succeeded == succeeded &&
          other.errorMessage == errorMessage);

  @override
  int get hashCode =>
      Object.hash(sourcePath, destinationPath, succeeded, errorMessage);
}

class BatchLog {
  const BatchLog({
    required this.batchId,
    required this.executedAt,
    required this.targetDirectory,
    required this.moves,
    required this.createdDirectories,
  });

  final String batchId;
  final DateTime executedAt;
  final String targetDirectory;
  final List<ExecutedMove> moves;
  final List<String> createdDirectories;

  int get successCount => moves.where((m) => m.succeeded).length;
  int get failureCount => moves.where((m) => !m.succeeded).length;

  Map<String, dynamic> toJson() => {
        'batchId': batchId,
        'executedAt': executedAt.toUtc().toIso8601String(),
        'targetDirectory': targetDirectory,
        'moves': moves.map((m) => m.toJson()).toList(),
        'createdDirectories': createdDirectories,
      };

  factory BatchLog.fromJson(Map<String, dynamic> json) {
    final parsedMoves = (json['moves'] as List? ?? const [])
        .map(
          (e) => ExecutedMove.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    final parsedDirs = (json['createdDirectories'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    return BatchLog(
      batchId: json['batchId'] as String,
      executedAt: DateTime.parse(json['executedAt'] as String).toUtc(),
      targetDirectory: json['targetDirectory'] as String,
      moves: List<ExecutedMove>.unmodifiable(parsedMoves),
      createdDirectories: List<String>.unmodifiable(parsedDirs),
    );
  }
}
