import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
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
  })  : _fs = fs ?? LinuxFileSystemAdapter(),
        _notifier = notifier ?? LinuxNotifier(),
        _xdg = xdgPaths ?? XdgPaths() {
    _historyStore = historyStore ??
        HistoryStore(
          dataDirectory: _xdg.historyDir,
          fs: _fs,
        );
    _aiClassifier = aiClassifier ??
        AiClassifier(
          fs: _fs,
          cacheFilePath: _xdg.aiCacheFilePath,
        );
    _config = initialConfig ?? RuleConfig.defaults();
    _targetDirectory = initialTargetDirectory ?? '/tmp/tidyflow_sandbox';
  }

  final FileSystemAdapter _fs;
  final NotifierPort _notifier;
  final XdgPaths _xdg;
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
  String? _statusMessage;
  String? _errorMessage;

  FolderWatcher? _watcher;
  StreamSubscription<BatchLog>? _watchBatchSub;
  StreamSubscription<Object>? _watchErrorSub;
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
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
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
    _statusMessage = 'Loaded built-in default rules (save to persist).';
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
  }

  void setAllowAutoRename(bool enabled) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(allowAutoRename: enabled),
    );
    notifyListeners();
  }

  void updateAiEndpointAndModel({String? endpoint, String? model}) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(
        endpoint: endpoint?.trim().isNotEmpty == true ? endpoint!.trim() : null,
        model: model?.trim().isNotEmpty == true ? model!.trim() : null,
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
    _statusMessage = 'Organizing $selectedActionableCount file(s)...';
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
          'Batch complete: ${batch.successCount} moved, ${batch.failureCount} failed.';
      if (batch.failureCount > 0) {
        final firstErr = batch.moves.firstWhere((m) => !m.succeeded).errorMessage;
        _errorMessage = '${batch.failureCount} move(s) failed ($firstErr)';
      }

      await refreshHistory();
      // Rescan to reflect updated directory state cleanly.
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

    if (!await _fs.exists(_targetDirectory)) {
      _errorMessage = 'Directory does not exist: $_targetDirectory';
      notifyListeners();
      return;
    }

    final executor = Executor(
      fs: _fs,
      historyStore: _historyStore,
      notifier: _notifier,
    );
    final watcher = FolderWatcher(
      targetDirectory: _targetDirectory,
      planner: _buildPlanner(),
      executor: executor,
      useAi: _config.aiConfig.enabled,
    );

    _watchBatchSub = watcher.batches.listen((batch) async {
      _watcherLogs.insert(
        0,
        '[${batch.executedAt.toLocal().toString().split('.').first}] Organized ${batch.successCount} file(s)',
      );
      if (_watcherLogs.length > 50) {
        _watcherLogs.removeLast();
      }
      await refreshHistory();
      notifyListeners();
    });
    _watchErrorSub = watcher.errors.listen((err) {
      _watcherLogs.insert(0, '[ERROR] $err');
      notifyListeners();
    });

    await watcher.start();
    _watcher = watcher;
    _isWatching = true;
    _watcherLogs.insert(0, 'Started watching $_targetDirectory');
    _statusMessage = 'Watch mode active on $_targetDirectory';
    notifyListeners();
  }

  Future<void> stopWatchMode() async {
    if (!_isWatching) return;
    await _watchBatchSub?.cancel();
    await _watchErrorSub?.cancel();
    await _watcher?.dispose();
    _watcher = null;
    _isWatching = false;
    _watcherLogs.insert(0, 'Stopped watching $_targetDirectory');
    _statusMessage = 'Watch mode stopped.';
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_watchBatchSub?.cancel());
    unawaited(_watchErrorSub?.cancel());
    unawaited(_watcher?.dispose());
    super.dispose();
  }
}
