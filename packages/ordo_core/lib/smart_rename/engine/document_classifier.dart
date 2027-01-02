import 'dart:math' as math;

import '../config/smart_rename_rules.dart';
import '../models/smart_rename_models.dart';
import 'keyword_extractor.dart';

class DocumentClassifier {
  DocumentClassifier({
    SmartRenameRuleCatalog? catalog,
    KeywordExtractionService? keywordExtractor,
  })  : _catalog = catalog ?? SmartRenameRuleCatalog.defaults(),
        _keywordExtractor = keywordExtractor ?? const KeywordExtractionService();

  final SmartRenameRuleCatalog _catalog;
  final KeywordExtractionService _keywordExtractor;

  static final RegExp _screenshotFilenamePattern = RegExp(
    r'^(?:screenshot|screen_shot|scr)[_\s\-]?',
    caseSensitive: false,
  );

  SmartRenameClassification classify(ExtractedContent content) {
    if (content.isUnsupported) {
      return SmartRenameClassification(
        domain: DocumentDomain.general,
        subtype: DocumentSubtype.unsupported,
        categoryLabel: 'Unsupported',
        documentTypeLabel: 'File',
        confidenceScore: 0.0,
        confidenceLevel: ConfidenceLevel.low,
        reason: content.warningMessage ?? 'File format is not supported yet',
      );
    }

    final signals = _keywordExtractor.extract(content, _catalog);
    final lowerText = signals.sanitizedText.toLowerCase();
    final lowerTitleZone =
        '${signals.titleLines.join(' ')} ${signals.headings.join(' ')}'
            .toLowerCase();
    final lowerFilename = content.fileName.toLowerCase();
    final ext = content.extension.toLowerCase();

    var bestScore = 0.0;
    var secondBestScore = 0.0;
    ClassificationRuleEntry? bestRule;
    var bestMatchedKeywords = <String>[];
    var bestStrongMatches = 0;

    for (final rule in _catalog.rules) {
      var score = 0.0;
      final matched = <String>[];
      var strongHits = 0;

      for (final neg in rule.negativeKeywords) {
        if (lowerText.contains(neg)) {
          score -= 2.5;
        }
      }

      for (final phrase in rule.strongPhrases) {
        if (lowerTitleZone.contains(phrase)) {
          score += 3.8;
          strongHits++;
          matched.add(phrase);
        } else if (lowerText.contains(phrase)) {
          score += 2.4;
          strongHits++;
          matched.add(phrase);
        }
      }

      for (final entry in rule.keywords.entries) {
        final kw = entry.key;
        final w = entry.value;
        final pat = RegExp(r'\b' + RegExp.escape(kw) + r'\b');
        if (pat.hasMatch(lowerTitleZone)) {
          score += w * 1.9;
          matched.add(kw);
        } else if (pat.hasMatch(lowerText)) {
          score += w;
          matched.add(kw);
        } else if (pat.hasMatch(lowerFilename)) {
          score += w * 0.45;
          matched.add(kw);
        }
      }

      if (rule.supportedExtensions.isNotEmpty &&
          rule.supportedExtensions.contains(ext) &&
          matched.isNotEmpty) {
        score += 0.6;
      }

      score *= rule.baseWeight;

      if (score > bestScore) {
        secondBestScore = bestScore;
        bestScore = score;
        bestRule = rule;
        bestMatchedKeywords = matched.toSet().toList();
        bestStrongMatches = strongHits;
      } else if (score > secondBestScore) {
        secondBestScore = score;
      }
    }

    final isScreenshotFile = _screenshotFilenamePattern.hasMatch(content.fileName) ||
        (content.extractionSource == ExtractionSource.imageOcr &&
            lowerFilename.contains('screenshot'));

    // Restraint guard: do not assign specific categories from weak single-token noise.
    final hasSubstantialMatch = bestRule != null &&
        bestScore >= 2.2 &&
        (bestMatchedKeywords.length >= 2 || bestStrongMatches >= 1 || bestScore >= 4.0);

    if (hasSubstantialMatch) {
      final margin = (bestScore - secondBestScore).clamp(0.0, 5.0);
      var confidence = 0.34 +
          math.min(0.38, bestScore * 0.042) +
          math.min(0.14, bestMatchedKeywords.length * 0.035) +
          (signals.entity != null ? 0.08 : 0.0) +
          (signals.documentDate != null ? 0.07 : 0.0) +
          math.min(0.06, margin * 0.02);

      // Single-keyword matches cap strictly at Medium confidence.
      if (bestMatchedKeywords.length < 2 && bestStrongMatches == 0) {
        confidence = math.min(confidence, 0.68);
      }
      if (!content.hasUsableText) {
        confidence = math.min(confidence, 0.48);
      }

      confidence = confidence.clamp(0.15, 0.98);
      final level = ConfidenceLevel.fromScore(confidence);
      final reason = _buildReason(
        rule: bestRule,
        matched: bestMatchedKeywords,
        signals: signals,
        content: content,
      );

      return SmartRenameClassification(
        domain: bestRule.domain,
        subtype: bestRule.subtype,
        categoryLabel: bestRule.domain.label,
        documentTypeLabel: bestRule.typeLabel,
        entity: signals.entity,
        subjectOrTopic: signals.subject,
        documentDate: signals.documentDate,
        dateSourceLabel: signals.dateSourceLabel,
        matchedKeywords: bestMatchedKeywords,
        score: bestScore,
        confidenceScore: confidence,
        confidenceLevel: level,
        reason: reason,
        redactedSensitiveTags: signals.redactedTags,
      );
    }

    // Screenshot fallback with extracted context
    if (isScreenshotFile) {
      final hasContext = signals.entity != null ||
          signals.subject != null ||
          signals.keywords.length >= 2;
      final confidence = hasContext ? 0.58 : 0.38;
      return SmartRenameClassification(
        domain: DocumentDomain.general,
        subtype: DocumentSubtype.screenshot,
        categoryLabel: 'Screenshot',
        documentTypeLabel: 'Screenshot',
        entity: signals.entity,
        subjectOrTopic: signals.subject ??
            (signals.keywords.isNotEmpty ? signals.keywords.first : null),
        documentDate: signals.documentDate ?? content.modifiedAt,
        dateSourceLabel: signals.documentDate != null
            ? signals.dateSourceLabel
            : 'file date',
        matchedKeywords: signals.keywords.take(3).toList(),
        score: bestScore,
        confidenceScore: confidence,
        confidenceLevel: ConfidenceLevel.fromScore(confidence),
        reason: hasContext
            ? 'Detected screenshot UI text and date'
            : 'Limited text in screenshot; using safe date label',
        redactedSensitiveTags: signals.redactedTags,
      );
    }

    // Generic fallback with safe restraint (never hallucinate from noise)
    final usableTopic = signals.entity ??
        signals.subject ??
        (signals.keywords.length >= 2 ? signals.keywords.first : null);
    final isEncrypted = content.isEncrypted;
    final hasAnySignal = !isEncrypted && usableTopic != null;
    final confidence = isEncrypted
        ? 0.20
        : (hasAnySignal ? 0.44 : 0.26);

    final fallbackReason = isEncrypted
        ? 'PDF is encrypted; using safe fallback name'
        : (content.hasUsableText
            ? 'Limited recognizable text; using safe descriptive fallback'
            : 'No readable text extracted; using file date fallback');

    return SmartRenameClassification(
      domain: DocumentDomain.general,
      subtype: ext == '.pdf'
          ? DocumentSubtype.scannedDocument
          : DocumentSubtype.genericDocument,
      categoryLabel: 'General',
      documentTypeLabel: ext == '.pdf' ? 'Document' : 'File',
      entity: signals.entity,
      subjectOrTopic: usableTopic,
      documentDate: signals.documentDate ?? content.modifiedAt,
      dateSourceLabel: signals.documentDate != null
          ? signals.dateSourceLabel
          : 'file date',
      matchedKeywords: signals.keywords.take(3).toList(),
      score: bestScore,
      confidenceScore: confidence,
      confidenceLevel: ConfidenceLevel.fromScore(confidence),
      reason: fallbackReason,
      redactedSensitiveTags: signals.redactedTags,
    );
  }

  String _buildReason({
    required ClassificationRuleEntry rule,
    required List<String> matched,
    required ExtractedSignals signals,
    required ExtractedContent content,
  }) {
    final parts = <String>[];
    if (matched.isNotEmpty) {
      final prettyMatched = matched.take(2).map((w) => '"$w"').join(', ');
      parts.add('Detected $prettyMatched');
    } else {
      parts.add('Matched ${rule.typeLabel.replaceAll('_', ' ')}');
    }
    if (signals.entity != null) {
      parts.add('entity "${signals.entity}"');
    } else if (signals.subject != null) {
      parts.add('topic "${signals.subject!.replaceAll('_', ' ')}"');
    }
    if (signals.documentDate != null) {
      final d = signals.documentDate!;
      final iso =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      parts.add('date $iso');
    } else if (content.extractionSource == ExtractionSource.filenameOnly) {
      parts.add('from filename signals');
    }
    return parts.join(', ');
  }
}
