import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_linux/ordo_linux.dart';

import '../services/flutter_secret_store.dart';
import 'desktop_cleaner_controller.dart';

class DesktopDirectorySummary {
  const DesktopDirectorySummary({
    required this.fileCount,
    required this.totalBytes,
  });

  final int fileCount;
  final int totalBytes;
}

class OrdoController extends ChangeNotifier {
  OrdoController({
    FileSystemAdapter? fs,
    NotifierPort? notifier,
    XdgPaths? xdgPaths,
    HistoryStore? historyStore,
    RuleConfig? initialConfig,
    String? initialTargetDirectory,
    AiClassifier? aiClassifier,
    SecretStorePort? secretStore,
    http.Client? httpClient,
    LinuxStorageTools? storageTools,
    DesktopCleanerController? cleanerController,
    this.autoCheckOllama = true,
  })  : _fs = fs ?? LinuxFileSystemAdapter(),
        _notifier = notifier ?? LinuxNotifier(),
        _xdg = xdgPaths ?? XdgPaths(),
        _secretStore = secretStore ?? FlutterSecretStore(),
        _httpClient = httpClient ?? http.Client(),
        _storageTools = storageTools ?? LinuxStorageTools() {
    _historyStore = historyStore ??
        HistoryStore(
          dataDirectory: _xdg.historyDir,
          fs: _fs,
        );
    _aiClassifier = aiClassifier ??
        AiClassifier(
          fs: _fs,
          secretStore: _secretStore,
          httpClient: _httpClient,
          cacheFilePath: _xdg.aiCacheFilePath,
        );
    cleaner = cleanerController ??
        DesktopCleanerController(
          storageTools: _storageTools,
          homeDirProvider: () => _xdg.homeDir,
          xdgDataHomeProvider: () => _xdg.dataHome,
          xdgCacheHomeProvider: () => _xdg.cacheHome,
        );
    _config = initialConfig ?? RuleConfig.defaults();
    _targetDirectory = initialTargetDirectory ?? '/tmp/ordo_sandbox';
  }

  final FileSystemAdapter _fs;
  final NotifierPort _notifier;
  final XdgPaths _xdg;
  final SecretStorePort _secretStore;
  final http.Client _httpClient;
  final LinuxStorageTools _storageTools;
  final bool autoCheckOllama;
  late final HistoryStore _historyStore;
  late final AiClassifier _aiClassifier;
  late final DesktopCleanerController cleaner;
  DesktopDirectorySummary? _activeSummary;

  late RuleConfig _config;
  late String _targetDirectory;

  ExecutionPlan? _currentPlan;
  final Set<String> _selectedSourcePaths = {};
  int _filterSegmentIndex = 0; // 0: All, 1: Moves, 2: Duplicates, 3: Skipped
  String _searchQuery = '';

  bool _isDarkMode = true;
  bool _reduceTransparency = false;

  bool _isScanning = false;
  bool _isExecuting = false;
  bool _checkingAi = false;
  bool _hasStoredApiKey = false;
  AiHealthStatus? _aiHealthStatus;
  String? _secretStoreWarning;
  String? _statusMessage;
  String? _errorMessage;

  List<HistoryIndexEntry> _historyEntries = const [];
  final Map<String, BatchLog> _batchCache = {};

  RuleConfig get config => _config;
  String get targetDirectory => _targetDirectory;
  String get rulesFilePath => _xdg.rulesFilePath;
  String get uiPreferencesFilePath => p.join(_xdg.dataDir, 'ui_preferences.json');
  ExecutionPlan? get currentPlan => _currentPlan;
  Set<String> get selectedSourcePaths => Set.unmodifiable(_selectedSourcePaths);
  int get filterSegmentIndex => _filterSegmentIndex;
  String get searchQuery => _searchQuery;
  bool get isDarkMode => _isDarkMode;
  bool get reduceTransparency => _reduceTransparency;
  bool get isScanning => _isScanning;
  bool get isExecuting => _isExecuting;
  bool get checkingAi => _checkingAi;
  bool get checkingOllama => _checkingAi;
  bool get ollamaOnline => _aiHealthStatus?.isConnected ?? false;
  bool get aiOnline => _aiHealthStatus?.isConnected ?? false;
  bool get hasStoredApiKey => _hasStoredApiKey;
  AiHealthStatus? get aiHealthStatus => _aiHealthStatus;
  String? get secretStoreWarning => _secretStoreWarning;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  List<HistoryIndexEntry> get historyEntries => _historyEntries;
  DesktopDirectorySummary? get activeSummary => _activeSummary;

  List<({String label, String path})> get quickDirectories => [
        (label: 'Downloads', path: _xdg.downloadsDir),
        (label: 'Documents', path: _xdg.documentsDir),
        (label: 'Pictures', path: _xdg.picturesDir),
      ];

  Future<bool> revealInFileManager(String path) =>
      _storageTools.revealInFileManager(path);

  bool get useAi => _config.aiConfig.enabled;
  AiProvider get aiProvider => _config.aiConfig.provider;
  String get aiEndpoint => _config.aiConfig.endpoint;
  String get aiModel => _config.aiConfig.model;
  bool get allowAutoRename => _config.aiConfig.allowAutoRename;
  bool get sendFileSnippetsToCloud => _config.aiConfig.sendFileSnippetsToCloud;
  int? get coldArchiveDays => _config.coldArchiveDays;
  String get ollamaEndpoint => _config.aiConfig.endpoint;
  String get ollamaModel => _config.aiConfig.model;
  int get aiTimeoutMs => _config.aiConfig.timeoutMs;

  AiConnectionState get effectiveConnectionState {
    if (aiProvider == AiProvider.ollama) {
      return _aiHealthStatus?.state ?? AiConnectionState.offline;
    }
    if (_aiHealthStatus != null) {
      return _aiHealthStatus!.state;
    }
    return _hasStoredApiKey
        ? AiConnectionState.connected
        : AiConnectionState.missingKey;
  }

  String get aiBadgeLabel {
    if (_checkingAi) return 'Checking...';
    if (aiProvider == AiProvider.ollama) {
      return ollamaOnline ? 'Ollama Ready' : 'Ollama Offline';
    }
    switch (_aiHealthStatus?.state) {
      case AiConnectionState.missingKey:
        return 'API Key Missing';
      case AiConnectionState.invalidKey:
        return 'Invalid Key';
      case AiConnectionState.rateLimited:
        return 'Rate Limited';
      case AiConnectionState.offline:
        return '${aiProvider.shortLabel} Offline';
      case AiConnectionState.connected:
        return '${aiProvider.shortLabel} Ready';
      case null:
        return _hasStoredApiKey
            ? '${aiProvider.shortLabel} Ready'
            : 'API Key Missing';
    }
  }

  String get aiDetailedStatusText {
    if (_checkingAi) return 'Checking connection...';
    if (_aiHealthStatus != null) return _aiHealthStatus!.message;
    if (aiProvider.requiresApiKey) {
      return _hasStoredApiKey ? 'Key saved · Not tested' : 'API key missing';
    }
    return 'Ollama Offline';
  }

  GlassThemeData get glassThemeData {
    final brightness = _isDarkMode ? Brightness.dark : Brightness.light;
    return _reduceTransparency
        ? GlassThemeData.minimal(brightness: brightness)
        : GlassThemeData.ios27(brightness: brightness);
  }

  List<String> get availableCategories {
    final cats = <String>{
      ..._config.extensionCategories.keys,
      ..._config.keywordRules.map((r) => r.targetCategory),
      'Others',
    }.toList()
      ..sort();
    return cats;
  }

  List<MoveOperation> get filteredOperations {
    final plan = _currentPlan;
    if (plan == null) return const [];

    final query = _searchQuery.trim().toLowerCase();
    return plan.operations.where((op) {
      final matchesSegment = switch (_filterSegmentIndex) {
        1 => op.action == OperationAction.move ||
            op.action == OperationAction.archive,
        2 => op.action == OperationAction.moveDuplicate,
        3 => op.action == OperationAction.skip,
        _ => true,
      };
      if (!matchesSegment) return false;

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

  Future<void> setDarkMode(bool value) async {
    if (_isDarkMode == value) return;
    _isDarkMode = value;
    notifyListeners();
    await _saveUiPreferences();
  }

  Future<void> setReduceTransparency(bool value) async {
    if (_reduceTransparency == value) return;
    _reduceTransparency = value;
    notifyListeners();
    await _saveUiPreferences();
  }

  Future<void> initialize() async {
    await _loadUiPreferences();
    await loadRulesFromDisk();
    await refreshStoredApiKeyState();
    await refreshHistory();
    unawaited(_refreshTargetSummary());
    unawaited(cleaner.refreshStorageStats());
    if (autoCheckOllama && aiProvider == AiProvider.ollama) {
      await testAiConnection();
    }
  }

  Future<void> _refreshTargetSummary() async {
    try {
      final entries = await _fs.listTopLevelFiles(_targetDirectory);
      final total = entries.fold<int>(0, (s, e) => s + e.sizeBytes);
      _activeSummary = DesktopDirectorySummary(
        fileCount: entries.length,
        totalBytes: total,
      );
      notifyListeners();
    } catch (_) {
      _activeSummary = null;
    }
  }

  Future<void> _loadUiPreferences() async {
    try {
      final file = File(uiPreferencesFilePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        if (decoded['isDarkMode'] is bool) {
          _isDarkMode = decoded['isDarkMode'] as bool;
        }
        if (decoded['reduceTransparency'] is bool) {
          _reduceTransparency = decoded['reduceTransparency'] as bool;
        }
      }
    } catch (_) {
      // Ignore corrupt preferences and keep safe defaults.
    }
  }

  Future<void> _saveUiPreferences() async {
    try {
      final file = File(uiPreferencesFilePath);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'isDarkMode': _isDarkMode,
          'reduceTransparency': _reduceTransparency,
        }),
      );
    } catch (_) {
      // Best-effort preference persistence.
    }
  }

  Future<String?> refreshStoredApiKeyState() async {
    if (!aiProvider.requiresApiKey) {
      _hasStoredApiKey = false;
      _secretStoreWarning = null;
      notifyListeners();
      return null;
    }
    try {
      final key = await _secretStore.readApiKey(aiProvider);
      final store = _secretStore;
      _secretStoreWarning =
          store is FlutterSecretStore ? store.lastWarning : null;
      _hasStoredApiKey = key != null && key.trim().isNotEmpty;
      notifyListeners();
      return key?.trim();
    } on SecretStoreException catch (e) {
      _hasStoredApiKey = false;
      _secretStoreWarning = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _hasStoredApiKey = false;
      _secretStoreWarning =
          'System keyring unavailable. Unlock your keyring or use CLI environment variables.';
      notifyListeners();
      return null;
    }
  }

  Future<bool> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (!aiProvider.requiresApiKey) return false;
    try {
      await _secretStore.writeApiKey(aiProvider, trimmed);
      _secretStoreWarning = null;
      _hasStoredApiKey = trimmed.isNotEmpty;
      _aiHealthStatus = _hasStoredApiKey
          ? null
          : const AiHealthStatus(
              state: AiConnectionState.missingKey,
              message: 'API key missing',
            );
      _errorMessage = null;
      _statusMessage = _hasStoredApiKey
          ? 'Saved ${aiProvider.shortLabel} API key in system keyring.'
          : 'Cleared ${aiProvider.shortLabel} API key.';
      notifyListeners();
      return true;
    } on SecretStoreException catch (e) {
      _secretStoreWarning = e.message;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _secretStoreWarning = 'Failed to store API key securely: $e';
      _errorMessage = _secretStoreWarning;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteApiKey() async {
    try {
      await _secretStore.deleteApiKey(aiProvider);
      _secretStoreWarning = null;
      _hasStoredApiKey = false;
      _aiHealthStatus = aiProvider.requiresApiKey
          ? const AiHealthStatus(
              state: AiConnectionState.missingKey,
              message: 'API key missing',
            )
          : null;
      _statusMessage = 'Removed ${aiProvider.shortLabel} API key from keyring.';
      notifyListeners();
      return true;
    } on SecretStoreException catch (e) {
      _secretStoreWarning = e.message;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _secretStoreWarning = 'Failed to clear API key: $e';
      _errorMessage = _secretStoreWarning;
      notifyListeners();
      return false;
    }
  }

  Future<AiHealthStatus> testAiConnection({String? apiKeyOverride}) async {
    _checkingAi = true;
    notifyListeners();
    try {
      final status = await _aiClassifier.testConnection(
        _config.aiConfig,
        apiKey: apiKeyOverride,
      );
      _aiHealthStatus = status;
      final store = _secretStore;
      if (store is FlutterSecretStore && store.lastWarning != null) {
        _secretStoreWarning = store.lastWarning;
      }
      return status;
    } finally {
      _checkingAi = false;
      notifyListeners();
    }
  }

  Future<bool> checkOllamaStatus() async {
    final status = await testAiConnection();
    return status.isConnected;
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

  Future<bool> persistCurrentConfig() async {
    try {
      final file = File(_xdg.rulesFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(_config.toYamlString());
      _errorMessage = null;
      _statusMessage = 'Saved rules to ${_xdg.rulesFilePath}';
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Failed to save rules.yaml: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> saveRulesYaml(String yamlContent) async {
    try {
      final parsed = RuleConfig.fromYaml(yamlContent);
      final file = File(_xdg.rulesFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(yamlContent);
      _config = parsed;
      _errorMessage = null;
      _statusMessage = 'Saved rules to ${_xdg.rulesFilePath}';
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Invalid rules YAML: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> resetRulesToDefaults() async {
    _config = RuleConfig.defaults();
    _aiHealthStatus = null;
    _errorMessage = null;
    _statusMessage = 'Reset to built-in default rules.';
    await refreshStoredApiKeyState();
    await persistCurrentConfig();
  }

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
    if (cleaned.isEmpty || _config.ignoredExtensions.contains(cleaned)) return;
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
    unawaited(_refreshTargetSummary());
  }

  void setFilterSegmentIndex(int index) {
    _filterSegmentIndex = index.clamp(0, 3);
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
    if (enabled && (autoCheckOllama || aiProvider != AiProvider.ollama)) {
      unawaited(testAiConnection());
    }
  }

  Future<void> setAiProvider(AiProvider provider) async {
    if (_config.aiConfig.provider == provider) return;
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(
        provider: provider,
        endpoint: provider.defaultEndpoint,
        model: provider.defaultModel,
      ),
    );
    _aiHealthStatus = null;
    notifyListeners();
    await refreshStoredApiKeyState();
    await persistCurrentConfig();
    if (provider == AiProvider.ollama && autoCheckOllama) {
      await testAiConnection();
    }
  }

  void setSendFileSnippetsToCloud(bool enabled) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(sendFileSnippetsToCloud: enabled),
    );
    notifyListeners();
  }

  void setAllowAutoRename(bool enabled) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(allowAutoRename: enabled),
    );
    notifyListeners();
  }

  void updateAiSettings({
    AiProvider? provider,
    String? endpoint,
    String? model,
    bool? allowAutoRename,
    bool? sendFileSnippetsToCloud,
    int? timeoutMs,
  }) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(
        provider: provider,
        endpoint:
            endpoint?.trim().isNotEmpty == true ? endpoint!.trim() : null,
        model: model?.trim().isNotEmpty == true ? model!.trim() : null,
        allowAutoRename: allowAutoRename,
        sendFileSnippetsToCloud: sendFileSnippetsToCloud,
        timeoutMs: timeoutMs,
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

  void excludeFromBatch(String sourcePath) {
    _selectedSourcePaths.remove(sourcePath);
    notifyListeners();
  }

  void overrideOperationCategory(String sourcePath, String newCategory) {
    final plan = _currentPlan;
    final cleanCategory = newCategory.trim();
    if (plan == null || cleanCategory.isEmpty) return;

    final updatedOps = plan.operations.map((op) {
      if (op.sourcePath != sourcePath) return op;
      final fileName = p.basename(op.destinationPath);
      final newDest = p.join(plan.targetDirectory, cleanCategory, fileName);
      return op.copyWith(
        category: cleanCategory,
        destinationPath: newDest,
        action: OperationAction.move,
        reason: 'Manual category override -> $cleanCategory',
        usedAi: false,
      );
    }).toList();

    _currentPlan = ExecutionPlan(
      planId: plan.planId,
      targetDirectory: plan.targetDirectory,
      createdAt: plan.createdAt,
      operations: List<MoveOperation>.unmodifiable(updatedOps),
    );
    _selectedSourcePaths.add(sourcePath);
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
      await _refreshTargetSummary();
      _statusMessage =
          'Preview ready: ${plan.moveCount} move(s), ${plan.duplicateCount} duplicate(s), ${plan.skipCount} skipped.';
    } catch (e) {
      _errorMessage = 'Scan failed: $e';
      _statusMessage = null;
    } finally {
      _aiHealthStatus = _aiClassifier.lastHealthStatus ?? _aiHealthStatus;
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
          'Applied batch ${batch.batchId.substring(0, 8)}: ${batch.successCount} moved, ${batch.failureCount} failed.';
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
      await _refreshTargetSummary();
      return batch;
    } catch (e) {
      _errorMessage = 'Execution failed: $e';
      return null;
    } finally {
      _isExecuting = false;
      notifyListeners();
    }
  }

  Future<String?> computeFileSha256(String sourcePath) async {
    if (CleanerGuard.isProtectedPath(sourcePath)) return null;
    try {
      return await Isolate.run(() async {
        final file = File(sourcePath);
        if (!file.existsSync()) return null;
        final stat = file.statSync();
        if (stat.type != FileSystemEntityType.file) return null;
        final digest = await sha256.bind(file.openRead()).first;
        return digest.toString();
      });
    } catch (_) {
      return null;
    }
  }

  Future<bool> deleteSingleProposedFile(String sourcePath) async {
    if (CleanerGuard.isProtectedPath(sourcePath)) {
      _errorMessage = 'Protected system paths cannot be deleted.';
      notifyListeners();
      return false;
    }

    _errorMessage = null;
    try {
      await Isolate.run(() {
        final file = File(sourcePath);
        if (!file.existsSync()) {
          throw const FileSystemException('File does not exist');
        }
        final stat = file.statSync();
        if (stat.type == FileSystemEntityType.link) {
          throw const FileSystemException('Refused deleting symlink');
        }
        if (stat.type != FileSystemEntityType.file) {
          throw const FileSystemException('Not a regular file');
        }
        file.deleteSync();
      });

      final plan = _currentPlan;
      if (plan != null) {
        final remainingOps = plan.operations
            .where((op) => op.sourcePath != sourcePath)
            .toList(growable: false);
        _currentPlan = ExecutionPlan(
          planId: plan.planId,
          targetDirectory: plan.targetDirectory,
          createdAt: plan.createdAt,
          operations: List<MoveOperation>.unmodifiable(remainingOps),
        );
      }
      _selectedSourcePaths.remove(sourcePath);
      await _refreshTargetSummary();
      unawaited(cleaner.refreshStorageStats());
      _statusMessage = 'Deleted ${p.basename(sourcePath)}.';
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Could not delete ${p.basename(sourcePath)}: $e';
      notifyListeners();
      return false;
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

  Future<BatchLog?> undoLast() async {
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
      notifyListeners();
      return undoLog;
    } catch (e) {
      _errorMessage = 'Undo failed: $e';
      notifyListeners();
      return null;
    }
  }

  Future<BatchLog?> undoBatch(String batchId) async {
    _errorMessage = null;
    try {
      final undoLog = await _historyStore.undoBatch(batchId);
      _statusMessage =
          'Undid batch ${batchId.substring(0, 8)}: ${undoLog.successCount} restored, ${undoLog.failureCount} failed.';
      await refreshHistory();
      if (_currentPlan != null) {
        await scan();
      }
      notifyListeners();
      return undoLog;
    } catch (e) {
      _errorMessage = 'Undo failed: $e';
      notifyListeners();
      return null;
    }
  }
}
