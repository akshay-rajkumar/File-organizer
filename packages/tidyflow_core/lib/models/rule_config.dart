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

class AiConfig {
  const AiConfig({
    this.enabled = false,
    this.endpoint = 'http://localhost:11434',
    this.model = 'qwen3:1.7b',
    this.allowAutoRename = false,
    this.timeoutMs = 8000,
  });

  final bool enabled;
  final String endpoint;
  final String model;
  final bool allowAutoRename;
  final int timeoutMs;

  AiConfig copyWith({
    bool? enabled,
    String? endpoint,
    String? model,
    bool? allowAutoRename,
    int? timeoutMs,
  }) {
    return AiConfig(
      enabled: enabled ?? this.enabled,
      endpoint: endpoint ?? this.endpoint,
      model: model ?? this.model,
      allowAutoRename: allowAutoRename ?? this.allowAutoRename,
      timeoutMs: timeoutMs ?? this.timeoutMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'endpoint': endpoint,
        'model': model,
        'allowAutoRename': allowAutoRename,
        'timeoutMs': timeoutMs,
      };

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    return AiConfig(
      enabled: json['enabled'] as bool? ?? false,
      endpoint: json['endpoint'] as String? ?? 'http://localhost:11434',
      model: json['model'] as String? ?? 'qwen3:1.7b',
      allowAutoRename:
          (json['allowAutoRename'] ?? json['allow_auto_rename']) as bool? ??
              false,
      timeoutMs:
          ((json['timeoutMs'] ?? json['timeout_ms']) as num? ?? 8000).toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiConfig &&
          other.enabled == enabled &&
          other.endpoint == endpoint &&
          other.model == model &&
          other.allowAutoRename == allowAutoRename &&
          other.timeoutMs == timeoutMs);

  @override
  int get hashCode =>
      Object.hash(enabled, endpoint, model, allowAutoRename, timeoutMs);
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
    buffer.writeln('  endpoint: ${_yamlQuote(aiConfig.endpoint)}');
    buffer.writeln('  model: ${_yamlQuote(aiConfig.model)}');
    buffer.writeln('  allow_auto_rename: ${aiConfig.allowAutoRename}');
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
