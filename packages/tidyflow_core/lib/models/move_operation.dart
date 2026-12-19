enum OperationAction {
  move,
  moveDuplicate,
  archive,
  skip,
}

class MoveOperation {
  const MoveOperation({
    required this.sourcePath,
    required this.destinationPath,
    required this.category,
    required this.action,
    required this.reason,
    this.fileHash,
    this.usedAi = false,
  });

  final String sourcePath;
  final String destinationPath;
  final String category;
  final OperationAction action;
  final String reason;
  final String? fileHash;
  final bool usedAi;

  Map<String, dynamic> toJson() => {
        'sourcePath': sourcePath,
        'destinationPath': destinationPath,
        'category': category,
        'action': action.name,
        'reason': reason,
        'fileHash': fileHash,
        'usedAi': usedAi,
      };

  factory MoveOperation.fromJson(Map<String, dynamic> json) {
    final actionName = json['action'] as String;
    return MoveOperation(
      sourcePath: json['sourcePath'] as String,
      destinationPath: json['destinationPath'] as String,
      category: json['category'] as String,
      action: OperationAction.values.firstWhere(
        (e) => e.name == actionName,
        orElse: () => OperationAction.skip,
      ),
      reason: json['reason'] as String,
      fileHash: json['fileHash'] as String?,
      usedAi: json['usedAi'] as bool? ?? false,
    );
  }

  MoveOperation copyWith({
    String? sourcePath,
    String? destinationPath,
    String? category,
    OperationAction? action,
    String? reason,
    String? fileHash,
    bool? usedAi,
  }) {
    return MoveOperation(
      sourcePath: sourcePath ?? this.sourcePath,
      destinationPath: destinationPath ?? this.destinationPath,
      category: category ?? this.category,
      action: action ?? this.action,
      reason: reason ?? this.reason,
      fileHash: fileHash ?? this.fileHash,
      usedAi: usedAi ?? this.usedAi,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MoveOperation &&
          other.sourcePath == sourcePath &&
          other.destinationPath == destinationPath &&
          other.category == category &&
          other.action == action &&
          other.reason == reason &&
          other.fileHash == fileHash &&
          other.usedAi == usedAi);

  @override
  int get hashCode => Object.hash(
        sourcePath,
        destinationPath,
        category,
        action,
        reason,
        fileHash,
        usedAi,
      );
}
