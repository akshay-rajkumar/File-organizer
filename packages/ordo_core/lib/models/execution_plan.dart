import 'move_operation.dart';

class ExecutionPlan {
  const ExecutionPlan({
    required this.planId,
    required this.targetDirectory,
    required this.createdAt,
    required this.operations,
  });

  final String planId;
  final String targetDirectory;
  final DateTime createdAt;
  final List<MoveOperation> operations;

  int get moveCount => operations
      .where((op) =>
          op.action == OperationAction.move ||
          op.action == OperationAction.archive)
      .length;

  int get duplicateCount => operations
      .where((op) => op.action == OperationAction.moveDuplicate)
      .length;

  int get archiveCount =>
      operations.where((op) => op.action == OperationAction.archive).length;

  int get skipCount =>
      operations.where((op) => op.action == OperationAction.skip).length;

  List<MoveOperation> get actionableOperations => operations
      .where((op) => op.action != OperationAction.skip)
      .toList(growable: false);

  Map<String, dynamic> toJson() => {
        'planId': planId,
        'targetDirectory': targetDirectory,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'operations': operations.map((op) => op.toJson()).toList(),
      };

  factory ExecutionPlan.fromJson(Map<String, dynamic> json) {
    final ops = (json['operations'] as List? ?? const [])
        .map(
          (e) => MoveOperation.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    return ExecutionPlan(
      planId: json['planId'] as String,
      targetDirectory: json['targetDirectory'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      operations: List<MoveOperation>.unmodifiable(ops),
    );
  }
}
