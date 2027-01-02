import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

enum SmartRenameReviewDecision { accepted, keptOriginal, skipped }

class SmartRenameController extends ChangeNotifier {
  SmartRenameController({
    required AndroidStoragePaths storagePaths,
    AndroidStorageBridge? bridge,
    ContentExtractionService? extractionService,
    SafeRenamePort? safeRenamePort,
    RenameHistoryRepository? historyRepository,
    SmartRenameRuleCatalog? catalog,
    this.onFilesUpdated,
  })  : _paths = storagePaths,
        _bridge = bridge,
        _historyRepository = historyRepository ??
            RenameHistoryRepository(dataDirectory: storagePaths.renameHistoryDir),
        _safeRenamePort = safeRenamePort ??
            (bridge != null
                ? AndroidSafeRenameAdapter(bridge)
                : const DirectFileSafeRenameAdapter()),
        _extractionService = extractionService ??
            ContentExtractionService(
              extractors: [
                if (bridge != null) AndroidNativeContentExtractor(bridge),
                const TextFileContentExtractor(),
              ],
            ),
        _catalog = catalog ?? SmartRenameRuleCatalog.defaults() {
    _pipeline = _buildPipeline();
  }

  final AndroidStoragePaths _paths;
  final AndroidStorageBridge? _bridge;
  final RenameHistoryRepository _historyRepository;
  final SafeRenamePort _safeRenamePort;
  final ContentExtractionService _extractionService;
  SmartRenameRuleCatalog _catalog;
  late SmartRenamePipeline _pipeline;

  /// Optional callback invoked when renames or undos change filenames on disk.
  final Future<void> Function(List<({String oldPath, String newPath})> changes)?
      onFilesUpdated;

  static const int _maxCachedSuggestions = 160;

  RenamePreferences _preferences = const RenamePreferences();
  PersonalizationStore _personalizationStore = PersonalizationStore();
  final LinkedHashMap<String, SmartRenameSuggestion> _suggestionCache =
      LinkedHashMap();
  final Set<String> _dismissedDiscoverySignatures = {};
  final Set<String> _dismissedDirectoryNotices = {};

  DiscoveryScanResult? _discoveryResult;
  bool _isScanningDiscovery = false;

  List<RenameBatchRecord> _historyBatches = const [];
  List<RenameBatchRecord> _recoveredBatches = const [];

  // Bulk review state
  List<SmartRenameSuggestion> _reviewSuggestions = const [];
  final Set<String> _reviewSelectedPaths = {};
  final Map<String, String> _customEditedNames = {};
  final Map<String, SmartRenameReviewDecision> _reviewDecisions = {};
  final List<SmartRenameSuggestion> _recentSuggestions = [];
  ConfidenceLevel? _confidenceFilter;
  bool _isAnalyzingBatch = false;
  int _analysisDone = 0;
  int _analysisTotal = 0;
  int _analysisGeneration = 0;
  bool _cancelBatchAnalysis = false;
  bool _isExecuting = false;
  bool _executionLock = false;
  bool _cancelExecution = false;
  int _maxConcurrentAnalysis = 2;
  String? _lastError;

  RenamePreferences get preferences => _preferences;
  bool get personalizationEnabled => _personalizationStore.enabled;
  List<PersonalizationRule> get personalizationRules =>
      _personalizationStore.rules;
  DiscoveryScanResult? get discoveryResult => _discoveryResult;
  bool get isScanningDiscovery => _isScanningDiscovery;
  List<RenameBatchRecord> get historyBatches => _historyBatches;
  List<RenameBatchRecord> get recoveredBatches => _recoveredBatches;

  List<SmartRenameSuggestion> get reviewSuggestions => _reviewSuggestions;
  List<SmartRenameSuggestion> get recentSuggestions =>
      List.unmodifiable(_recentSuggestions);
  Set<String> get reviewSelectedPaths => Set.unmodifiable(_reviewSelectedPaths);
  ConfidenceLevel? get confidenceFilter => _confidenceFilter;
  bool get isAnalyzingBatch => _isAnalyzingBatch;
  int get analysisDone => _analysisDone;
  int get analysisTotal => _analysisTotal;
  bool get isExecuting => _isExecuting;
  String? get lastError => _lastError;

  SmartRenameReviewDecision? decisionFor(String path) => _reviewDecisions[path];
  bool isManuallyEdited(String path) => _customEditedNames.containsKey(path);

  int get reviewAcceptedCount => _reviewSuggestions
      .where(
        (s) =>
            s.isSupported &&
            _reviewSelectedPaths.contains(s.sourcePath) &&
            !_customEditedNames.containsKey(s.sourcePath),
      )
      .length;

  int get reviewEditedCount => _reviewSuggestions
      .where(
        (s) =>
            s.isSupported &&
            _reviewSelectedPaths.contains(s.sourcePath) &&
            _customEditedNames.containsKey(s.sourcePath),
      )
      .length;

  int get reviewKeptOriginalCount => _reviewSuggestions
      .where((s) => !_reviewSelectedPaths.contains(s.sourcePath))
      .length;

  int get reviewNeedsAttentionCount => _reviewSuggestions
      .where(
        (s) =>
            s.isSupported &&
            s.confidenceLevel != ConfidenceLevel.high &&
            _reviewDecisions[s.sourcePath] == null,
      )
      .length;

  bool get showDiscoveryBanner {
    final res = _discoveryResult;
    if (res == null || !res.hasCandidates) return false;
    return !_dismissedDirectoryNotices.contains(res.scannedDirectory);
  }

  List<SmartRenameSuggestion> get filteredReviewSuggestions {
    final filter = _confidenceFilter;
    if (filter == null) return _reviewSuggestions;
    return _reviewSuggestions
        .where((s) => s.confidenceLevel == filter)
        .toList(growable: false);
  }

  int get selectedReviewCount {
    var count = 0;
    for (final s in _reviewSuggestions) {
      if (s.isSupported && _reviewSelectedPaths.contains(s.sourcePath)) {
        count++;
      }
    }
    return count;
  }

  SmartRenamePipeline _buildPipeline() {
    return SmartRenamePipeline(
      extractionService: _extractionService,
      safeRenamePort: _safeRenamePort,
      historyRepository: _historyRepository,
      catalog: _catalog,
      personalizationStore: _personalizationStore,
    );
  }

  Future<void> initialize({DevicePerformanceTier? deviceTier}) async {
    if (deviceTier == DevicePerformanceTier.low) {
      _maxConcurrentAnalysis = 1;
    } else {
      _maxConcurrentAnalysis = 2;
    }

    await Future.wait([
      _loadPreferences(),
      _loadDismissedDiscovery(),
      _loadOptionalCustomRules(),
      _loadPersonalization(),
    ]);

    _recoveredBatches = await _historyRepository.recoverUnfinishedBatches();
    _historyBatches = await _historyRepository.listBatches();
    notifyListeners();
  }

  void evictCachesOnMemoryPressure() {
    _suggestionCache.clear();
  }

  Future<void> _loadOptionalCustomRules() async {
    try {
      final f = File(_paths.smartRenameRulesFilePath);
      if (!await f.exists()) return;
      final content = await f.readAsString();
      _catalog = SmartRenameRuleCatalog.fromYaml(content);
      _pipeline = _buildPipeline();
    } catch (_) {
      // Keep bundled defaults cleanly.
    }
  }

  Future<void> _loadPreferences() async {
    try {
      final file = File(_paths.renamePreferencesFilePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        _preferences = RenamePreferences.fromJson(decoded);
      }
    } catch (_) {
      // Keep defaults on malformed file.
    }
  }

  Future<void> _loadPersonalization() async {
    try {
      _personalizationStore = await PersonalizationStore.loadFromFile(
        _paths.personalizationRulesFilePath,
      );
      _pipeline = _buildPipeline();
    } catch (_) {
      _personalizationStore = PersonalizationStore();
    }
  }

  Future<void> _savePersonalization() async {
    try {
      await _personalizationStore.saveToFile(_paths.personalizationRulesFilePath);
    } catch (_) {}
  }

  Future<void> setPersonalizationEnabled(bool value) async {
    _personalizationStore.enabled = value;
    _suggestionCache.clear();
    notifyListeners();
    await _savePersonalization();
  }

  Future<bool> addManualPersonalizationRule({
    required String sourcePhrase,
    required String preferredToken,
  }) async {
    final added = _personalizationStore.addOrUpdateManualRule(
      sourcePhrase: sourcePhrase,
      preferredToken: preferredToken,
    );
    if (!added) return false;
    _suggestionCache.clear();
    notifyListeners();
    await _savePersonalization();
    return true;
  }

  Future<bool> updatePersonalizationRule({
    required String id,
    required String sourcePhrase,
    required String preferredToken,
  }) async {
    final ok = _personalizationStore.updateRuleById(
      id: id,
      sourcePhrase: sourcePhrase,
      preferredToken: preferredToken,
    );
    if (!ok) return false;
    _suggestionCache.clear();
    notifyListeners();
    await _savePersonalization();
    return true;
  }

  Future<void> deletePersonalizationRule(String id) async {
    _personalizationStore.removeRuleById(id);
    _suggestionCache.clear();
    notifyListeners();
    await _savePersonalization();
  }

  Future<void> clearPersonalizationRules() async {
    _personalizationStore.clearAll();
    _suggestionCache.clear();
    notifyListeners();
    await _savePersonalization();
  }

  Future<void> updatePreferences(RenamePreferences next) async {
    _preferences = next;
    _suggestionCache.clear();
    notifyListeners();
    try {
      final file = File(_paths.renamePreferencesFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(_preferences.toJson()),
      );
    } catch (_) {}
  }

  Future<void> _loadDismissedDiscovery() async {
    try {
      final file = File(_paths.renameDismissedFilePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        final sigs = (decoded['signatures'] as List<dynamic>? ?? const [])
            .map((e) => e.toString());
        final dirs = (decoded['directories'] as List<dynamic>? ?? const [])
            .map((e) => e.toString());
        _dismissedDiscoverySignatures.addAll(sigs);
        _dismissedDirectoryNotices.addAll(dirs);
      }
    } catch (_) {}
  }

  Future<void> _saveDismissedDiscovery() async {
    try {
      final file = File(_paths.renameDismissedFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'signatures': _dismissedDiscoverySignatures.take(500).toList(),
          'directories': _dismissedDirectoryNotices.toList(),
        }),
      );
    } catch (_) {}
  }

  void dismissDiscoveryBanner() {
    final res = _discoveryResult;
    if (res == null) return;
    _dismissedDirectoryNotices.add(res.scannedDirectory);
    for (final c in res.candidates) {
      _dismissedDiscoverySignatures.add(c.cacheSignature);
    }
    notifyListeners();
    unawaited(_saveDismissedDiscovery());
  }

  Future<DiscoveryScanResult> scanDiscoveryForDirectory(
    String directoryPath, {
    bool resetDirectoryDismissal = false,
  }) async {
    if (resetDirectoryDismissal) {
      _dismissedDirectoryNotices.remove(directoryPath);
    }
    _isScanningDiscovery = true;
    notifyListeners();
    try {
      final scanner = SmartRenameDiscoveryScanner(catalog: _catalog);
      final res = await scanner.scanDirectory(
        directoryPath,
        dismissedSignatures: _dismissedDiscoverySignatures,
      );
      _discoveryResult = res;
      return res;
    } finally {
      _isScanningDiscovery = false;
      notifyListeners();
    }
  }

  /// Generates a suggestion for a single file, utilizing cache keyed by
  /// path + modified timestamp + size when unchanged.
  Future<SmartRenameSuggestion> analyzeSingleFile(
    String sourcePath, {
    String? sourceUri,
    String? mimeType,
    bool forceRefresh = false,
  }) async {
    final file = File(sourcePath);
    final exists = await file.exists();
    final stat = exists ? await file.stat() : null;
    final sig = stat != null
        ? '$sourcePath|${stat.modified.millisecondsSinceEpoch}|${stat.size}'
        : null;

    if (!forceRefresh && sig != null && _suggestionCache.containsKey(sig)) {
      final cached = _suggestionCache.remove(sig)!;
      _suggestionCache[sig] = cached;
      return cached;
    }

    final suggestion = await _pipeline.analyzeFile(
      sourcePath: sourcePath,
      preferences: _preferences,
      sourceUri: sourceUri,
      mimeType: mimeType,
    );

    if (sig != null && suggestion.isSupported) {
      _putCache(sig, suggestion);
    }
    return suggestion;
  }

  void _putCache(String key, SmartRenameSuggestion suggestion) {
    if (_suggestionCache.length >= _maxCachedSuggestions) {
      _suggestionCache.remove(_suggestionCache.keys.first);
    }
    _suggestionCache[key] = suggestion;
  }

  /// Starts progressive, bounded concurrent analysis on a list of file paths
  /// and notifies listeners incrementally so UI stays smooth at 60/120fps.
  Future<void> startBatchAnalysis(
    List<String> paths, {
    Set<String>? preselectedPaths,
  }) async {
    final gen = ++_analysisGeneration;
    _cancelBatchAnalysis = false;
    _isAnalyzingBatch = true;
    _lastError = null;
    _reviewSuggestions = const [];
    _reviewSelectedPaths.clear();
    _customEditedNames.clear();
    _reviewDecisions.clear();
    _analysisDone = 0;
    _analysisTotal = paths.length;
    notifyListeners();

    if (paths.isEmpty) {
      _isAnalyzingBatch = false;
      notifyListeners();
      return;
    }

    final results = <SmartRenameSuggestion>[];
    final plannedByDir = <String, Set<String>>{};
    final siblingsByDir = <String, Set<String>>{};

    var nextIndex = 0;
    Future<void> worker() async {
      while (true) {
        if (_cancelBatchAnalysis || gen != _analysisGeneration) return;
        final idx = nextIndex++;
        if (idx >= paths.length) return;

        final filePath = paths[idx];
        final parentDir = p.dirname(filePath);
        final siblings = siblingsByDir[parentDir] ??=
            await _safeListSiblingNames(parentDir);
        final planned = plannedByDir[parentDir] ??= <String>{};

        SmartRenameSuggestion suggestion;
        try {
          suggestion = await _pipeline.analyzeFile(
            sourcePath: filePath,
            preferences: _preferences,
            siblingNamesInDir: siblings,
            plannedBatchNames: planned,
          );
        } catch (e) {
          suggestion = SmartRenameSuggestion(
            sourcePath: filePath,
            originalFileName: p.basename(filePath),
            extension: p.extension(filePath).toLowerCase(),
            fileSizeBytes: 0,
            modifiedAt: DateTime.now(),
            extractionSource: ExtractionSource.unsupported,
            classification: SmartRenameClassification(
              domain: DocumentDomain.general,
              subtype: DocumentSubtype.genericDocument,
              categoryLabel: 'General',
              documentTypeLabel: 'File',
              confidenceScore: 0.0,
              confidenceLevel: ConfidenceLevel.low,
              reason: 'Could not analyze file: $e',
            ),
            confidenceScore: 0.0,
            confidenceLevel: ConfidenceLevel.low,
            confidenceReason: 'Analysis error',
            recommendedBaseName: p.basenameWithoutExtension(filePath),
            recommendedFileName: p.basename(filePath),
            alternatives: const [],
            hasLowConfidenceFallback: true,
            isSupported: false,
            unsupportedReason: 'Unable to read this file.',
          );
        }

        if (_cancelBatchAnalysis || gen != _analysisGeneration) return;

        results.add(suggestion);
        _analysisDone++;
        if (suggestion.isSupported) {
          final isMeaningfullyDifferent = suggestion.recommendedFileName
                  .toLowerCase() !=
              suggestion.originalFileName.toLowerCase();
          // Never auto-select Needs Review (Medium) or Unsure (Low) items by default.
          final shouldAutoSelect = preselectedPaths != null
              ? preselectedPaths.contains(filePath)
              : (isMeaningfullyDifferent &&
                  suggestion.confidenceLevel == ConfidenceLevel.high);
          if (shouldAutoSelect) {
            _reviewSelectedPaths.add(filePath);
            _reviewDecisions[filePath] = SmartRenameReviewDecision.accepted;
          }
        }

        // Batch UI updates slightly to prevent rebuilding every single item on 100+ files.
        if (_analysisDone % 3 == 0 || _analysisDone == _analysisTotal) {
          _reviewSuggestions = List<SmartRenameSuggestion>.from(results);
          notifyListeners();
        }
      }
    }

    final workerCount = paths.length < _maxConcurrentAnalysis
        ? paths.length
        : _maxConcurrentAnalysis;
    await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);

    if (gen == _analysisGeneration) {
      _reviewSuggestions = List<SmartRenameSuggestion>.from(results);
      _isAnalyzingBatch = false;
      for (final s in _reviewSuggestions.where((e) => e.isSupported).take(20)) {
        _recentSuggestions.removeWhere((r) => r.sourcePath == s.sourcePath);
        _recentSuggestions.insert(0, s);
      }
      if (_recentSuggestions.length > 24) {
        _recentSuggestions.removeRange(24, _recentSuggestions.length);
      }
      notifyListeners();
    }
  }

  /// Finds all supported files directly inside [folderPath] and opens batch analysis.
  Future<List<String>> collectSupportedFilesInFolder(String folderPath) async {
    final dir = Directory(folderPath);
    if (!await dir.exists()) return const [];
    final paths = <String>[];
    await for (final entity in dir.list(recursive: false, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;
      if (SmartRenameRuleCatalog.isSupportedExtension(p.extension(name))) {
        paths.add(entity.path);
      }
    }
    paths.sort();
    return paths;
  }

  void cancelBatchAnalysis() {
    _cancelBatchAnalysis = true;
    _analysisGeneration++;
    _isAnalyzingBatch = false;
    notifyListeners();
  }

  void setConfidenceFilter(ConfidenceLevel? level) {
    _confidenceFilter = level;
    notifyListeners();
  }

  void toggleReviewSelection(String sourcePath, bool selected) {
    if (selected) {
      _reviewSelectedPaths.add(sourcePath);
      _reviewDecisions[sourcePath] = SmartRenameReviewDecision.accepted;
    } else {
      _reviewSelectedPaths.remove(sourcePath);
      _reviewDecisions[sourcePath] = SmartRenameReviewDecision.keptOriginal;
    }
    notifyListeners();
  }

  void acceptInReview(
    SmartRenameSuggestion suggestion, {
    String? customBaseOrFullName,
  }) {
    if (!suggestion.isSupported) return;
    if (customBaseOrFullName != null &&
        customBaseOrFullName.trim().isNotEmpty) {
      final sanitized = const FilenameSanitizer().buildFullFileName(
        baseName: customBaseOrFullName,
        originalExtension: suggestion.extension,
        maxBaseLength: 100,
        separator: _preferences.separator,
      );
      if (sanitized.toLowerCase() !=
          suggestion.recommendedFileName.toLowerCase()) {
        _customEditedNames[suggestion.sourcePath] = sanitized;
      } else {
        _customEditedNames.remove(suggestion.sourcePath);
      }
    }
    _reviewSelectedPaths.add(suggestion.sourcePath);
    _reviewDecisions[suggestion.sourcePath] = SmartRenameReviewDecision.accepted;
    notifyListeners();
  }

  void keepOriginalInReview(SmartRenameSuggestion suggestion) {
    _reviewSelectedPaths.remove(suggestion.sourcePath);
    _reviewDecisions[suggestion.sourcePath] =
        SmartRenameReviewDecision.keptOriginal;
    notifyListeners();
  }

  void selectAllEligible({bool includeLowConfidence = false}) {
    for (final s in _reviewSuggestions) {
      if (!s.isSupported) continue;
      if (!includeLowConfidence &&
          s.confidenceLevel == ConfidenceLevel.low) {
        continue;
      }
      _reviewSelectedPaths.add(s.sourcePath);
      _reviewDecisions[s.sourcePath] = SmartRenameReviewDecision.accepted;
    }
    notifyListeners();
  }

  void deselectAllReview() {
    _reviewSelectedPaths.clear();
    for (final s in _reviewSuggestions) {
      _reviewDecisions[s.sourcePath] = SmartRenameReviewDecision.keptOriginal;
    }
    notifyListeners();
  }

  String effectiveTargetFileName(SmartRenameSuggestion s) {
    return _customEditedNames[s.sourcePath] ?? s.recommendedFileName;
  }

  void setEditedFileName(SmartRenameSuggestion suggestion, String newBaseOrFull) {
    final sanitized = const FilenameSanitizer().buildFullFileName(
      baseName: newBaseOrFull,
      originalExtension: suggestion.extension,
      maxBaseLength: 100,
      separator: _preferences.separator,
    );
    _customEditedNames[suggestion.sourcePath] = sanitized;
    _reviewSelectedPaths.add(suggestion.sourcePath);
    _reviewDecisions[suggestion.sourcePath] = SmartRenameReviewDecision.accepted;
    notifyListeners();
  }

  Future<RenameBatchRecord?> executeSingleRename({
    required SmartRenameSuggestion suggestion,
    required String desiredBaseOrFullName,
    String? sourceUri,
  }) async {
    if (_executionLock) return null;
    _executionLock = true;
    _isExecuting = true;
    _lastError = null;
    notifyListeners();

    try {
      final finalFullName = const FilenameSanitizer().buildFullFileName(
        baseName: desiredBaseOrFullName,
        originalExtension: suggestion.extension,
        maxBaseLength: 100,
        separator: _preferences.separator,
      );

      final batch = await _pipeline.executeBatch(
        targetDirectory: p.dirname(suggestion.sourcePath),
        items: [
          BatchExecutionItem(
            sourcePath: suggestion.sourcePath,
            desiredFullFileName: finalFullName,
            sourceUri: sourceUri,
            confidenceLevel: suggestion.confidenceLevel,
            categoryLabel: suggestion.classification.categoryLabel,
          ),
        ],
      );

      await _postExecutionSync(batch);
      if (batch.completedCount > 0 && _personalizationStore.enabled) {
        final chosenBase = _stripExtension(finalFullName, suggestion.extension);
        if (chosenBase.toLowerCase() !=
            suggestion.recommendedBaseName.toLowerCase()) {
          final learned = _personalizationStore.recordConfirmedEdit(
            suggestedBaseName: suggestion.recommendedBaseName,
            userChosenBaseName: chosenBase,
          );
          if (learned) {
            unawaited(_savePersonalization());
          }
        }
      }
      return batch;
    } catch (e) {
      _lastError = 'Rename failed: $e';
      return null;
    } finally {
      _isExecuting = false;
      _executionLock = false;
      notifyListeners();
    }
  }

  Future<RenameBatchRecord?> executeSelectedBatch({
    required String targetDirectory,
    void Function(int completed, int total, String currentFileName)? onProgress,
  }) async {
    if (_executionLock) return null;
    final items = <BatchExecutionItem>[];
    for (final s in _reviewSuggestions) {
      if (!s.isSupported || !_reviewSelectedPaths.contains(s.sourcePath)) {
        continue;
      }
      items.add(
        BatchExecutionItem(
          sourcePath: s.sourcePath,
          desiredFullFileName: effectiveTargetFileName(s),
          confidenceLevel: s.confidenceLevel,
          categoryLabel: s.classification.categoryLabel,
        ),
      );
    }
    if (items.isEmpty) return null;

    _executionLock = true;
    _isExecuting = true;
    _cancelExecution = false;
    _lastError = null;
    notifyListeners();

    try {
      final editedSnapshot = <String, ({String suggested, String chosen})>{
        for (final s in _reviewSuggestions)
          if (_customEditedNames.containsKey(s.sourcePath))
            s.sourcePath: (
              suggested: s.recommendedBaseName,
              chosen: _stripExtension(
                _customEditedNames[s.sourcePath]!,
                s.extension,
              ),
            ),
      };
      final batch = await _pipeline.executeBatch(
        targetDirectory: targetDirectory,
        items: items,
        onProgress: onProgress,
        isCancelled: () => _cancelExecution,
      );
      if (batch.completedCount > 0 && _personalizationStore.enabled) {
        var anyLearned = false;
        for (final op in batch.operations) {
          if (op.status != RenameOperationStatus.completed) continue;
          final pair = editedSnapshot[op.originalPath];
          if (pair != null &&
              pair.chosen.toLowerCase() != pair.suggested.toLowerCase()) {
            anyLearned = _personalizationStore.recordConfirmedEdit(
                  suggestedBaseName: pair.suggested,
                  userChosenBaseName: pair.chosen,
                ) ||
                anyLearned;
          }
        }
        if (anyLearned) {
          unawaited(_savePersonalization());
        }
      }
      await _postExecutionSync(batch);
      return batch;
    } catch (e) {
      _lastError = 'Batch rename failed: $e';
      return null;
    } finally {
      _isExecuting = false;
      _executionLock = false;
      notifyListeners();
    }
  }

  void cancelExecution() {
    _cancelExecution = true;
  }

  Future<UndoRenameBatchResult> undoBatch(String batchId) async {
    final res = await _historyRepository.undoBatch(
      batchId: batchId,
      renamePort: _safeRenamePort,
    );
    final batch = await _historyRepository.loadBatch(batchId);
    if (batch != null) {
      final changes = batch.operations
          .where((o) => o.status == RenameOperationStatus.rolledBack)
          .map((o) => (oldPath: o.targetPath, newPath: o.originalPath))
          .toList();
      if (changes.isNotEmpty) {
        _suggestionCache.clear();
        await _notifyChanges(changes);
      }
    }
    await refreshHistory();
    return res;
  }

  Future<UndoRenameItemResult> undoSingleOperation(
    String batchId,
    String operationId,
  ) async {
    final batchBefore = await _historyRepository.loadBatch(batchId);
    final targetOp = batchBefore?.operations
        .where((o) => o.operationId == operationId)
        .firstOrNull;

    final res = await _historyRepository.undoOperation(
      batchId: batchId,
      operationId: operationId,
      renamePort: _safeRenamePort,
    );
    if (res.success && targetOp != null) {
      _suggestionCache.clear();
      await _notifyChanges([
        (oldPath: targetOp.targetPath, newPath: targetOp.originalPath),
      ]);
    }
    await refreshHistory();
    return res;
  }

  Future<void> refreshHistory() async {
    _historyBatches = await _historyRepository.listBatches();
    _recoveredBatches = _historyBatches
        .where((b) => b.wasInterrupted && b.pendingOrRecoveryCount > 0)
        .toList();
    notifyListeners();
  }

  void dismissRecoveredNotice() {
    _recoveredBatches = const [];
    notifyListeners();
  }

  Future<void> _postExecutionSync(RenameBatchRecord batch) async {
    final changes = batch.operations
        .where((o) => o.status == RenameOperationStatus.completed)
        .map((o) => (oldPath: o.originalPath, newPath: o.targetPath))
        .toList();

    final completedOriginals = changes.map((c) => c.oldPath).toSet();
    if (completedOriginals.isNotEmpty) {
      _reviewSuggestions = _reviewSuggestions
          .where((s) => !completedOriginals.contains(s.sourcePath))
          .toList(growable: false);
      _reviewSelectedPaths.removeAll(completedOriginals);
      for (final pth in completedOriginals) {
        _customEditedNames.remove(pth);
      }
      _suggestionCache.clear();
      await _notifyChanges(changes);
    }

    if (batch.failedCount > 0) {
      final firstFail = batch.operations
          .where((o) => o.status == RenameOperationStatus.failed)
          .firstOrNull;
      _lastError = firstFail?.errorMessage ??
          '${batch.failedCount} rename(s) could not complete.';
    }
    await refreshHistory();
  }

  Future<void> _notifyChanges(
    List<({String oldPath, String newPath})> changes,
  ) async {
    if (changes.isEmpty) return;
    if (_bridge != null) {
      unawaited(
        _bridge
            .notifyFilesMoved(
              changes
                  .map((c) => (oldPath: c.oldPath, newPath: c.newPath))
                  .toList(),
            )
            .catchError((_) => 0),
      );
    }
    if (onFilesUpdated != null) {
      await onFilesUpdated!(changes);
    }
  }

  Future<Set<String>> _safeListSiblingNames(String dirPath) async {
    final names = <String>{};
    try {
      final dir = Directory(dirPath);
      if (await dir.exists()) {
        await for (final e in dir.list(followLinks: false)) {
          names.add(p.basename(e.path));
        }
      }
    } catch (_) {}
    return names;
  }

  String _stripExtension(String fullName, String ext) {
    if (ext.isNotEmpty && fullName.toLowerCase().endsWith(ext.toLowerCase())) {
      return fullName.substring(0, fullName.length - ext.length);
    }
    return fullName;
  }

  String previewExample() {
    return FilenameGenerationService().buildPreferencesPreview(
      _preferences,
      personalizationStore: _personalizationStore,
    );
  }
}
