import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:tidyflow_core/tidyflow_core.dart';
import 'package:tidyflow_linux/tidyflow_linux.dart';

class TidyFlowController extends ChangeNotifier {
  TidyFlowController({
    FileSystemAdapter? fs,
    NotifierPort? notifier,
    XdgPaths? xdgPaths,
    HistoryStore? historyStore,
    RuleConfig? initialConfig,
    String? initialTargetDirectory,
    AiClassifier? aiClassifier,
    http.Client? httpClient,
    this.autoCheckOllama = true,
  })  : _fs = fs ?? LinuxFileSystemAdapter(),
        _notifier = notifier ?? LinuxNotifier(),
        _xdg = xdgPaths ?? XdgPaths(),
        _httpClient = httpClient ?? http.Client() {
    _historyStore = historyStore ??
        HistoryStore(
          dataDirectory: _xdg.historyDir,
          fs: _fs,
        );
    _aiClassifier = aiClassifier ??
        AiClassifier(
          fs: _fs,
          httpClient: _httpClient,
          cacheFilePath: _xdg.aiCacheFilePath,
        );
    _config = initialConfig ?? RuleConfig.defaults();
    _targetDirectory = initialTargetDirectory ?? '/tmp/tidyflow_sandbox';
    _watchedDirectories.add(_targetDirectory);
  }

  final FileSystemAdapter _fs;
  final NotifierPort _notifier;
  final XdgPaths _xdg;
  final http.Client _httpClient;
  final bool autoCheckOllama;
  late final HistoryStore _historyStore;
  late final AiClassifier _aiClassifier;

  late RuleConfig _config;
  late String _targetDirectory;

  ExecutionPlan? _currentPlan;
  final Set<String> _selectedSourcePaths = {};
  OperationAction? _filterAction;
  String _searchQuery = '';

  bool _isScanning = false;
  bool _isExecuting = false;
  bool _isWatching = false;
  bool _ollamaOnline = false;
  bool _checkingOllama = false;
  String? _statusMessage;
  String? _errorMessage;

  final List<String> _watchedDirectories = [];
  final List<FolderWatcher> _watchers = [];
  final List<StreamSubscription<BatchLog>> _watchBatchSubs = [];
  final List<StreamSubscription<Object>> _watchErrorSubs = [];
  final List<String> _watcherLogs = [];

  List<HistoryIndexEntry> _historyEntries = const [];
  final Map<String, BatchLog> _batchCache = {};

  RuleConfig get config => _config;
  String get targetDirectory => _targetDirectory;
  String get rulesFilePath => _xdg.rulesFilePath;
  ExecutionPlan? get currentPlan => _currentPlan;
  Set<String> get selectedSourcePaths => Set.unmodifiable(_selectedSourcePaths);
  OperationAction? get filterAction => _filterAction;
  String get searchQuery => _searchQuery;
  bool get isScanning => _isScanning;
  bool get isExecuting => _isExecuting;
  bool get isWatching => _isWatching;
  bool get ollamaOnline => _ollamaOnline;
  bool get checkingOllama => _checkingOllama;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  List<String> get watchedDirectories => List.unmodifiable(_watchedDirectories);
  List<String> get watcherLogs => List.unmodifiable(_watcherLogs);
  List<HistoryIndexEntry> get historyEntries => _historyEntries;

  bool get useAi => _config.aiConfig.enabled;
  bool get allowAutoRename => _config.aiConfig.allowAutoRename;
  int? get coldArchiveDays => _config.coldArchiveDays;
  String get ollamaEndpoint => _config.aiConfig.endpoint;
  String get ollamaModel => _config.aiConfig.model;

  List<MoveOperation> get filteredOperations {
    final plan = _currentPlan;
    if (plan == null) return const [];

    final query = _searchQuery.trim().toLowerCase();
    return plan.operations.where((op) {
      if (_filterAction != null && op.action != _filterAction) {
        return false;
      }
      if (query.isNotEmpty) {
        final nameMatch = p.basename(op.sourcePath).toLowerCase().contains(query);
        final catMatch = op.category.toLowerCase().contains(query);
        final reasonMatch = op.reason.toLowerCase().contains(query);
        if (!nameMatch && !catMatch && !reasonMatch) return false;
      }
      return true;
    }).toList(growable: false);
  }

  int get selectedActionableCount {
    final plan = _currentPlan;
    if (plan == null) return 0;
    return plan.actionableOperations
        .where((op) => _selectedSourcePaths.contains(op.sourcePath))
        .length;
  }

  Future<void> initialize() async {
    await loadRulesFromDisk();
    await refreshHistory();
    if (autoCheckOllama) {
      await checkOllamaStatus();
    }
  }

  Future<void> checkOllamaStatus() async {
    _checkingOllama = true;
    notifyListeners();
    try {
      final base = _config.aiConfig.endpoint.trim().replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.tryParse('$base/api/tags');
      if (uri == null) {
        _ollamaOnline = false;
      } else {
        final response = await _httpClient
            .get(uri)
            .timeout(const Duration(seconds: 2));
        _ollamaOnline = response.statusCode >= 200 && response.statusCode < 300;
      }
    } catch (_) {
      _ollamaOnline = false;
    } finally {
      _checkingOllama = false;
      notifyListeners();
    }
  }

  Future<void> loadRulesFromDisk() async {
    try {
      final file = File(_xdg.rulesFilePath);
      if (await file.exists()) {
        final content = await file.readAsString();
        _config = RuleConfig.fromYaml(content);
      }
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to parse rules.yaml: $e';
    }
    notifyListeners();
  }

  Future<void> updateAndSaveConfig(RuleConfig updated) async {
    _config = updated;
    await persistCurrentConfig();
  }

  Future<void> persistCurrentConfig() async {
    try {
      final file = File(_xdg.rulesFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(_config.toYamlString());
      _errorMessage = null;
      _statusMessage = 'Saved rules to ${_xdg.rulesFilePath}';
    } catch (e) {
      _errorMessage = 'Failed to save rules.yaml: $e';
    }
    notifyListeners();
  }

  Future<void> saveRulesYaml(String yamlContent) async {
    try {
      final parsed = RuleConfig.fromYaml(yamlContent);
      final file = File(_xdg.rulesFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(yamlContent);
      _config = parsed;
      _errorMessage = null;
      _statusMessage = 'Saved rules to ${_xdg.rulesFilePath}';
    } catch (e) {
      _errorMessage = 'Invalid rules YAML: $e';
    }
    notifyListeners();
  }

  Future<void> resetRulesToDefaults() async {
    _config = RuleConfig.defaults();
    _errorMessage = null;
    _statusMessage = 'Reset to built-in default rules (click Save to persist).';
    notifyListeners();
  }

  // Visual rules editing helpers
  void upsertExtensionCategory(String category, List<String> extensions) {
    final cleanCat = category.trim();
    if (cleanCat.isEmpty) return;
    final cleanedExts = extensions
        .map((e) => e.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), ''))
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    final updated = Map<String, List<String>>.from(_config.extensionCategories);
    updated[cleanCat] = List<String>.unmodifiable(cleanedExts);
    _config = _config.copyWith(
      extensionCategories: Map<String, List<String>>.unmodifiable(updated),
    );
    notifyListeners();
  }

  void removeExtensionCategory(String category) {
    final updated = Map<String, List<String>>.from(_config.extensionCategories)
      ..remove(category);
    _config = _config.copyWith(
      extensionCategories: Map<String, List<String>>.unmodifiable(updated),
    );
    notifyListeners();
  }

  void addKeywordRule(KeywordRule rule) {
    final updated = List<KeywordRule>.from(_config.keywordRules)..add(rule);
    _config = _config.copyWith(
      keywordRules: List<KeywordRule>.unmodifiable(updated),
    );
    notifyListeners();
  }

  void removeKeywordRuleAt(int index) {
    if (index < 0 || index >= _config.keywordRules.length) return;
    final updated = List<KeywordRule>.from(_config.keywordRules)
      ..removeAt(index);
    _config = _config.copyWith(
      keywordRules: List<KeywordRule>.unmodifiable(updated),
    );
    notifyListeners();
  }

  void addIgnoredExtension(String ext) {
    final cleaned = ext.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    if (cleaned.isEmpty) return;
    if (_config.ignoredExtensions.contains(cleaned)) return;
    _config = _config.copyWith(
      ignoredExtensions: List<String>.unmodifiable([
        ..._config.ignoredExtensions,
        cleaned,
      ]),
    );
    notifyListeners();
  }

  void removeIgnoredExtension(String ext) {
    _config = _config.copyWith(
      ignoredExtensions: List<String>.unmodifiable(
        _config.ignoredExtensions.where((e) => e != ext),
      ),
    );
    notifyListeners();
  }

  void setTargetDirectory(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    _targetDirectory = trimmed;
    _currentPlan = null;
    _selectedSourcePaths.clear();
    _errorMessage = null;
    notifyListeners();
  }

  void addWatchedDirectory(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty || _watchedDirectories.contains(trimmed)) return;
    _watchedDirectories.add(trimmed);
    notifyListeners();
  }

  void removeWatchedDirectory(String path) {
    if (_isWatching) return;
    _watchedDirectories.remove(path);
    notifyListeners();
  }

  void setFilterAction(OperationAction? action) {
    _filterAction = (_filterAction == action) ? null : action;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setAiEnabled(bool enabled) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(enabled: enabled),
    );
    notifyListeners();
    if (enabled && autoCheckOllama) {
      unawaited(checkOllamaStatus());
    }
  }

  void setAllowAutoRename(bool enabled) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(allowAutoRename: enabled),
    );
    notifyListeners();
  }

  void updateAiSettings({
    String? endpoint,
    String? model,
    bool? allowAutoRename,
  }) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(
        endpoint: endpoint?.trim().isNotEmpty == true ? endpoint!.trim() : null,
        model: model?.trim().isNotEmpty == true ? model!.trim() : null,
        allowAutoRename: allowAutoRename,
      ),
    );
    notifyListeners();
  }

  void setColdArchiveDays(int? days) {
    _config = days == null
        ? _config.copyWith(clearColdArchiveDays: true)
        : _config.copyWith(coldArchiveDays: days);
    notifyListeners();
  }

  void toggleOperationSelected(String sourcePath, bool selected) {
    if (selected) {
      _selectedSourcePaths.add(sourcePath);
    } else {
      _selectedSourcePaths.remove(sourcePath);
    }
    notifyListeners();
  }

  void selectAllActionable() {
    final plan = _currentPlan;
    if (plan == null) return;
    _selectedSourcePaths
      ..clear()
      ..addAll(plan.actionableOperations.map((op) => op.sourcePath));
    notifyListeners();
  }

  void deselectAll() {
    _selectedSourcePaths.clear();
    notifyListeners();
  }

  Planner _buildPlanner() {
    return Planner(
      fs: _fs,
      config: _config,
      ruleEngine: RuleEngine(aiClassifier: _aiClassifier),
    );
  }

  Future<void> scan() async {
    if (_isScanning) return;
    _isScanning = true;
    _errorMessage = null;
    _statusMessage = 'Scanning $_targetDirectory...';
    notifyListeners();

    try {
      final planner = _buildPlanner();
      final plan = await planner.buildPlan(
        _targetDirectory,
        useAi: _config.aiConfig.enabled,
      );
      _currentPlan = plan;
      _selectedSourcePaths
        ..clear()
        ..addAll(plan.actionableOperations.map((op) => op.sourcePath));
      _statusMessage =
          'Dry-run ready: ${plan.moveCount} move(s), ${plan.duplicateCount} duplicate(s), ${plan.skipCount} skipped.';
    } catch (e) {
      _errorMessage = 'Scan failed: $e';
      _statusMessage = null;
    } finally {
      _isScanning = false;
      notifyListeners();
    }
  }

  Future<BatchLog?> executeSelected() async {
    final plan = _currentPlan;
    if (plan == null || _isExecuting || selectedActionableCount == 0) {
      return null;
    }

    _isExecuting = true;
    _errorMessage = null;
    _statusMessage = 'Applying $selectedActionableCount selected move(s)...';
    notifyListeners();

    try {
      final executor = Executor(
        fs: _fs,
        historyStore: _historyStore,
        notifier: _notifier,
      );
      final batch = await executor.execute(
        plan,
        selectedSourcePaths: Set<String>.from(_selectedSourcePaths),
      );
      _statusMessage =
          'Batch ${batch.batchId.substring(0, 8)} applied: ${batch.successCount} moved, ${batch.failureCount} failed.';
      if (batch.failureCount > 0) {
        final firstErr = batch.moves.firstWhere((m) => !m.succeeded).errorMessage;
        _errorMessage = '${batch.failureCount} move(s) failed ($firstErr)';
      }

      await refreshHistory();
      final updatedPlan = await _buildPlanner().buildPlan(
        _targetDirectory,
        useAi: _config.aiConfig.enabled,
      );
      _currentPlan = updatedPlan;
      _selectedSourcePaths
        ..clear()
        ..addAll(updatedPlan.actionableOperations.map((op) => op.sourcePath));
      return batch;
    } catch (e) {
      _errorMessage = 'Execution failed: $e';
      return null;
    } finally {
      _isExecuting = false;
      notifyListeners();
    }
  }

  Future<void> refreshHistory() async {
    _historyEntries = await _historyStore.listIndex();
    for (final entry in _historyEntries) {
      if (!_batchCache.containsKey(entry.batchId)) {
        final batch = await _historyStore.getBatch(entry.batchId);
        if (batch != null) {
          _batchCache[entry.batchId] = batch;
        }
      }
    }
    notifyListeners();
  }

  BatchLog? getBatchDetails(String batchId) => _batchCache[batchId];

  Future<void> undoLast() async {
    _errorMessage = null;
    try {
      final undoLog = await _historyStore.undoLast();
      if (undoLog == null) {
        _statusMessage = 'Nothing left to undo.';
      } else {
        _statusMessage =
            'Undid batch: ${undoLog.successCount} restored, ${undoLog.failureCount} failed.';
      }
      await refreshHistory();
      if (_currentPlan != null) {
        await scan();
      }
    } catch (e) {
      _errorMessage = 'Undo failed: $e';
    }
    notifyListeners();
  }

  Future<void> undoBatch(String batchId) async {
    _errorMessage = null;
    try {
      final undoLog = await _historyStore.undoBatch(batchId);
      _statusMessage =
          'Undid batch ${batchId.substring(0, 8)}: ${undoLog.successCount} restored, ${undoLog.failureCount} failed.';
      await refreshHistory();
      if (_currentPlan != null) {
        await scan();
      }
    } catch (e) {
      _errorMessage = 'Undo failed: $e';
    }
    notifyListeners();
  }

  Future<void> toggleWatchMode() async {
    if (_isWatching) {
      await stopWatchMode();
    } else {
      await startWatchMode();
    }
  }

  Future<void> startWatchMode() async {
    if (_isWatching) return;
    _errorMessage = null;

    if (_watchedDirectories.isEmpty) {
      _errorMessage = 'Add at least one directory to watch.';
      notifyListeners();
      return;
    }

    for (final dir in _watchedDirectories) {
      if (!await _fs.exists(dir)) {
        _errorMessage = 'Watched directory does not exist: $dir';
        notifyListeners();
        return;
      }
    }

    final executor = Executor(
      fs: _fs,
      historyStore: _historyStore,
      notifier: _notifier,
    );

    for (final dir in _watchedDirectories) {
      final watcher = FolderWatcher(
        targetDirectory: dir,
        planner: _buildPlanner(),
        executor: executor,
        useAi: _config.aiConfig.enabled,
      );
      _watchBatchSubs.add(
        watcher.batches.listen((batch) async {
          _watcherLogs.insert(
            0,
            '[${batch.executedAt.toLocal().toString().split('.').first}] ($dir) Organized ${batch.successCount} file(s) — Batch ${batch.batchId.substring(0, 8)}',
          );
          if (_watcherLogs.length > 100) {
            _watcherLogs.removeLast();
          }
          await refreshHistory();
          notifyListeners();
        }),
      );
      _watchErrorSubs.add(
        watcher.errors.listen((err) {
          _watcherLogs.insert(0, '[ERROR] ($dir) $err');
          notifyListeners();
        }),
      );
      await watcher.start();
      _watchers.add(watcher);
      _watcherLogs.insert(0, 'Started watching $dir');
    }

    _isWatching = true;
    _statusMessage =
        'Watch mode active on ${_watchedDirectories.length} folder(s).';
    notifyListeners();
  }

  Future<void> stopWatchMode() async {
    if (!_isWatching) return;
    for (final sub in _watchBatchSubs) {
      await sub.cancel();
    }
    for (final sub in _watchErrorSubs) {
      await sub.cancel();
    }
    for (final watcher in _watchers) {
      await watcher.dispose();
    }
    _watchBatchSubs.clear();
    _watchErrorSubs.clear();
    _watchers.clear();
    _isWatching = false;
    _watcherLogs.insert(0, 'Stopped watch mode.');
    _statusMessage = 'Watch mode stopped.';
    notifyListeners();
  }

  @override
  void dispose() {
    for (final sub in _watchBatchSubs) {
      unawaited(sub.cancel());
    }
    for (final sub in _watchErrorSubs) {
      unawaited(sub.cancel());
    }
    for (final watcher in _watchers) {
      unawaited(watcher.dispose());
    }
    super.dispose();
  }
}
