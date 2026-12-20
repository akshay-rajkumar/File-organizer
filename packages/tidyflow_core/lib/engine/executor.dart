import 'package:uuid/uuid.dart';

import '../models/batch_log.dart';
import '../models/execution_plan.dart';
import '../models/move_operation.dart';
import '../ports/file_system_adapter.dart';
import '../ports/notifier_port.dart';
import '../utils/virtual_path.dart';
import 'history_store.dart';

class Executor {
  Executor({
    required this.fs,
    required this.historyStore,
    this.notifier,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final FileSystemAdapter fs;
  final HistoryStore historyStore;
  final NotifierPort? notifier;
  final Uuid _uuid;

  Future<BatchLog> execute(
    ExecutionPlan plan, {
    Set<String>? selectedSourcePaths,
  }) async {
    final createdDirectories = <String>[];
    final createdSet = <String>{};
    final executedMoves = <ExecutedMove>[];

    for (final op in plan.operations) {
      if (op.action == OperationAction.skip) {
        continue;
      }
      if (selectedSourcePaths != null &&
          !selectedSourcePaths.contains(op.sourcePath)) {
        continue;
      }

      try {
        final destDir = VirtualPath.dirname(op.destinationPath);
        await _ensureTrackedDirectories(
          targetDir: plan.targetDirectory,
          destDir: destDir,
          createdDirectories: createdDirectories,
          createdSet: createdSet,
        );

        await fs.moveFile(op.sourcePath, op.destinationPath);
        executedMoves.add(
          ExecutedMove(
            sourcePath: op.sourcePath,
            destinationPath: op.destinationPath,
            succeeded: true,
          ),
        );
      } catch (e) {
        executedMoves.add(
          ExecutedMove(
            sourcePath: op.sourcePath,
            destinationPath: op.destinationPath,
            succeeded: false,
            errorMessage: e.toString(),
          ),
        );
      }
    }

    final batchLog = BatchLog(
      batchId: _uuid.v4(),
      executedAt: DateTime.now().toUtc(),
      targetDirectory: plan.targetDirectory,
      moves: List<ExecutedMove>.unmodifiable(executedMoves),
      createdDirectories: List<String>.unmodifiable(createdDirectories),
    );

    if (executedMoves.isNotEmpty) {
      await historyStore.saveBatch(batchLog);

      final succeeded = batchLog.successCount;
      final failed = batchLog.failureCount;
      if (notifier != null) {
        final folderLabel = VirtualPath.isVirtual(plan.targetDirectory)
            ? 'selected folder'
            : VirtualPath.basename(plan.targetDirectory);
        final summary = failed == 0
            ? 'Organized $succeeded file${succeeded == 1 ? '' : 's'} in $folderLabel'
            : 'Organized $succeeded file(s), $failed failed';
        try {
          await notifier!.notify('TidyFlow', summary);
        } catch (_) {
          // Notifications are best-effort.
        }
      }
    }

    return batchLog;
  }

  Future<void> _ensureTrackedDirectories({
    required String targetDir,
    required String destDir,
    required List<String> createdDirectories,
    required Set<String> createdSet,
  }) async {
    final normalizedTarget = VirtualPath.normalize(targetDir);
    final normalizedDest = VirtualPath.normalize(destDir);

    if (normalizedDest == normalizedTarget) return;

    // Collect intermediate directories from targetDir down to destDir
    // (e.g., Archive then Archive/2026-01) so undo cleans both if empty.
    final parts = VirtualPath.relativeSegments(
      normalizedDest,
      from: normalizedTarget,
    );
    if (parts.isEmpty) {
      if (!await fs.exists(normalizedDest)) {
        await fs.ensureDirectory(normalizedDest);
        if (createdSet.add(normalizedDest)) {
          createdDirectories.add(normalizedDest);
        }
      }
      return;
    }

    var current = normalizedTarget;
    for (final part in parts) {
      if (part == '.' || part.isEmpty) continue;
      current = VirtualPath.join(current, part);
      if (!await fs.exists(current)) {
        await fs.ensureDirectory(current);
        if (createdSet.add(current)) {
          createdDirectories.add(current);
        }
      }
    }
  }
}
