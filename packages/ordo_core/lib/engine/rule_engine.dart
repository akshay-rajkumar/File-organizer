import 'package:path/path.dart' as p;

import '../models/file_entry.dart';
import '../models/rule_config.dart';
import 'ai_classifier.dart';

class ClassificationResult {
  const ClassificationResult({
    required this.category,
    required this.targetFilename,
    required this.reason,
    this.usedAi = false,
  });

  final String category;
  final String targetFilename;
  final String reason;
  final bool usedAi;
}

class RuleEngine {
  RuleEngine({this.aiClassifier});

  final AiClassifier? aiClassifier;

  static final RegExp _vagueNameRegex = RegExp(
    r'^(document|scan|img|untitled|download|file|new)[\s_-]*(\(\d+\)|\d*)$',
    caseSensitive: false,
  );

  static final RegExp _hexOrNumericRegex = RegExp(
    r'^(?:[0-9a-f]{8,}|\d{6,})$',
    caseSensitive: false,
  );

  static const Set<String> _documentExtensions = {
    'pdf',
    'txt',
    'md',
    'doc',
    'docx',
    'rtf',
    'odt',
    'csv',
    'xlsx',
    'xls',
    'pptx',
    'ppt',
  };

  /// Returns `true` when [entry] is a document with a generic/vague stem or
  /// a random hex/numeric stem on `.pdf`/`.txt`.
  static bool isVaguelyNamedDocument(FileEntry entry) {
    final ext = entry.extension.toLowerCase();
    if (!_documentExtensions.contains(ext)) {
      return false;
    }
    final stem = p.basenameWithoutExtension(entry.name).trim();
    if (stem.isEmpty) return true;
    if (_vagueNameRegex.hasMatch(stem)) return true;
    if ((ext == 'pdf' || ext == 'txt') && _hexOrNumericRegex.hasMatch(stem)) {
      return true;
    }
    return false;
  }

  /// 3-tier classification pipeline:
  /// Tier 1: Keyword/regex rules (sorted descending by priority).
  /// Tier 2: Extension category map.
  /// Tier 3: Optional local AI fallback when uncategorized or vaguely named.
  Future<ClassificationResult> classify(
    FileEntry entry,
    RuleConfig config, {
    bool useAi = false,
  }) async {
    // Tier 1: Keyword / Regex rules
    final sortedRules = List<KeywordRule>.from(config.keywordRules)
      ..sort((a, b) => b.priority.compareTo(a.priority));

    for (final rule in sortedRules) {
      final regex = RegExp(rule.pattern, caseSensitive: false);
      if (regex.hasMatch(entry.name)) {
        return ClassificationResult(
          category: rule.targetCategory,
          targetFilename: AiClassifier.sanitizeStorageFilename(entry.name),
          reason: 'Matched keyword rule "${rule.pattern}"',
        );
      }
    }

    // Tier 2: Extension category lookup
    final ext = entry.extension.toLowerCase();
    String? extensionCategory;
    if (ext.isNotEmpty) {
      for (final mapEntry in config.extensionCategories.entries) {
        if (mapEntry.value.any((e) => e.toLowerCase() == ext)) {
          extensionCategory = mapEntry.key;
          break;
        }
      }
    }

    final isUncategorized = extensionCategory == null;
    final needsAi = useAi &&
        config.aiConfig.enabled &&
        aiClassifier != null &&
        (isUncategorized || isVaguelyNamedDocument(entry));

    // Tier 3: Optional Local AI fallback
    if (needsAi) {
      final allowedCategories = <String>{
        ...config.extensionCategories.keys,
        ...config.keywordRules.map((r) => r.targetCategory),
        'Others',
      }.toList()
        ..sort();

      final suggestion = await aiClassifier!.classify(
        entry,
        config.aiConfig,
        allowedCategories: allowedCategories,
      );

      if (suggestion != null && suggestion.category.isNotEmpty) {
        final finalFilename = (config.aiConfig.allowAutoRename &&
                suggestion.suggestedFilename != null &&
                suggestion.suggestedFilename!.isNotEmpty)
            ? suggestion.suggestedFilename!
            : entry.name;

        return ClassificationResult(
          category: suggestion.category,
          targetFilename: finalFilename,
          reason:
              'AI classification (${config.aiConfig.provider.shortLabel} · ${config.aiConfig.model}, confidence ${suggestion.confidence.toStringAsFixed(2)})',
          usedAi: true,
        );
      }
    }

    if (extensionCategory != null) {
      return ClassificationResult(
        category: extensionCategory,
        targetFilename: entry.name,
        reason: 'Matched extension .$ext',
      );
    }

    return ClassificationResult(
      category: 'Others',
      targetFilename: entry.name,
      reason: 'No keyword or extension match (fallback to Others)',
    );
  }
}
