import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/smart_rename_models.dart';
import '../ports/smart_rename_ports.dart';

class UndoRenameItemResult {
  const UndoRenameItemResult({
    required this.operationId,
    required this.success,
    required this.originalFileName,
    required this.targetFileName,
    this.errorMessage,
    this.wasSkippedConflict = false,
  });

  final String operationId;
  final bool success;
  final String originalFileName;
  final String targetFileName;
  final String? errorMessage;
  final bool wasSkippedConflict;
}

class UndoRenameBatchResult {
  const UndoRenameBatchResult({
    required this.batchId,
    required this.restoredCount,
    required this.failedCount,
    required this.skippedConflictCount,
    required this.results,
  });

  final String batchId;
  final int restoredCount;
  final int failedCount;
  final int skippedConflictCount;
  final List<UndoRenameItemResult> results;
}

/// Transactional, privacy-safe JSON history store for Smart Rename batches and
/// single-file rollbacks. Intentionally NEVER stores raw extracted text or PII.
class RenameHistoryRepository {
  RenameHistoryRepository({
    required this.dataDirectory,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final String dataDirectory;
  final Uuid _uuid;

  String get _batchesDirPath => p.join(dataDirectory, 'batches');
  String get _indexFilePath => p.join(dataDirectory, 'index.json');
  String _batchFilePath(String batchId) =>
      p.join(_batchesDirPath, '$batchId.json');

  String newBatchId() => _uuid.v4();
  String newOperationId() => _uuid.v4();

  Future<void> _ensureDirs() async {
    await Directory(dataDirectory).create(recursive: true);
    await Directory(_batchesDirPath).create(recursive: true);
  }

  /// Writes the initial pending batch BEFORE any file rename begins so crashes
  /// or process kills mid-batch remain recoverable after restart.
  Future<void> recordPendingBatch(RenameBatchRecord batch) async {
    await _ensureDirs();
    await _writeBatchAtomic(batch);
    final all = await listBatches();
    final updatedIds = [
      batch.batchId,
      ...all.map((b) => b.batchId).where((id) => id != batch.batchId),
    ];
    await _writeIndex(updatedIds);
  }

  Future<void> updateBatch(RenameBatchRecord batch) async {
    await _ensureDirs();
    await _writeBatchAtomic(batch);
  }

  Future<RenameBatchRecord?> loadBatch(String batchId) async {
    final file = File(_batchFilePath(batchId));
    if (!await file.exists()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return RenameBatchRecord.fromJson(decoded);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<List<RenameBatchRecord>> listBatches({int limit = 50}) async {
    await _ensureDirs();
    final indexFile = File(_indexFilePath);
    final ids = <String>[];
    if (await indexFile.exists()) {
      try {
        final decoded = jsonDecode(await indexFile.readAsString());
        if (decoded is List) {
          for (final item in decoded) {
            ids.add(item.toString());
          }
        }
      } catch (_) {}
    }

    // Reconcile any batch files not in index (e.g. partial crash recovery).
    final dir = Directory(_batchesDirPath);
    if (await dir.exists()) {
      await for (final entry in dir.list(followLinks: false)) {
        if (entry is File && entry.path.endsWith('.json')) {
          final id = p.basenameWithoutExtension(entry.path);
          if (!ids.contains(id)) {
            ids.add(id);
          }
        }
      }
    }

    final batches = <RenameBatchRecord>[];
    for (final id in ids) {
      final batch = await loadBatch(id);
      if (batch != null) batches.add(batch);
    }
    batches.sort((a, b) => b.executedAt.compareTo(a.executedAt));
    if (batches.length > limit) {
      return batches.take(limit).toList();
    }
    return batches;
  }

  /// Inspects unfinished batches left in `pending` state after an unexpected
  /// process restart and reconciles their on-disk status cleanly.
  Future<List<RenameBatchRecord>> recoverUnfinishedBatches() async {
    final batches = await listBatches();
    final recovered = <RenameBatchRecord>[];

    for (final batch in batches) {
      final hasPending =
          batch.operations.any((op) => op.status == RenameOperationStatus.pending);
      if (!hasPending) continue;

      final updatedOps = <RenameOperationRecord>[];
      for (final op in batch.operations) {
        if (op.status != RenameOperationStatus.pending) {
          updatedOps.add(op);
          continue;
        }
        final targetExists = await File(op.targetPath).exists();
        final originalExists = await File(op.originalPath).exists();
        if (targetExists && !originalExists) {
          updatedOps.add(
            op.copyWith(
              status: RenameOperationStatus.completed,
              updatedAt: DateTime.now().toUtc(),
              errorMessage: 'Recovered after interruption',
            ),
          );
        } else if (originalExists && !targetExists) {
          updatedOps.add(
            op.copyWith(
              status: RenameOperationStatus.failed,
              updatedAt: DateTime.now().toUtc(),
              errorMessage: 'Interrupted before rename executed',
            ),
          );
        } else {
          updatedOps.add(
            op.copyWith(
              status: RenameOperationStatus.needsRecovery,
              updatedAt: DateTime.now().toUtc(),
              errorMessage: 'Manual verification recommended after interruption',
            ),
          );
        }
      }

      final updatedBatch = batch.copyWith(
        operations: updatedOps,
        wasInterrupted: true,
        completedAt: batch.completedAt ?? DateTime.now().toUtc(),
      );
      await updateBatch(updatedBatch);
      recovered.add(updatedBatch);
    }
    return recovered;
  }

  /// Rolls back a single completed rename operation back to its original filename.
  Future<UndoRenameItemResult> undoOperation({
    required String batchId,
    required String operationId,
    required SafeRenamePort renamePort,
  }) async {
    final batch = await loadBatch(batchId);
    if (batch == null) {
      return UndoRenameItemResult(
        operationId: operationId,
        success: false,
        originalFileName: '',
        targetFileName: '',
        errorMessage: 'Rename batch not found.',
      );
    }

    final idx = batch.operations.indexWhere((o) => o.operationId == operationId);
    if (idx < 0) {
      return UndoRenameItemResult(
        operationId: operationId,
        success: false,
        originalFileName: '',
        targetFileName: '',
        errorMessage: 'Rename operation not found.',
      );
    }

    final op = batch.operations[idx];
    if (op.status != RenameOperationStatus.completed) {
      return UndoRenameItemResult(
        operationId: operationId,
        success: false,
        originalFileName: op.originalFileName,
        targetFileName: op.targetFileName,
        errorMessage: 'Operation cannot be undone in state "${op.status.name}".',
      );
    }

    final result = await _performSingleUndo(op: op, renamePort: renamePort);
    if (result.success) {
      final ops = List<RenameOperationRecord>.from(batch.operations);
      ops[idx] = op.copyWith(
        status: RenameOperationStatus.rolledBack,
        updatedAt: DateTime.now().toUtc(),
      );
      final allRolledBack =
          ops.every((o) => o.status != RenameOperationStatus.completed);
      await updateBatch(
        batch.copyWith(
          operations: ops,
          undone: allRolledBack,
          undoneAt: allRolledBack ? DateTime.now().toUtc() : batch.undoneAt,
        ),
      );
    }
    return result;
  }

  /// Rolls back all completed operations in [batchId] in reverse order.
  Future<UndoRenameBatchResult> undoBatch({
    required String batchId,
    required SafeRenamePort renamePort,
  }) async {
    final batch = await loadBatch(batchId);
    if (batch == null) {
      return UndoRenameBatchResult(
        batchId: batchId,
        restoredCount: 0,
        failedCount: 1,
        skippedConflictCount: 0,
        results: const [],
      );
    }

    final ops = List<RenameOperationRecord>.from(batch.operations);
    final results = <UndoRenameItemResult>[];
    var restored = 0;
    var failed = 0;
    var skippedConflict = 0;

    for (var i = ops.length - 1; i >= 0; i--) {
      final op = ops[i];
      if (op.status != RenameOperationStatus.completed) continue;
      final res = await _performSingleUndo(op: op, renamePort: renamePort);
      results.add(res);
      if (res.success) {
        restored++;
        ops[i] = op.copyWith(
          status: RenameOperationStatus.rolledBack,
          updatedAt: DateTime.now().toUtc(),
        );
      } else if (res.wasSkippedConflict) {
        skippedConflict++;
      } else {
        failed++;
      }
    }

    final allRolledBack =
        ops.every((o) => o.status != RenameOperationStatus.completed);
    await updateBatch(
      batch.copyWith(
        operations: ops,
        undone: allRolledBack && restored > 0,
        undoneAt: allRolledBack && restored > 0 ? DateTime.now().toUtc() : null,
      ),
    );

    return UndoRenameBatchResult(
      batchId: batchId,
      restoredCount: restored,
      failedCount: failed,
      skippedConflictCount: skippedConflict,
      results: results,
    );
  }

  Future<UndoRenameItemResult> _performSingleUndo({
    required RenameOperationRecord op,
    required SafeRenamePort renamePort,
  }) async {
    final targetExists = await File(op.targetPath).exists();
    if (!targetExists && (op.targetUri == null || op.targetUri!.isEmpty)) {
      return UndoRenameItemResult(
        operationId: op.operationId,
        success: false,
        originalFileName: op.originalFileName,
        targetFileName: op.targetFileName,
        errorMessage: 'Renamed file no longer exists on disk.',
      );
    }

    // Identity verification: if size metadata exists, ensure it wasn't externally overwritten.
    if (targetExists && op.fileSizeBytes != null && op.fileSizeBytes! > 0) {
      final stat = await File(op.targetPath).stat();
      if (stat.size != op.fileSizeBytes) {
        return UndoRenameItemResult(
          operationId: op.operationId,
          success: false,
          originalFileName: op.originalFileName,
          targetFileName: op.targetFileName,
          wasSkippedConflict: true,
          errorMessage:
              'File was modified after rename (size changed); skipping automatic undo.',
        );
      }
    }

    // Check if another file already occupies the original filename (case-insensitive
    // except case-only original renames).
    final originalExists = await File(op.originalPath).exists();
    if (originalExists &&
        op.originalPath.toLowerCase() != op.targetPath.toLowerCase()) {
      return UndoRenameItemResult(
        operationId: op.operationId,
        success: false,
        originalFileName: op.originalFileName,
        targetFileName: op.targetFileName,
        wasSkippedConflict: true,
        errorMessage:
            'A different file already exists as "${op.originalFileName}".',
      );
    }

    final outcome = await renamePort.renameFile(
      SafeRenameRequest(
        sourcePath: op.targetPath,
        sourceUri: op.targetUri,
        newFileName: op.originalFileName,
        expectedFileSizeBytes: op.fileSizeBytes,
      ),
    );

    return UndoRenameItemResult(
      operationId: op.operationId,
      success: outcome.success,
      originalFileName: op.originalFileName,
      targetFileName: op.targetFileName,
      wasSkippedConflict: outcome.errorCode == 'TARGET_EXISTS',
      errorMessage: outcome.errorMessage,
    );
  }

  Future<void> _writeBatchAtomic(RenameBatchRecord batch) async {
    final target = File(_batchFilePath(batch.batchId));
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(batch.toJson()),
    );
    await tmp.rename(target.path);
  }

  Future<void> _writeIndex(List<String> batchIds) async {
    final target = File(_indexFilePath);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(batchIds));
    await tmp.rename(target.path);
  }
}
