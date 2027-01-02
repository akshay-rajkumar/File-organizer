import 'dart:io';

import 'package:path/path.dart' as p;

import '../config/smart_rename_rules.dart';
import '../models/smart_rename_models.dart';
import '../ports/smart_rename_ports.dart';
import 'document_classifier.dart';
import 'filename_generation_service.dart';
import 'filename_sanitizer.dart';
import 'personalization_store.dart';
import 'rename_history_repository.dart';

class BatchExecutionItem {
  const BatchExecutionItem({
    required this.sourcePath,
    required this.desiredFullFileName,
    this.sourceUri,
    this.confidenceLevel = ConfidenceLevel.medium,
    this.categoryLabel = 'General',
  });

  final String sourcePath;
  final String desiredFullFileName;
  final String? sourceUri;
  final ConfidenceLevel confidenceLevel;
  final String categoryLabel;
}

class SmartRenamePipeline {
  SmartRenamePipeline({
    required ContentExtractionService extractionService,
    required SafeRenamePort safeRenamePort,
    required RenameHistoryRepository historyRepository,
    SmartRenameRuleCatalog? catalog,
    DocumentClassifier? classifier,
    FilenameGenerationService? generationService,
    RenameConflictResolver? conflictResolver,
    PersonalizationStore? personalizationStore,
  })  : _extractionService = extractionService,
        _safeRenamePort = safeRenamePort,
        _historyRepository = historyRepository,
        _classifier =
            classifier ?? DocumentClassifier(catalog: catalog),
        _generationService =
            generationService ??
                FilenameGenerationService(
                  personalizationStore: personalizationStore,
                ),
        _conflictResolver =
            conflictResolver ?? const RenameConflictResolver(),
        _personalizationStore = personalizationStore;

  final ContentExtractionService _extractionService;
  final SafeRenamePort _safeRenamePort;
  final RenameHistoryRepository _historyRepository;
  final DocumentClassifier _classifier;
  final FilenameGenerationService _generationService;
  final RenameConflictResolver _conflictResolver;
  final PersonalizationStore? _personalizationStore;

  Future<SmartRenameSuggestion> analyzeFile({
    required String sourcePath,
    required RenamePreferences preferences,
    String? sourceUri,
    String? mimeType,
    Set<String>? siblingNamesInDir,
    Set<String>? plannedBatchNames,
    PersonalizationStore? personalizationOverride,
  }) async {
    final extracted = await _extractionService.extract(
      sourcePath: sourcePath,
      sourceUri: sourceUri,
      mimeType: mimeType,
    );
    final classification = _classifier.classify(extracted);
    final rawSuggestion = _generationService.generate(
      content: extracted,
      classification: classification,
      preferences: preferences,
      personalizationOverride: personalizationOverride ?? _personalizationStore,
    );

    if (!rawSuggestion.isSupported) return rawSuggestion;

    final siblings = siblingNamesInDir ??
        await _listSiblingsSafe(p.dirname(sourcePath));
    final resolvedFull = _conflictResolver.resolveUniqueFileName(
      desiredBaseName: rawSuggestion.recommendedBaseName,
      originalExtension: rawSuggestion.extension,
      currentFileName: rawSuggestion.originalFileName,
      existingSiblingNames: siblings,
      plannedBatchNames: plannedBatchNames ?? <String>{},
      maxBaseLength: preferences.maxLength,
      separator: preferences.namingStyle == NamingStyle.snakeCase
          ? SeparatorStyle.underscore
          : preferences.separator,
    );
    final ext = rawSuggestion.extension;
    final resolvedBase =
        ext.isNotEmpty && resolvedFull.toLowerCase().endsWith(ext)
            ? resolvedFull.substring(0, resolvedFull.length - ext.length)
            : resolvedFull;

    return rawSuggestion.copyWithResolvedName(
      resolvedBaseName: resolvedBase,
      resolvedFileName: resolvedFull,
    );
  }

  /// Executes renames sequentially using safe in-place operations, records a
  /// pending batch first for crash recovery, and persists each final status.
  Future<RenameBatchRecord> executeBatch({
    required String targetDirectory,
    required List<BatchExecutionItem> items,
    void Function(int completed, int total, String currentFileName)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final now = DateTime.now().toUtc();
    final batchId = _historyRepository.newBatchId();

    // Pre-resolve any last-second collisions inside the confirmed execution list.
    final resolvedRequests = <({
      BatchExecutionItem item,
      String finalFileName,
      String parentDir,
      int? fileSize,
    })>[];
    final plannedNamesByDir = <String, Set<String>>{};
    final siblingsByDir = <String, Set<String>>{};

    for (final item in items) {
      final parentDir = p.dirname(item.sourcePath);
      final siblings = siblingsByDir[parentDir] ??=
          await _listSiblingsSafe(parentDir);
      final planned = plannedNamesByDir[parentDir] ??= <String>{};

      final oldExt = p.extension(item.sourcePath).toLowerCase();
      final desiredBase = oldExt.isNotEmpty &&
              item.desiredFullFileName.toLowerCase().endsWith(oldExt)
          ? item.desiredFullFileName.substring(
              0,
              item.desiredFullFileName.length - oldExt.length,
            )
          : p.basenameWithoutExtension(item.desiredFullFileName);

      final resolvedName = _conflictResolver.resolveUniqueFileName(
        desiredBaseName: desiredBase,
        originalExtension: oldExt,
        currentFileName: p.basename(item.sourcePath),
        existingSiblingNames: siblings,
        plannedBatchNames: planned,
        maxBaseLength: 100,
      );

      final sourceFile = File(item.sourcePath);
      final size = await sourceFile.exists()
          ? (await sourceFile.stat()).size
          : null;

      resolvedRequests.add((
        item: item,
        finalFileName: resolvedName,
        parentDir: parentDir,
        fileSize: size,
      ));
    }

    final initialOps = <RenameOperationRecord>[
      for (final req in resolvedRequests)
        RenameOperationRecord(
          operationId: _historyRepository.newOperationId(),
          originalPath: req.item.sourcePath,
          originalFileName: p.basename(req.item.sourcePath),
          targetPath: p.join(req.parentDir, req.finalFileName),
          targetFileName: req.finalFileName,
          status: RenameOperationStatus.pending,
          createdAt: now,
          originalUri: req.item.sourceUri,
          fileSizeBytes: req.fileSize,
          confidenceLevel: req.item.confidenceLevel,
          categoryLabel: req.item.categoryLabel,
        ),
    ];

    var batch = RenameBatchRecord(
      batchId: batchId,
      executedAt: now,
      targetDirectory: targetDirectory,
      operations: initialOps,
    );
    await _historyRepository.recordPendingBatch(batch);

    final updatedOps = List<RenameOperationRecord>.from(initialOps);

    for (var i = 0; i < resolvedRequests.length; i++) {
      if (isCancelled?.call() == true) {
        batch = batch.copyWith(
          operations: updatedOps,
          wasInterrupted: true,
          completedAt: DateTime.now().toUtc(),
        );
        await _historyRepository.updateBatch(batch);
        return batch;
      }

      final req = resolvedRequests[i];
      final op = updatedOps[i];
      onProgress?.call(i, resolvedRequests.length, op.originalFileName);

      final outcome = await _safeRenamePort.renameFile(
        SafeRenameRequest(
          sourcePath: req.item.sourcePath,
          sourceUri: req.item.sourceUri,
          newFileName: req.finalFileName,
          expectedFileSizeBytes: req.fileSize,
        ),
      );

      if (outcome.success) {
        updatedOps[i] = op.copyWith(
          status: RenameOperationStatus.completed,
          targetPath: outcome.newPath ?? op.targetPath,
          targetFileName: outcome.newFileName,
          targetUri: outcome.newUri,
          updatedAt: DateTime.now().toUtc(),
        );
      } else {
        updatedOps[i] = op.copyWith(
          status: RenameOperationStatus.failed,
          updatedAt: DateTime.now().toUtc(),
          errorMessage: outcome.errorMessage ?? 'Rename failed',
        );
      }

      batch = batch.copyWith(operations: updatedOps);
      await _historyRepository.updateBatch(batch);
    }

    onProgress?.call(resolvedRequests.length, resolvedRequests.length, '');
    batch = batch.copyWith(
      operations: updatedOps,
      completedAt: DateTime.now().toUtc(),
    );
    await _historyRepository.updateBatch(batch);
    return batch;
  }

  Future<Set<String>> _listSiblingsSafe(String dirPath) async {
    final result = <String>{};
    try {
      final dir = Directory(dirPath);
      if (await dir.exists()) {
        await for (final e in dir.list(followLinks: false)) {
          result.add(p.basename(e.path));
        }
      }
    } catch (_) {}
    return result;
  }
}
