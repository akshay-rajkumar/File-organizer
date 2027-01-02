import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

import 'cleaner_controller.dart';
import 'files_controller.dart';
import 'smart_rename_controller.dart';

class _NoopNotifier implements NotifierPort {
  @override
  Future<void> notify(String title, String body) async {}
}

class MobileController extends ChangeNotifier {
  MobileController({
    AndroidDirectFsAdapter? fsAdapter,
    AndroidStorageBridge? storageBridge,
    required AndroidStoragePaths storagePaths,
    SecretStorePort? secretStore,
    HistoryStore? historyStore,
    RuleConfig? initialConfig,
    AiClassifier? aiClassifier,
    http.Client? httpClient,
    CleanerController? cleanerController,
  })  : _fs = fsAdapter ?? AndroidDirectFsAdapter(),
        _bridge = storageBridge ?? AndroidStorageBridge(),
        _paths = storagePaths,
        _secretStore = secretStore ?? AndroidSecretStore(),
        _httpClient = httpClient ?? http.Client() {
    _historyStore = historyStore ??
        HistoryStore(
          dataDirectory: _paths.historyDir,
          fs: _fs,
        );
    _aiClassifier = aiClassifier ??
        AiClassifier(
          fs: _fs,
          secretStore: _secretStore,
          httpClient: _httpClient,
          cacheFilePath: _paths.aiCacheFilePath,
        );
    _config = initialConfig ?? _defaultAndroidConfig();
    _cleanupHistoryStore = CleanupHistoryStore(
      filePath: _paths.cleanupHistoryFilePath,
    );
    cleaner = cleanerController ??
        CleanerController(
          storageBridge: _bridge,
          storageRootProvider: () => rootStoragePath,
          swipeReviewedFilePath: p.join(_paths.dataDir, 'swipe_reviewed.json'),
          onCleanupRecorded: (count, bytes, names) async {
            await _cleanupHistoryStore.recordCleanup(
              deletedCount: count,
              reclaimedBytes: bytes,
              categoryLabel: 'Storage cleanup',
              itemNamesPreview: names,
            );
            _cleanupHistoryEntries = await _cleanupHistoryStore.listEntries();
            notifyListeners();
          },
        );
    smartRename = SmartRenameController(
      storagePaths: _paths,
      bridge: _bridge,
      onFilesUpdated: _handleSmartRenamedFiles,
    );
    files = FilesController(
      bridge: _bridge,
      storagePaths: _paths,
      hasAccessProvider: () => _hasAllFilesAccess,
    );
  }

  static const List<AiProvider> supportedMobileProviders = [
    AiProvider.gemini,
    AiProvider.openai,
    AiProvider.groq,
    AiProvider.openrouter,
    AiProvider.custom,
  ];

  static const List<StandardDirectoryEntry> fallbackDirectories = [
    StandardDirectoryEntry(
      id: 'downloads',
      name: 'Downloads',
      path: '/storage/emulated/0/Download',
      exists: true,
    ),
    StandardDirectoryEntry(
      id: 'documents',
      name: 'Documents',
      path: '/storage/emulated/0/Documents',
      exists: true,
    ),
    StandardDirectoryEntry(
      id: 'pictures',
      name: 'Pictures',
      path: '/storage/emulated/0/Pictures',
      exists: true,
    ),
    StandardDirectoryEntry(
      id: 'root',
      name: 'Root',
      path: '/storage/emulated/0',
      exists: true,
    ),
  ];

  static RuleConfig _defaultAndroidConfig() => RuleConfig.defaults(
        aiConfig: const AiConfig(
          enabled: false,
          provider: AiProvider.gemini,
        ),
      );

  final AndroidDirectFsAdapter _fs;
  final AndroidStorageBridge _bridge;
  final AndroidStoragePaths _paths;
  final SecretStorePort _secretStore;
  final http.Client _httpClient;
  late final HistoryStore _historyStore;
  late final CleanupHistoryStore _cleanupHistoryStore;
  late final AiClassifier _aiClassifier;
  late final CleanerController cleaner;
  late final SmartRenameController smartRename;
  late final FilesController files;

  late RuleConfig _config;
  bool _hasAllFilesAccess = false;
  bool _disclosureDeferred = false;
  List<StandardDirectoryEntry> _standardDirectories = fallbackDirectories;
  String _targetDirectory = '/storage/emulated/0/Download';
  DirectorySummary _activeSummary =
      const DirectorySummary(fileCount: 0, totalBytes: 0);
  bool _loadingSummary = false;

  ExecutionPlan? _currentPlan;
  final Set<String> _selectedSourcePaths = {};
  int _filterSegmentIndex = 0;
  String _searchQuery = '';

  bool _isDarkMode = true;
  bool _reduceTransparency = false;
  bool _hasSavedReduceTransparency = false;
  DevicePerformanceProfile _performanceProfile =
      DevicePerformanceProfile.standardFallback;

  bool _isScanning = false;
  bool _isExecuting = false;
  bool _checkingAi = false;
  bool _hasStoredApiKey = false;
  AiHealthStatus? _aiHealthStatus;
  String? _secretStoreWarning;
  String? _endpointValidationError;
  String? _statusMessage;
  String? _errorMessage;

  List<HistoryIndexEntry> _historyEntries = const [];
  List<CleanupHistoryEntry> _cleanupHistoryEntries = const [];
  final Map<String, BatchLog> _batchCache = {};

  late final ValueNotifier<({bool isDarkMode, bool reduceTransparency})>
      appearanceListenable = ValueNotifier(
    (isDarkMode: _isDarkMode, reduceTransparency: _reduceTransparency),
  );

  ExecutionPlan? _cachedFilteredPlan;
  int _cachedFilteredSegment = -1;
  String _cachedFilteredQuery = '';
  List<MoveOperation> _cachedFilteredOps = const [];
  int? _cachedSelectedActionableCount;

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    _cachedSelectedActionableCount = null;
    super.notifyListeners();
  }

  void _syncAppearanceNotifier() {
    final next = (
      isDarkMode: _isDarkMode,
      reduceTransparency: _reduceTransparency,
    );
    if (appearanceListenable.value != next) {
      appearanceListenable.value = next;
    }
  }

  RuleConfig get config => _config;
  bool get hasAllFilesAccess => _hasAllFilesAccess;
  bool get disclosureDeferred => _disclosureDeferred;
  List<StandardDirectoryEntry> get standardDirectories => _standardDirectories;
  String get targetDirectory => _targetDirectory;
  DirectorySummary get activeSummary => _activeSummary;
  bool get loadingSummary => _loadingSummary;
  String get rulesFilePath => _paths.rulesFilePath;
  ExecutionPlan? get currentPlan => _currentPlan;
  Set<String> get selectedSourcePaths =>
      Set<String>.unmodifiable(_selectedSourcePaths);
  int get filterSegmentIndex => _filterSegmentIndex;
  String get searchQuery => _searchQuery;
  bool get isDarkMode => _isDarkMode;
  bool get reduceTransparency => _reduceTransparency;
  DevicePerformanceProfile get performanceProfile => _performanceProfile;
  bool get isLegacyStoragePlatform => _performanceProfile.sdkInt <= 29;
  String get grantStorageAccessLabel =>
      isLegacyStoragePlatform ? 'Grant Storage Access' : 'Continue to Settings';
  bool get isScanning => _isScanning;
  bool get isExecuting => _isExecuting;
  bool get checkingAi => _checkingAi;
  bool get hasStoredApiKey => _hasStoredApiKey;
  AiHealthStatus? get aiHealthStatus => _aiHealthStatus;
  String? get secretStoreWarning => _secretStoreWarning;
  String? get endpointValidationError => _endpointValidationError;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  List<HistoryIndexEntry> get historyEntries => _historyEntries;
  List<CleanupHistoryEntry> get cleanupHistoryEntries => _cleanupHistoryEntries;
  CleanupHistoryStore get cleanupHistoryStore => _cleanupHistoryStore;
  AndroidStorageBridge get storageBridge => _bridge;

  bool get useAi => _config.aiConfig.enabled;
  AiProvider get aiProvider => _config.aiConfig.provider;
  String get aiEndpoint => _config.aiConfig.endpoint;
  String get aiModel => _config.aiConfig.model;
  bool get allowAutoRename => _config.aiConfig.allowAutoRename;
  bool get sendFileSnippetsToCloud => _config.aiConfig.sendFileSnippetsToCloud;
  int? get coldArchiveDays => _config.coldArchiveDays;
  int get aiTimeoutMs => _config.aiConfig.timeoutMs;

  String get rootStoragePath {
    final root = _standardDirectories
        .where((d) => d.id == 'root')
        .firstOrNull;
    return root?.path ?? '/storage/emulated/0';
  }

  String get activeFolderName {
    final preset = _standardDirectories
        .where((d) => d.path == _targetDirectory)
        .firstOrNull;
    if (preset != null) return preset.name;
    final name = p.basename(_targetDirectory);
    return name.isEmpty ? 'Storage' : name;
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

  AiConnectionState get effectiveConnectionState {
    if (_aiHealthStatus != null) return _aiHealthStatus!.state;
    return _hasStoredApiKey
        ? AiConnectionState.connected
        : AiConnectionState.missingKey;
  }

  String get aiBadgeLabel {
    if (_checkingAi) return 'Checking...';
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
    return _hasStoredApiKey ? 'Key saved · Not tested' : 'API key missing';
  }

  List<MoveOperation> get filteredOperations {
    final plan = _currentPlan;
    if (plan == null) return const [];

    if (identical(_cachedFilteredPlan, plan) &&
        _cachedFilteredSegment == _filterSegmentIndex &&
        _cachedFilteredQuery == _searchQuery) {
      return _cachedFilteredOps;
    }

    final query = _searchQuery.trim().toLowerCase();
    final computed = plan.operations.where((op) {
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

    _cachedFilteredPlan = plan;
    _cachedFilteredSegment = _filterSegmentIndex;
    _cachedFilteredQuery = _searchQuery;
    _cachedFilteredOps = computed;
    return computed;
  }

  int get selectedActionableCount {
    final cached = _cachedSelectedActionableCount;
    if (cached != null) return cached;
    final plan = _currentPlan;
    if (plan == null) return 0;
    var count = 0;
    for (final op in plan.actionableOperations) {
      if (_selectedSourcePaths.contains(op.sourcePath)) {
        count++;
      }
    }
    _cachedSelectedActionableCount = count;
    return count;
  }

  Future<void> initialize() async {
    final results = await Future.wait<dynamic>([
      _loadUiPreferences(),
      _bridge.getDevicePerformanceProfile(),
      loadRulesFromDisk(),
      refreshStoredApiKeyState(),
      _loadStandardDirectories(),
      refreshAllFilesAccess(),
    ]);
    _performanceProfile = results[1] as DevicePerformanceProfile;
    PaintingBinding.instance.imageCache.maximumSize =
        _performanceProfile.imageCacheMaxEntries;
    PaintingBinding.instance.imageCache.maximumSizeBytes =
        _performanceProfile.imageCacheMaxBytes;
    cleaner.photoBatchSize = _performanceProfile.photoBatchSize;
    cleaner.gridCacheWidth = _performanceProfile.gridCacheWidth;
    cleaner.swipeImageMaxDimension =
        _performanceProfile.swipeImageMaxDimension;
    if (!_hasSavedReduceTransparency &&
        _performanceProfile.tier == DevicePerformanceTier.low) {
      _reduceTransparency = true;
      _syncAppearanceNotifier();
    }

    await smartRename.initialize(deviceTier: _performanceProfile.tier);
    await refreshHistory();
    unawaited(files.initialize());
    if (_hasAllFilesAccess) {
      await Future.wait([
        refreshActiveDirectorySummary(),
        cleaner.refreshStorageStats(),
      ]);
    }
  }

  void handleMemoryPressure() {
    _bridge.evictAllVideoThumbnailCache();
    smartRename.evictCachesOnMemoryPressure();
  }

  Future<void> _handleSmartRenamedFiles(
    List<({String oldPath, String newPath})> changes,
  ) async {
    final map = {for (final c in changes) c.oldPath: c.newPath};
    final plan = _currentPlan;
    if (plan != null) {
      final updatedOps = plan.operations.map((op) {
        final nextSource = map[op.sourcePath];
        if (nextSource == null) return op;
        final nextDest =
            p.join(p.dirname(op.destinationPath), p.basename(nextSource));
        return MoveOperation(
          sourcePath: nextSource,
          destinationPath: nextDest,
          category: op.category,
          action: op.action,
          reason: op.reason,
          usedAi: op.usedAi,
          fileHash: op.fileHash,
        );
      }).toList(growable: false);

      for (final entry in map.entries) {
        if (_selectedSourcePaths.remove(entry.key)) {
          _selectedSourcePaths.add(entry.value);
        }
      }
      _currentPlan = ExecutionPlan(
        planId: plan.planId,
        targetDirectory: plan.targetDirectory,
        createdAt: plan.createdAt,
        operations: updatedOps,
      );
      _cachedFilteredPlan = null;
    }
    if (_hasAllFilesAccess) {
      unawaited(smartRename.scanDiscoveryForDirectory(_targetDirectory));
    }
    notifyListeners();
  }

  Future<void> _loadUiPreferences() async {
    try {
      final file = File(_paths.uiPreferencesFilePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        if (decoded['isDarkMode'] is bool) {
          _isDarkMode = decoded['isDarkMode'] as bool;
        }
        if (decoded['reduceTransparency'] is bool) {
          _hasSavedReduceTransparency = true;
          _reduceTransparency = decoded['reduceTransparency'] as bool;
        }
        _syncAppearanceNotifier();
        final savedDir = decoded['targetDirectory'];
        if (savedDir is String &&
            savedDir.trim().isNotEmpty &&
            !AndroidDirectFsAdapter.isRestrictedSystemPath(savedDir)) {
          _targetDirectory = savedDir.trim();
        }
      }
    } catch (_) {
      // Keep defaults on unreadable preference file.
    }
  }

  void _saveUiPreferences() {
    try {
      final file = File(_paths.uiPreferencesFilePath);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'isDarkMode': _isDarkMode,
          'reduceTransparency': _reduceTransparency,
          'targetDirectory': _targetDirectory,
        }),
      );
    } catch (_) {
      // Best-effort local preference persistence.
    }
  }

  void setDarkMode(bool value) {
    if (_isDarkMode == value) return;
    _isDarkMode = value;
    _syncAppearanceNotifier();
    _saveUiPreferences();
    notifyListeners();
  }

  void setReduceTransparency(bool value) {
    if (_reduceTransparency == value) return;
    _reduceTransparency = value;
    _syncAppearanceNotifier();
    _saveUiPreferences();
    notifyListeners();
  }

  Future<void> _loadStandardDirectories() async {
    try {
      final fetched = await _bridge.getStandardDirectories();
      if (fetched.isNotEmpty) {
        _standardDirectories = fetched;
        final downloads =
            fetched.where((d) => d.id == 'downloads').firstOrNull;
        if (downloads != null &&
            (_targetDirectory == '/storage/emulated/0/Download' ||
                !Directory(_targetDirectory).existsSync())) {
          _targetDirectory = downloads.path;
        }
      }
    } catch (_) {
      // Keep fallback presets in unit tests or non-Android hosts.
    }
  }

  Future<bool> refreshAllFilesAccess() async {
    final prev = _hasAllFilesAccess;
    try {
      _hasAllFilesAccess = await _bridge.hasAllFilesAccess();
      if (_hasAllFilesAccess) {
        _disclosureDeferred = false;
      }
    } catch (_) {
      _hasAllFilesAccess = false;
    }
    if (prev != _hasAllFilesAccess) {
      notifyListeners();
    }
    return _hasAllFilesAccess;
  }

  /// Called when Android resumes from Settings so newly granted All Files Access
  /// transitions straight into the Downloads workspace without a restart.
  Future<void> handleAppResumed() async {
    final wasGranted = _hasAllFilesAccess;
    final nowGranted = await refreshAllFilesAccess();
    if (!wasGranted && nowGranted) {
      await _loadStandardDirectories();
      await refreshActiveDirectorySummary();
      await cleaner.refreshStorageStats();
      unawaited(files.refreshHome(force: true));
    }
  }

  Future<void> requestAllFilesAccess() async {
    _errorMessage = null;
    try {
      await _bridge.requestAllFilesAccess();
      await refreshAllFilesAccess();
      if (_hasAllFilesAccess) {
        await refreshActiveDirectorySummary();
        await cleaner.refreshStorageStats();
        unawaited(files.refreshHome(force: true));
      }
    } catch (e) {
      _errorMessage = 'Could not open All Files Access settings: $e';
      notifyListeners();
    }
  }

  void deferDisclosure() {
    _disclosureDeferred = true;
    notifyListeners();
  }

  void showDisclosurePrompt() {
    _disclosureDeferred = false;
    notifyListeners();
  }

  Future<void> refreshActiveDirectorySummary() async {
    if (!_hasAllFilesAccess) return;
    _loadingSummary = true;
    notifyListeners();
    try {
      _activeSummary = await _fs.computeDirectorySummary(_targetDirectory);
    } finally {
      _loadingSummary = false;
      notifyListeners();
    }
  }

  Future<void> selectTargetDirectory(String path) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty ||
        AndroidDirectFsAdapter.isRestrictedSystemPath(trimmed)) {
      _errorMessage = 'Protected Android directories cannot be selected.';
      notifyListeners();
      return;
    }
    _targetDirectory = trimmed;
    _currentPlan = null;
    _selectedSourcePaths.clear();
    _errorMessage = null;
    _saveUiPreferences();
    notifyListeners();
    await refreshActiveDirectorySummary();
    unawaited(smartRename.scanDiscoveryForDirectory(_targetDirectory));
  }

  Future<List<BrowserFolderEntry>> browseSubdirectories(String dirPath) {
    return _fs.listSubdirectories(dirPath);
  }

  Future<bool> createSubfolder(String parentPath, String rawName) async {
    final cleanName = rawName.trim();
    if (cleanName.isEmpty ||
        cleanName == '.' ||
        cleanName == '..' ||
        cleanName.contains('/') ||
        cleanName.contains('\\') ||
        cleanName.contains('\x00') ||
        cleanName.startsWith('.')) {
      return false;
    }
    final target = p.join(parentPath, cleanName);
    if (AndroidDirectFsAdapter.isRestrictedSystemPath(target)) {
      return false;
    }
    await _fs.ensureDirectory(target);
    return true;
  }

  Future<void> loadRulesFromDisk() async {
    try {
      final file = File(_paths.rulesFilePath);
      if (await file.exists()) {
        final loaded = RuleConfig.fromYaml(await file.readAsString());
        if (loaded.aiConfig.provider == AiProvider.ollama) {
          _config = loaded.copyWith(
            aiConfig: loaded.aiConfig.copyWith(
              provider: AiProvider.gemini,
              endpoint: AiProvider.gemini.defaultEndpoint,
              model: AiProvider.gemini.defaultModel,
            ),
          );
        } else {
          _config = loaded;
        }
      }
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to parse rules.yaml: $e';
    }
    notifyListeners();
  }

  Future<bool> persistCurrentConfig() async {
    final err = validateHttpsEndpointUrl(_config.aiConfig.endpoint);
    if (err != null) {
      _endpointValidationError = err;
      _errorMessage = err;
      notifyListeners();
      return false;
    }
    _endpointValidationError = null;
    try {
      final file = File(_paths.rulesFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(_config.toYamlString());
      _errorMessage = null;
      _statusMessage = 'Saved configuration';
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Failed to save rules.yaml: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> resetRulesToDefaults() async {
    _config = _defaultAndroidConfig();
    _aiHealthStatus = null;
    _endpointValidationError = null;
    _errorMessage = null;
    _statusMessage = 'Restored default rules.';
    await refreshStoredApiKeyState();
    await persistCurrentConfig();
  }

  Future<String?> refreshStoredApiKeyState() async {
    try {
      final key = await _secretStore.readApiKey(aiProvider);
      final store = _secretStore;
      _secretStoreWarning =
          store is AndroidSecretStore ? store.lastWarning : null;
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
      _secretStoreWarning = 'Android KeyStore unavailable.';
      notifyListeners();
      return null;
    }
  }

  Future<bool> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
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
          ? 'Saved ${aiProvider.shortLabel} key in Android KeyStore.'
          : 'Cleared ${aiProvider.shortLabel} API key.';
      notifyListeners();
      return true;
    } on SecretStoreException catch (e) {
      _secretStoreWarning = e.message;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _secretStoreWarning = 'Failed to store key in Android KeyStore.';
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
      _aiHealthStatus = const AiHealthStatus(
        state: AiConnectionState.missingKey,
        message: 'API key missing',
      );
      notifyListeners();
      return true;
    } on SecretStoreException catch (e) {
      _secretStoreWarning = e.message;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _secretStoreWarning = 'Failed to clear API key from KeyStore.';
      _errorMessage = _secretStoreWarning;
      notifyListeners();
      return false;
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
    _endpointValidationError = null;
    notifyListeners();
    await refreshStoredApiKeyState();
    await persistCurrentConfig();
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

  void setSendFileSnippetsToCloud(bool enabled) {
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(sendFileSnippetsToCloud: enabled),
    );
    notifyListeners();
  }

  bool validateAndSetEndpoint(String rawEndpoint) {
    final trimmed = rawEndpoint.trim();
    final err = validateHttpsEndpointUrl(trimmed);
    _endpointValidationError = err;
    if (err != null) {
      notifyListeners();
      return false;
    }
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(endpoint: trimmed),
    );
    notifyListeners();
    return true;
  }

  void updateAiSettings({
    String? endpoint,
    String? model,
    int? timeoutMs,
  }) {
    String? validatedEndpoint;
    if (endpoint != null) {
      final err = validateHttpsEndpointUrl(endpoint);
      _endpointValidationError = err;
      if (err == null) {
        validatedEndpoint = endpoint.trim();
      }
    }
    _config = _config.copyWith(
      aiConfig: _config.aiConfig.copyWith(
        endpoint: validatedEndpoint,
        model: model?.trim().isNotEmpty == true ? model!.trim() : null,
        timeoutMs: timeoutMs,
      ),
    );
    notifyListeners();
  }

  Future<AiHealthStatus> testAiConnection({
    String? endpointOverride,
    String? modelOverride,
    int? timeoutMsOverride,
    String? apiKeyOverride,
  }) async {
    if (endpointOverride != null) {
      final ok = validateAndSetEndpoint(endpointOverride);
      if (!ok) {
        final invalidStatus = AiHealthStatus(
          state: AiConnectionState.offline,
          message: _endpointValidationError!,
        );
        _aiHealthStatus = invalidStatus;
        notifyListeners();
        return invalidStatus;
      }
    }
    updateAiSettings(model: modelOverride, timeoutMs: timeoutMsOverride);

    _checkingAi = true;
    notifyListeners();
    try {
      final status = await _aiClassifier.testConnection(
        _config.aiConfig,
        apiKey: apiKeyOverride,
      );
      _aiHealthStatus = status;
      return status;
    } finally {
      _checkingAi = false;
      notifyListeners();
    }
  }

  void setFilterSegmentIndex(int index) {
    _filterSegmentIndex = index.clamp(0, 3);
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setColdArchiveDays(int? days) {
    _config = days == null
        ? _config.copyWith(clearColdArchiveDays: true)
        : _config.copyWith(coldArchiveDays: days);
    notifyListeners();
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
    final updated = List<KeywordRule>.from(_config.keywordRules)..removeAt(index);
    _config = _config.copyWith(
      keywordRules: List<KeywordRule>.unmodifiable(updated),
    );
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

  Planner _buildPlanner() => Planner(
        fs: _fs,
        config: _config,
        ruleEngine: RuleEngine(aiClassifier: _aiClassifier),
        caseInsensitivePaths: true,
      );

  Future<void> scan() async {
    if (!_hasAllFilesAccess || _isScanning) return;
    _isScanning = true;
    _errorMessage = null;
    _statusMessage = 'Scanning $activeFolderName...';
    notifyListeners();

    try {
      final plan = await _buildPlanner().buildPlan(
        _targetDirectory,
        useAi: _config.aiConfig.enabled,
      );
      _currentPlan = plan;
      _selectedSourcePaths
        ..clear()
        ..addAll(plan.actionableOperations.map((op) => op.sourcePath));
      _statusMessage =
          '${_plural(plan.moveCount, 'move')}, ${_plural(plan.duplicateCount, 'duplicate')}, ${plan.skipCount} skipped.';
      _activeSummary = await _fs.computeDirectorySummary(_targetDirectory);
    } catch (e) {
      _errorMessage = 'Scan failed: $e';
      _statusMessage = null;
    } finally {
      _aiHealthStatus = _aiClassifier.lastHealthStatus ?? _aiHealthStatus;
      _isScanning = false;
      notifyListeners();
    }
  }

  Future<void> _notifyMediaScannerForBatch(BatchLog batch) async {
    final movedPairs = <({String oldPath, String newPath})>[
      for (final m in batch.moves.where((m) => m.succeeded))
        (oldPath: m.sourcePath, newPath: m.destinationPath),
    ];
    if (movedPairs.isEmpty) return;
    try {
      await _bridge.notifyFilesMoved(movedPairs);
    } catch (_) {
      // MediaStore + MediaScanner sync is best-effort.
    }
  }

  Future<BatchLog?> executeSelected() async {
    final plan = _currentPlan;
    if (plan == null || _isExecuting || selectedActionableCount == 0) {
      return null;
    }

    // Verify MANAGE_EXTERNAL_STORAGE / legacy permission wasn't revoked while backgrounded.
    final stillGranted = await _bridge.hasAllFilesAccess();
    if (!stillGranted) {
      _hasAllFilesAccess = false;
      _disclosureDeferred = false;
      _errorMessage =
          'Storage permission was revoked. Grant access again to organize files.';
      notifyListeners();
      return null;
    }

    _isExecuting = true;
    _errorMessage = null;
    _statusMessage = 'Moving ${_plural(selectedActionableCount, 'file')}...';
    notifyListeners();

    try {
      final executor = Executor(
        fs: _fs,
        historyStore: _historyStore,
        notifier: _NoopNotifier(),
      );
      final batch = await executor.execute(
        plan,
        selectedSourcePaths: Set<String>.from(_selectedSourcePaths),
      );
      _statusMessage =
          'Moved ${_plural(batch.successCount, 'file')}, ${batch.failureCount} failed.';
      if (batch.failureCount > 0) {
        final firstErr = batch.moves.firstWhere((m) => !m.succeeded).errorMessage;
        _errorMessage = '${_plural(batch.failureCount, 'move')} failed ($firstErr)';
      }

      await _notifyMediaScannerForBatch(batch);
      await refreshHistory();
      final updatedPlan = await _buildPlanner().buildPlan(
        _targetDirectory,
        useAi: _config.aiConfig.enabled,
      );
      _currentPlan = updatedPlan;
      _selectedSourcePaths
        ..clear()
        ..addAll(updatedPlan.actionableOperations.map((op) => op.sourcePath));
      _activeSummary = await _fs.computeDirectorySummary(_targetDirectory);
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
    if (AndroidDirectFsAdapter.isRestrictedSystemPath(sourcePath)) {
      return null;
    }
    return _fs.computeSha256(sourcePath);
  }

  Future<bool> deleteSingleProposedFile(String sourcePath) async {
    if (AndroidDirectFsAdapter.isRestrictedSystemPath(sourcePath) ||
        CleanerGuard.isProtectedPath(sourcePath)) {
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
        file.deleteSync();
      });

      unawaited(
        _bridge.notifyFilesDeleted([sourcePath]).catchError((_) => 0),
      );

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
      _activeSummary = await _fs.computeDirectorySummary(_targetDirectory);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Could not delete file: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshHistory() async {
    _historyEntries = await _historyStore.listIndex();
    _cleanupHistoryEntries = await _cleanupHistoryStore.listEntries();
    final activeIds = _historyEntries.map((e) => e.batchId).toSet();
    _batchCache.removeWhere((id, _) => !activeIds.contains(id));
    notifyListeners();
  }

  Future<void> refreshUnifiedHistory() async {
    await Future.wait([
      refreshHistory(),
      smartRename.refreshHistory(),
    ]);
  }

  BatchLog? getBatchDetails(String batchId) => _batchCache[batchId];

  Future<BatchLog?> loadBatchDetails(String batchId) async {
    final cached = _batchCache[batchId];
    if (cached != null) return cached;
    final loaded = await _historyStore.getBatch(batchId);
    if (loaded != null) {
      _batchCache[batchId] = loaded;
    }
    return loaded;
  }

  String friendlyDirectoryLabel(String targetDir) {
    final matching = _standardDirectories
        .where((d) => d.path == targetDir)
        .firstOrNull;
    if (matching != null) return matching.name;
    final name = p.basename(targetDir);
    return name.isEmpty ? 'Storage' : name;
  }

  String _plural(int count, String word) =>
      count == 1 ? '$count $word' : '$count ${word}s';

  Future<BatchLog?> undoBatch(String batchId) async {
    _errorMessage = null;
    try {
      final undoLog = await _historyStore.undoBatch(batchId);
      _statusMessage =
          'Restored ${_plural(undoLog.successCount, 'file')}, ${undoLog.failureCount} failed.';
      await _notifyMediaScannerForBatch(undoLog);
      await refreshHistory();
      if (_currentPlan != null && _hasAllFilesAccess) {
        await scan();
      } else if (_hasAllFilesAccess) {
        await refreshActiveDirectorySummary();
      }
      notifyListeners();
      return undoLog;
    } catch (e) {
      _errorMessage = 'Undo failed: $e';
      notifyListeners();
      return null;
    }
  }

  Future<BatchLog?> undoLast() async {
    _errorMessage = null;
    try {
      final undoLog = await _historyStore.undoLast();
      if (undoLog == null) {
        _statusMessage = 'Nothing left to undo.';
      } else {
        _statusMessage =
            'Restored ${_plural(undoLog.successCount, 'file')}, ${undoLog.failureCount} failed.';
        await _notifyMediaScannerForBatch(undoLog);
      }
      await refreshHistory();
      if (_currentPlan != null && _hasAllFilesAccess) {
        await scan();
      } else if (_hasAllFilesAccess) {
        await refreshActiveDirectorySummary();
      }
      notifyListeners();
      return undoLog;
    } catch (e) {
      _errorMessage = 'Undo failed: $e';
      notifyListeners();
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    files.removeListener(notifyListeners);
    files.dispose();
    appearanceListenable.dispose();
    cleaner.dispose();
    super.dispose();
  }
}
