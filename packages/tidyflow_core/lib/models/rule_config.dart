import 'package:yaml/yaml.dart';

class KeywordRule {
  const KeywordRule({
    required this.pattern,
    required this.targetCategory,
    required this.priority,
  });

  final String pattern;
  final String targetCategory;
  final int priority;

  Map<String, dynamic> toJson() => {
        'pattern': pattern,
        'targetCategory': targetCategory,
        'priority': priority,
      };

  factory KeywordRule.fromJson(Map<String, dynamic> json) {
    return KeywordRule(
      pattern: json['pattern'] as String,
      targetCategory:
          (json['targetCategory'] ?? json['target_category']) as String,
      priority: (json['priority'] as num? ?? 0).toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is KeywordRule &&
          other.pattern == pattern &&
          other.targetCategory == targetCategory &&
          other.priority == priority);

  @override
  int get hashCode => Object.hash(pattern, targetCategory, priority);
}

enum AiProvider {
  ollama(
    displayName: 'Local (Ollama)',
    shortLabel: 'Ollama',
    defaultEndpoint: 'http://localhost:11434',
    defaultModel: 'qwen3:1.7b',
    presetModels: [
      'qwen3:1.7b',
      'llama3.2:3b',
      'mistral:7b',
      'gemma3:4b',
      'phi4-mini',
    ],
    requiresApiKey: false,
  ),
  gemini(
    displayName: 'Google Gemini',
    shortLabel: 'Gemini',
    defaultEndpoint: 'https://generativelanguage.googleapis.com/v1beta/openai',
    defaultModel: 'gemini-3.5-flash-lite',
    presetModels: [
      'gemini-3.5-flash-lite',
      'gemini-2.5-flash',
      'gemini-2.5-flash-lite',
    ],
    requiresApiKey: true,
  ),
  openai(
    displayName: 'OpenAI',
    shortLabel: 'OpenAI',
    defaultEndpoint: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
    presetModels: [
      'gpt-4o-mini',
      'gpt-4.1-mini',
      'gpt-4.1-nano',
      'gpt-4o',
    ],
    requiresApiKey: true,
  ),
  groq(
    displayName: 'Groq',
    shortLabel: 'Groq',
    defaultEndpoint: 'https://api.groq.com/openai/v1',
    defaultModel: 'llama-3.1-8b-instant',
    presetModels: [
      'llama-3.1-8b-instant',
      'llama-3.3-70b-versatile',
      'qwen/qwen3-32b',
    ],
    requiresApiKey: true,
  ),
  openrouter(
    displayName: 'OpenRouter',
    shortLabel: 'OpenRouter',
    defaultEndpoint: 'https://openrouter.ai/api/v1',
    defaultModel: 'google/gemini-2.5-flash',
    presetModels: [
      'google/gemini-2.5-flash',
      'openai/gpt-4o-mini',
      'meta-llama/llama-3.1-8b-instruct',
    ],
    requiresApiKey: true,
  ),
  custom(
    displayName: 'Custom',
    shortLabel: 'Custom',
    defaultEndpoint: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
    presetModels: ['gpt-4o-mini'],
    requiresApiKey: true,
  );

  const AiProvider({
    required this.displayName,
    required this.shortLabel,
    required this.defaultEndpoint,
    required this.defaultModel,
    required this.presetModels,
    required this.requiresApiKey,
  });

  final String displayName;
  final String shortLabel;
  final String defaultEndpoint;
  final String defaultModel;
  final List<String> presetModels;
  final bool requiresApiKey;

  static AiProvider fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    for (final provider in AiProvider.values) {
      if (provider.name == normalized) return provider;
    }
    return AiProvider.ollama;
  }
}

class AiConfig {
  const AiConfig({
    this.enabled = false,
    this.provider = AiProvider.ollama,
    String? endpoint,
    String? model,
    this.allowAutoRename = false,
    this.sendFileSnippetsToCloud = false,
    this.timeoutMs = 10000,
  })  : endpoint = endpoint ??
            (provider == AiProvider.gemini
                ? 'https://generativelanguage.googleapis.com/v1beta/openai'
                : provider == AiProvider.openai || provider == AiProvider.custom
                    ? 'https://api.openai.com/v1'
                    : provider == AiProvider.groq
                        ? 'https://api.groq.com/openai/v1'
                        : provider == AiProvider.openrouter
                            ? 'https://openrouter.ai/api/v1'
                            : 'http://localhost:11434'),
        model = model ??
            (provider == AiProvider.gemini
                ? 'gemini-3.5-flash-lite'
                : provider == AiProvider.openai || provider == AiProvider.custom
                    ? 'gpt-4o-mini'
                    : provider == AiProvider.groq
                        ? 'llama-3.1-8b-instant'
                        : provider == AiProvider.openrouter
                            ? 'google/gemini-2.5-flash'
                            : 'qwen3:1.7b');

  final bool enabled;
  final AiProvider provider;
  final String endpoint;
  final String model;
  final bool allowAutoRename;
  final bool sendFileSnippetsToCloud;
  final int timeoutMs;

  AiConfig copyWith({
    bool? enabled,
    AiProvider? provider,
    String? endpoint,
    String? model,
    bool? allowAutoRename,
    bool? sendFileSnippetsToCloud,
    int? timeoutMs,
  }) {
    final nextProvider = provider ?? this.provider;
    return AiConfig(
      enabled: enabled ?? this.enabled,
      provider: nextProvider,
      endpoint: endpoint ?? this.endpoint,
      model: model ?? this.model,
      allowAutoRename: allowAutoRename ?? this.allowAutoRename,
      sendFileSnippetsToCloud:
          sendFileSnippetsToCloud ?? this.sendFileSnippetsToCloud,
      timeoutMs: timeoutMs ?? this.timeoutMs,
    );
  }

  /// Never serializes API keys. Secrets must be stored in [SecretStorePort].
  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'provider': provider.name,
        'endpoint': endpoint,
        'model': model,
        'allowAutoRename': allowAutoRename,
        'sendFileSnippetsToCloud': sendFileSnippetsToCloud,
        'timeoutMs': timeoutMs,
      };

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    final provider = AiProvider.fromString(json['provider'] as String?);
    final rawEndpoint = (json['endpoint'] as String?)?.trim();
    final rawModel = (json['model'] as String?)?.trim();
    return AiConfig(
      enabled: json['enabled'] as bool? ?? false,
      provider: provider,
      endpoint: (rawEndpoint != null && rawEndpoint.isNotEmpty)
          ? rawEndpoint
          : provider.defaultEndpoint,
      model: (rawModel != null && rawModel.isNotEmpty)
          ? rawModel
          : provider.defaultModel,
      allowAutoRename:
          (json['allowAutoRename'] ?? json['allow_auto_rename']) as bool? ??
              false,
      sendFileSnippetsToCloud: (json['sendFileSnippetsToCloud'] ??
              json['send_file_snippets_to_cloud']) as bool? ??
          false,
      timeoutMs:
          ((json['timeoutMs'] ?? json['timeout_ms']) as num? ?? 10000).toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiConfig &&
          other.enabled == enabled &&
          other.provider == provider &&
          other.endpoint == endpoint &&
          other.model == model &&
          other.allowAutoRename == allowAutoRename &&
          other.sendFileSnippetsToCloud == sendFileSnippetsToCloud &&
          other.timeoutMs == timeoutMs);

  @override
  int get hashCode => Object.hash(
        enabled,
        provider,
        endpoint,
        model,
        allowAutoRename,
        sendFileSnippetsToCloud,
        timeoutMs,
      );
}

class RuleConfig {
  const RuleConfig({
    required this.extensionCategories,
    required this.keywordRules,
    this.ignoredExtensions = defaultIgnoredExtensions,
    this.minFileAgeSeconds = 5,
    this.ignoreHiddenFiles = true,
    this.ignoreSymlinks = true,
    this.coldArchiveDays,
    this.aiConfig = const AiConfig(),
  });

  static const List<String> defaultIgnoredExtensions = [
    'crdownload',
    'part',
    'tmp',
    'download',
    'opdownload',
  ];

  static const Map<String, List<String>> defaultExtensionCategories = {
    'Documents': [
      'pdf',
      'docx',
      'doc',
      'txt',
      'md',
      'rtf',
      'odt',
      'xlsx',
      'xls',
      'pptx',
      'ppt',
      'csv',
    ],
    'Images': [
      'jpg',
      'jpeg',
      'png',
      'webp',
      'svg',
      'gif',
      'bmp',
      'heic',
      'avif',
    ],
    'Videos': ['mp4', 'mkv', 'mov', 'avi', 'webm'],
    'Audio': ['mp3', 'wav', 'flac', 'ogg', 'm4a', 'aac'],
    'Archives': ['zip', 'tar', 'gz', 'tgz', 'xz', 'bz2', 'rar', '7z'],
    'Installers': [
      'deb',
      'rpm',
      'appimage',
      'exe',
      'msi',
      'apk',
      'flatpakref',
    ],
    'Code': [
      'dart',
      'py',
      'js',
      'ts',
      'jsx',
      'tsx',
      'java',
      'cpp',
      'c',
      'h',
      'rs',
      'go',
      'json',
      'yaml',
      'yml',
      'sql',
      'sh',
    ],
  };

  static const List<KeywordRule> defaultKeywordRules = [
    KeywordRule(
      pattern: r'(invoice|receipt|bill|statement|tax|payslip)',
      targetCategory: 'Finance',
      priority: 100,
    ),
    KeywordRule(
      pattern: r'(screenshot|scr_|screen_shot|screen-recording)',
      targetCategory: 'Screenshots',
      priority: 95,
    ),
    KeywordRule(
      pattern: r'(resume|cv|cover[_ -]?letter|portfolio)',
      targetCategory: 'Career',
      priority: 90,
    ),
    KeywordRule(
      pattern: r'(ticket|boarding[_ -]?pass|itinerary|booking)',
      targetCategory: 'Travel',
      priority: 85,
    ),
    KeywordRule(
      pattern: r'(contract|agreement|nda|legal)',
      targetCategory: 'Legal',
      priority: 80,
    ),
  ];

  factory RuleConfig.defaults({AiConfig? aiConfig}) {
    return RuleConfig(
      extensionCategories: defaultExtensionCategories.map(
        (k, v) => MapEntry(k, List<String>.unmodifiable(v)),
      ),
      keywordRules: List<KeywordRule>.unmodifiable(defaultKeywordRules),
      ignoredExtensions: List<String>.unmodifiable(defaultIgnoredExtensions),
      minFileAgeSeconds: 5,
      ignoreHiddenFiles: true,
      ignoreSymlinks: true,
      coldArchiveDays: null,
      aiConfig: aiConfig ?? const AiConfig(),
    );
  }

  final Map<String, List<String>> extensionCategories;
  final List<KeywordRule> keywordRules;
  final List<String> ignoredExtensions;
  final int minFileAgeSeconds;
  final bool ignoreHiddenFiles;
  final bool ignoreSymlinks;
  final int? coldArchiveDays;
  final AiConfig aiConfig;

  RuleConfig copyWith({
    Map<String, List<String>>? extensionCategories,
    List<KeywordRule>? keywordRules,
    List<String>? ignoredExtensions,
    int? minFileAgeSeconds,
    bool? ignoreHiddenFiles,
    bool? ignoreSymlinks,
    int? coldArchiveDays,
    bool clearColdArchiveDays = false,
    AiConfig? aiConfig,
  }) {
    return RuleConfig(
      extensionCategories: extensionCategories ?? this.extensionCategories,
      keywordRules: keywordRules ?? this.keywordRules,
      ignoredExtensions: ignoredExtensions ?? this.ignoredExtensions,
      minFileAgeSeconds: minFileAgeSeconds ?? this.minFileAgeSeconds,
      ignoreHiddenFiles: ignoreHiddenFiles ?? this.ignoreHiddenFiles,
      ignoreSymlinks: ignoreSymlinks ?? this.ignoreSymlinks,
      coldArchiveDays:
          clearColdArchiveDays ? null : (coldArchiveDays ?? this.coldArchiveDays),
      aiConfig: aiConfig ?? this.aiConfig,
    );
  }

  Map<String, dynamic> toJson() => {
        'extensionCategories': extensionCategories,
        'keywordRules': keywordRules.map((e) => e.toJson()).toList(),
        'ignoredExtensions': ignoredExtensions,
        'minFileAgeSeconds': minFileAgeSeconds,
        'ignoreHiddenFiles': ignoreHiddenFiles,
        'ignoreSymlinks': ignoreSymlinks,
        'coldArchiveDays': coldArchiveDays,
        'aiConfig': aiConfig.toJson(),
      };

  factory RuleConfig.fromJson(Map<String, dynamic> json) {
    final rawExt = (json['extensionCategories'] ??
            json['extension_categories'] ??
            <String, dynamic>{}) as Map;
    final parsedExt = <String, List<String>>{};
    for (final entry in rawExt.entries) {
      final list = (entry.value as List)
          .map((e) => e.toString().toLowerCase().replaceFirst(RegExp(r'^\.'), ''))
          .toList();
      parsedExt[entry.key.toString()] = List<String>.unmodifiable(list);
    }

    final rawKeywords =
        (json['keywordRules'] ?? json['keyword_rules'] ?? const []) as List;
    final parsedKeywords = rawKeywords
        .map((e) => KeywordRule.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final rawIgnored = (json['ignoredExtensions'] ??
        json['ignored_extensions'] ??
        defaultIgnoredExtensions) as List;
    final parsedIgnored = rawIgnored
        .map((e) => e.toString().toLowerCase().replaceFirst(RegExp(r'^\.'), ''))
        .toList();

    final rawAi = json['aiConfig'] ?? json['ai_config'];
    final aiConfig = rawAi is Map
        ? AiConfig.fromJson(Map<String, dynamic>.from(rawAi))
        : const AiConfig();

    final rawCold = json['coldArchiveDays'] ?? json['cold_archive_days'];

    return RuleConfig(
      extensionCategories: Map<String, List<String>>.unmodifiable(parsedExt),
      keywordRules: List<KeywordRule>.unmodifiable(parsedKeywords),
      ignoredExtensions: List<String>.unmodifiable(parsedIgnored),
      minFileAgeSeconds: ((json['minFileAgeSeconds'] ??
              json['min_file_age_seconds']) as num? ??
          5)
          .toInt(),
      ignoreHiddenFiles: (json['ignoreHiddenFiles'] ??
          json['ignore_hidden_files']) as bool? ??
          true,
      ignoreSymlinks:
          (json['ignoreSymlinks'] ?? json['ignore_symlinks']) as bool? ?? true,
      coldArchiveDays: rawCold == null ? null : (rawCold as num).toInt(),
      aiConfig: aiConfig,
    );
  }

  factory RuleConfig.fromYaml(String yamlContent) {
    final doc = loadYaml(yamlContent);
    if (doc == null) {
      return RuleConfig.defaults();
    }
    if (doc is! YamlMap) {
      throw const FormatException('Rules YAML root must be a mapping');
    }
    final normalized = _yamlToPlain(doc) as Map<String, dynamic>;
    return RuleConfig.fromJson(normalized);
  }

  String toYamlString() {
    final buffer = StringBuffer();
    buffer.writeln('min_file_age_seconds: $minFileAgeSeconds');
    buffer.writeln('ignore_hidden_files: $ignoreHiddenFiles');
    buffer.writeln('ignore_symlinks: $ignoreSymlinks');
    buffer.writeln(
      'cold_archive_days: ${coldArchiveDays ?? 'null'}',
    );
    buffer.writeln('ignored_extensions:');
    for (final ext in ignoredExtensions) {
      buffer.writeln('  - $ext');
    }
    buffer.writeln('extension_categories:');
    for (final entry in extensionCategories.entries) {
      buffer.writeln('  ${entry.key}:');
      for (final ext in entry.value) {
        buffer.writeln('    - $ext');
      }
    }
    buffer.writeln('keyword_rules:');
    for (final rule in keywordRules) {
      buffer.writeln('  - pattern: ${_yamlQuote(rule.pattern)}');
      buffer.writeln('    target_category: ${_yamlQuote(rule.targetCategory)}');
      buffer.writeln('    priority: ${rule.priority}');
    }
    buffer.writeln('ai_config:');
    buffer.writeln('  enabled: ${aiConfig.enabled}');
    buffer.writeln('  provider: ${_yamlQuote(aiConfig.provider.name)}');
    buffer.writeln('  endpoint: ${_yamlQuote(aiConfig.endpoint)}');
    buffer.writeln('  model: ${_yamlQuote(aiConfig.model)}');
    buffer.writeln('  allow_auto_rename: ${aiConfig.allowAutoRename}');
    buffer.writeln(
      '  send_file_snippets_to_cloud: ${aiConfig.sendFileSnippetsToCloud}',
    );
    buffer.writeln('  timeout_ms: ${aiConfig.timeoutMs}');
    return buffer.toString();
  }

  static String _yamlQuote(String value) {
    final escaped = value.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    return '"$escaped"';
  }

  static dynamic _yamlToPlain(dynamic node) {
    if (node is YamlMap) {
      return {
        for (final entry in node.entries)
          entry.key.toString(): _yamlToPlain(entry.value),
      };
    }
    if (node is YamlList) {
      return node.map(_yamlToPlain).toList();
    }
    return node;
  }
}
