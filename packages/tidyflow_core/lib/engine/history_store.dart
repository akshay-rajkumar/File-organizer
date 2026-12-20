import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/batch_log.dart';
import '../ports/file_system_adapter.dart';
import '../utils/virtual_path.dart';

class HistoryIndexEntry {
  const HistoryIndexEntry({
    required this.batchId,
    required this.executedAt,
    required this.targetDirectory,
    required this.moveCount,
    this.undone = false,
    this.undoneAt,
  });

  final String batchId;
  final DateTime executedAt;
  final String targetDirectory;
  final int moveCount;
  final bool undone;
  final DateTime? undoneAt;

  HistoryIndexEntry copyWith({
    bool? undone,
    DateTime? undoneAt,
  }) {
    return HistoryIndexEntry(
      batchId: batchId,
      executedAt: executedAt,
      targetDirectory: targetDirectory,
      moveCount: moveCount,
      undone: undone ?? this.undone,
      undoneAt: undoneAt ?? this.undoneAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'batchId': batchId,
        'executedAt': executedAt.toUtc().toIso8601String(),
        'targetDirectory': targetDirectory,
        'moveCount': moveCount,
        'undone': undone,
        'undoneAt': undoneAt?.toUtc().toIso8601String(),
      };

  factory HistoryIndexEntry.fromJson(Map<String, dynamic> json) {
    return HistoryIndexEntry(
      batchId: json['batchId'] as String,
      executedAt: DateTime.parse(json['executedAt'] as String).toUtc(),
      targetDirectory: json['targetDirectory'] as String,
      moveCount: (json['moveCount'] as num).toInt(),
      undone: json['undone'] as bool? ?? false,
      undoneAt: json['undoneAt'] != null
          ? DateTime.parse(json['undoneAt'] as String).toUtc()
          : null,
    );
  }
}

class HistoryStore {
  HistoryStore({
    required this.dataDirectory,
    required this.fs,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final String dataDirectory;
  final FileSystemAdapter fs;
  final Uuid _uuid;

  String get _indexPath => p.join(dataDirectory, 'index.json');
  String _batchPath(String batchId) => p.join(dataDirectory, '$batchId.json');

  Future<void> saveBatch(BatchLog log) async {
    await Directory(dataDirectory).create(recursive: true);

    final batchFile = File(_batchPath(log.batchId));
    await batchFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(log.toJson()),
    );

    final index = await listIndex();
    final updated = [
      HistoryIndexEntry(
        batchId: log.batchId,
        executedAt: log.executedAt,
        targetDirectory: log.targetDirectory,
        moveCount: log.successCount,
      ),
      ...index.where((e) => e.batchId != log.batchId),
    ];
    await _saveIndex(updated);
  }

  Future<List<HistoryIndexEntry>> listIndex() async {
    final file = File(_indexPath);
    if (!await file.exists()) return const [];
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map(
            (e) =>
                HistoryIndexEntry.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<BatchLog>> listBatches() async {
    final index = await listIndex();
    final batches = <BatchLog>[];
    for (final entry in index) {
      final batch = await getBatch(entry.batchId);
      if (batch != null) {
        batches.add(batch);
      }
    }
    return batches;
  }

  Future<BatchLog?> getBatch(String batchId) async {
    final file = File(_batchPath(batchId));
    if (!await file.exists()) return null;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return BatchLog.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<BatchLog?> undoLast() async {
    final index = await listIndex();
    HistoryIndexEntry? latestUndoable;
    for (final entry in index) {
      if (!entry.undone) {
        latestUndoable = entry;
        break;
      }
    }
    if (latestUndoable == null) return null;
    return undoBatch(latestUndoable.batchId);
  }

  Future<BatchLog> undoBatch(String batchId) async {
    final batch = await getBatch(batchId);
    if (batch == null) {
      throw StateError('Batch "$batchId" not found in $dataDirectory');
    }

    final undoMoves = <ExecutedMove>[];
    final successfulMoves = batch.moves.where((m) => m.succeeded).toList();

    for (final move in successfulMoves.reversed) {
      try {
        if (!await fs.exists(move.destinationPath)) {
          undoMoves.add(
            ExecutedMove(
              sourcePath: move.destinationPath,
              destinationPath: move.sourcePath,
              succeeded: false,
              errorMessage: 'Moved file missing at ${move.destinationPath}',
            ),
          );
          continue;
        }

        final restoreTarget = await _resolveRestoreTarget(move.sourcePath);
        await fs.ensureDirectory(VirtualPath.dirname(restoreTarget));
        await fs.moveFile(move.destinationPath, restoreTarget);
        undoMoves.add(
          ExecutedMove(
            sourcePath: move.destinationPath,
            destinationPath: restoreTarget,
            succeeded: true,
          ),
        );
      } catch (e) {
        undoMoves.add(
          ExecutedMove(
            sourcePath: move.destinationPath,
            destinationPath: move.sourcePath,
            succeeded: false,
            errorMessage: e.toString(),
          ),
        );
      }
    }

    // Remove created directories deepest-first, only if empty.
    final sortedDirs = List<String>.from(batch.createdDirectories)
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final dir in sortedDirs) {
      try {
        if (await fs.exists(dir) && await fs.isDirectoryEmpty(dir)) {
          await fs.deleteEmptyDirectory(dir);
        }
      } catch (_) {
        // Never fail undo because an optional empty directory could not be removed.
      }
    }

    final now = DateTime.now().toUtc();
    final index = await listIndex();
    final updatedIndex = index
        .map((e) => e.batchId == batchId
            ? e.copyWith(undone: true, undoneAt: now)
            : e)
        .toList();
    await _saveIndex(updatedIndex);

    return BatchLog(
      batchId: _uuid.v4(),
      executedAt: now,
      targetDirectory: batch.targetDirectory,
      moves: List<ExecutedMove>.unmodifiable(undoMoves),
      createdDirectories: const [],
    );
  }

  Future<String> _resolveRestoreTarget(String originalSourcePath) async {
    if (!await fs.exists(originalSourcePath)) {
      return originalSourcePath;
    }

    final dir = VirtualPath.dirname(originalSourcePath);
    final filename = VirtualPath.basename(originalSourcePath);
    final dotIndex = filename.lastIndexOf('.');
    final hasExt = dotIndex > 0;
    final stem = hasExt ? filename.substring(0, dotIndex) : filename;
    final ext = hasExt ? filename.substring(dotIndex) : '';

    var counter = 1;
    while (true) {
      final candidate = VirtualPath.join(dir, '$stem (restored $counter)$ext');
      if (!await fs.exists(candidate)) {
        return candidate;
      }
      counter++;
    }
  }

  Future<void> _saveIndex(List<HistoryIndexEntry> entries) async {
    await Directory(dataDirectory).create(recursive: true);
    final file = File(_indexPath);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert(entries.map((e) => e.toJson()).toList()),
    );
  }
}
