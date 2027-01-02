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
    final lowerDocTypeHint =
        (signals.structuredFields['documentType'] ?? '').toLowerCase();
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
        if (lowerTitleZone.contains(neg)) {
          score -= 9.0;
        } else if (lowerText.contains(neg)) {
          score -= 4.5;
        }
      }

      if (lowerDocTypeHint.isNotEmpty) {
        final prettyType = rule.typeLabel.replaceAll('_', ' ').toLowerCase();
        if (lowerDocTypeHint.contains(prettyType) ||
            prettyType.contains(lowerDocTypeHint)) {
          score += 3.5;
          strongHits++;
          matched.add(prettyType);
        }
      }

      for (final phrase in rule.strongPhrases) {
        if (lowerTitleZone.contains(phrase)) {
          score += 3.9;
          strongHits++;
          matched.add(phrase);
        } else if (lowerText.contains(phrase)) {
          score += 2.6;
          strongHits++;
          matched.add(phrase);
        }
      }

      for (final entry in rule.keywords.entries) {
        final kw = entry.key;
        final w = entry.value;
        final pat = RegExp(r'(?<!\w)' + RegExp.escape(kw) + r'(?!\w)');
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

    // Restraint guard: reject weak single-token noise or low-density fragments.
    final hasSubstantialMatch = bestRule != null &&
        bestScore >= 2.3 &&
        (bestMatchedKeywords.length >= 2 ||
            bestStrongMatches >= 1 ||
            bestScore >= 4.0);

    if (hasSubstantialMatch) {
      final margin = (bestScore - secondBestScore).clamp(0.0, 5.0);
      final hasStructuredBoost =
          signals.structuredFields.containsKey('courseName') ||
              signals.structuredFields.containsKey('subject') ||
              signals.structuredFields.containsKey('productName') ||
              signals.structuredFields.containsKey('eventName') ||
              signals.structuredFields.containsKey('destination') ||
              signals.structuredFields.containsKey('unit');

      var confidence = 0.35 +
          math.min(0.38, bestScore * 0.043) +
          math.min(0.14, bestMatchedKeywords.length * 0.036) +
          (signals.entity != null ? 0.08 : 0.0) +
          (hasStructuredBoost ? 0.07 : 0.0) +
          (signals.documentDate != null ? 0.06 : 0.0) +
          math.min(0.06, margin * 0.02);

      // Penalize tight near-ties when overall evidence is moderate.
      if (secondBestScore > 0 && margin < 0.7 && bestScore < 5.5) {
        confidence -= 0.14;
      }
      // Single-keyword matches without strong multi-word anchor cap at Needs Review.
      if (bestMatchedKeywords.length < 2 && bestStrongMatches == 0) {
        confidence = math.min(confidence, 0.68);
      }
      if (!content.hasUsableText) {
        confidence = math.min(confidence, 0.48);
      }
      if (isScreenshotFile && signals.isLowTextDensity && bestStrongMatches == 0) {
        confidence = math.min(confidence, 0.46);
      }

      confidence = confidence.clamp(0.15, 0.98);
      final level = ConfidenceLevel.fromScore(confidence);
      final reason = _buildReason(
        rule: bestRule,
        matched: bestMatchedKeywords,
        signals: signals,
        content: content,
      );

      final structuredOut = <String, String>{
        ...signals.structuredFields,
        if (signals.unit != null) 'unit': signals.unit!,
        if (signals.semester != null) 'semester': signals.semester!,
      };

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
        structuredFields: structuredOut,
        score: bestScore,
        confidenceScore: confidence,
        confidenceLevel: level,
        reason: reason,
        redactedSensitiveTags: signals.redactedTags,
      );
    }

    // Ambiguous / low-context screenshot: stay Unsure and never invent content.modifiedAt!
    if (isScreenshotFile) {
      final hasContext = !signals.isLowTextDensity &&
          (signals.entity != null ||
              signals.subject != null ||
              signals.keywords.length >= 3);
      final confidence = hasContext ? 0.56 : 0.36;
      return SmartRenameClassification(
        domain: DocumentDomain.general,
        subtype: DocumentSubtype.screenshot,
        categoryLabel: 'Screenshot',
        documentTypeLabel: 'Screenshot',
        entity: signals.entity,
        subjectOrTopic: hasContext
            ? (signals.subject ??
                (signals.keywords.isNotEmpty ? signals.keywords.first : null))
            : null,
        documentDate: signals.documentDate,
        dateSourceLabel:
            signals.documentDate != null ? signals.dateSourceLabel : null,
        matchedKeywords: signals.keywords.take(3).toList(),
        structuredFields: signals.structuredFields,
        score: bestScore,
        confidenceScore: confidence,
        confidenceLevel: ConfidenceLevel.fromScore(confidence),
        reason: hasContext
            ? 'We found readable screen details, so review before renaming.'
            : 'Limited readable text was found in this screenshot.',
        redactedSensitiveTags: signals.redactedTags,
      );
    }

    // Generic fallback with strict restraint (never hallucinate dates or noisy names).
    final usableTopic = signals.entity ??
        signals.subject ??
        (!signals.isLowTextDensity && signals.keywords.length >= 3
            ? signals.keywords.first
            : null);
    final isEncrypted = content.isEncrypted;
    final hasAnySignal = !isEncrypted && usableTopic != null;
    final confidence = isEncrypted ? 0.20 : (hasAnySignal ? 0.44 : 0.26);

    final fallbackReason = isEncrypted
        ? 'This PDF is password-protected.'
        : 'We couldn\'t identify this document clearly.';

    return SmartRenameClassification(
      domain: DocumentDomain.general,
      subtype: ext == '.pdf'
          ? DocumentSubtype.scannedDocument
          : DocumentSubtype.genericDocument,
      categoryLabel: 'General',
      documentTypeLabel: ext == '.pdf' ? 'Document' : 'File',
      entity: signals.entity,
      subjectOrTopic: usableTopic,
      documentDate: signals.documentDate,
      dateSourceLabel:
          signals.documentDate != null ? signals.dateSourceLabel : null,
      matchedKeywords: signals.keywords.take(3).toList(),
      structuredFields: signals.structuredFields,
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
    final prettyType = rule.typeLabel.replaceAll('_', ' ').toLowerCase();
    final subject = signals.subject?.replaceAll('_', ' ');
    final entity = signals.entity;
    final topicDesc = [
      if (entity != null) entity,
      if (subject != null && subject.toLowerCase() != entity?.toLowerCase())
        subject,
    ].join(' · ');

    if (topicDesc.isNotEmpty && signals.documentDate != null) {
      final d = signals.documentDate!;
      final iso =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return 'We found $topicDesc and $prettyType details dated $iso in this document.';
    }
    if (topicDesc.isNotEmpty) {
      return 'We found $topicDesc and $prettyType details in this document.';
    }
    if (matched.isNotEmpty) {
      return 'We found ${matched.first} and $prettyType details in this file.';
    }
    if (content.extractionSource == ExtractionSource.filenameOnly) {
      return 'Suggested from existing filename details.';
    }
    return 'Identified as a $prettyType from file content.';
  }
}
