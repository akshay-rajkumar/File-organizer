import '../models/smart_rename_models.dart';
import 'filename_quality_scorer.dart';
import 'filename_sanitizer.dart';
import 'personalization_store.dart';
import 'sensitive_data_redactor.dart';

class FilenameGenerationService {
  FilenameGenerationService({
    FilenameSanitizer? sanitizer,
    SensitiveDataRedactor? redactor,
    FilenameQualityScorer? qualityScorer,
    PersonalizationStore? personalizationStore,
  })  : _sanitizer = sanitizer ?? const FilenameSanitizer(),
        _redactor = redactor ?? const SensitiveDataRedactor(),
        _qualityScorer = qualityScorer ?? const FilenameQualityScorer(),
        _personalizationStore = personalizationStore;

  final FilenameSanitizer _sanitizer;
  final SensitiveDataRedactor _redactor;
  final FilenameQualityScorer _qualityScorer;
  final PersonalizationStore? _personalizationStore;

  SmartRenameSuggestion generate({
    required ExtractedContent content,
    required SmartRenameClassification classification,
    required RenamePreferences preferences,
    PersonalizationStore? personalizationOverride,
  }) {
    final ext = FilenameSanitizer.normalizeExtension(content.extension);
    final originalBase = _stripExt(content.fileName, ext);

    if (content.isUnsupported) {
      return SmartRenameSuggestion(
        sourcePath: content.sourcePath,
        originalFileName: content.fileName,
        extension: ext,
        fileSizeBytes: content.fileSizeBytes,
        modifiedAt: content.modifiedAt,
        extractionSource: content.extractionSource,
        classification: classification,
        confidenceScore: 0.0,
        confidenceLevel: ConfidenceLevel.low,
        confidenceReason: classification.reason,
        recommendedBaseName: originalBase,
        recommendedFileName: content.fileName,
        alternatives: const [],
        hasLowConfidenceFallback: true,
        isSupported: false,
        unsupportedReason:
            content.warningMessage ?? 'This file type is not supported yet.',
        redactedSensitiveTags: classification.redactedSensitiveTags,
      );
    }

    final effectiveSeparator = preferences.namingStyle == NamingStyle.snakeCase
        ? SeparatorStyle.underscore
        : preferences.separator;
    final effectiveCaps = preferences.namingStyle == NamingStyle.snakeCase
        ? CapitalizationStyle.lowerCase
        : preferences.capitalization;
    final activeStore = personalizationOverride ?? _personalizationStore;

    final entityTokens = _safeTokens(classification.entity);
    final unitTokens = _safeTokens(
      classification.structuredFields['unit'],
      stripFillers: false,
    );
    final semesterTokens = _safeTokens(
      classification.structuredFields['semester'],
      stripFillers: false,
    );
    final typeTokens = _safeTokens(
      classification.documentTypeLabel,
      stripFillers: false,
    );
    final subjectTokens = _stripTrailingOverlap(
      _safeTokens(classification.subjectOrTopic),
      typeTokens,
    );
    final categoryTokens = _safeTokens(
      classification.categoryLabel,
      stripFillers: false,
    );

    final reliableDate = classification.documentDate;
    final dateStr = reliableDate != null
        ? FilenameSanitizer.formatDate(reliableDate, preferences.dateFormat)
        : '';

    final rawRecommendedTokens = _buildPrimaryTokens(
      preferences: preferences,
      subtype: classification.subtype,
      domain: classification.domain,
      structuredFields: classification.structuredFields,
      subjectRaw: classification.subjectOrTopic,
      categoryTokens: categoryTokens,
      entityTokens: entityTokens,
      subjectTokens: subjectTokens,
      unitTokens: unitTokens,
      semesterTokens: semesterTokens,
      typeTokens: typeTokens,
      dateStr: dateStr,
      fallbackHeadingTokens: _safeTokens(
        content.titleLines.isNotEmpty
            ? _redactor.redactForFilename(content.titleLines.first)
            : '',
      ).take(3).toList(),
    );

    final personalizedRecommendedTokens = activeStore != null
        ? activeStore.applyToTokens(rawRecommendedTokens)
        : rawRecommendedTokens;

    final budgetedRecommendedTokens = _fitTokensBudget(
      personalizedRecommendedTokens,
      essentialTailCount: typeTokens.length,
      hasTrailingDate: dateStr.isNotEmpty &&
          preferences.namingStyle != NamingStyle.dateEntity,
      preferKeepDateOverSubject:
          classification.domain == DocumentDomain.finance ||
              classification.domain == DocumentDomain.travel,
      maxLength: preferences.maxLength,
      sep: effectiveSeparator.char,
    );

    final recommendedBase = _sanitizer.formatTokens(
      budgetedRecommendedTokens,
      separator: effectiveSeparator,
      capitalization: effectiveCaps,
      maxLength: preferences.maxLength,
      fallback: _fallbackBase(classification, reliableDate),
    );

    // Quality & safety restraint: preserve clear existing names or low-confidence files.
    final shouldKeepOriginal = _qualityScorer.shouldPreserveOriginal(
      originalBase: originalBase,
      candidateBase: recommendedBase,
      confidence: classification.confidenceLevel,
    );
    if (shouldKeepOriginal && originalBase.trim().isNotEmpty) {
      final keepFull = _sanitizer.buildFullFileName(
        baseName: originalBase,
        originalExtension: ext,
        maxBaseLength: preferences.maxLength,
        separator: effectiveSeparator,
      );
      return SmartRenameSuggestion(
        sourcePath: content.sourcePath,
        originalFileName: content.fileName,
        extension: ext,
        fileSizeBytes: content.fileSizeBytes,
        modifiedAt: content.modifiedAt,
        extractionSource: content.extractionSource,
        classification: classification,
        confidenceScore: classification.confidenceScore,
        confidenceLevel: classification.confidenceLevel,
        confidenceReason: classification.confidenceLevel == ConfidenceLevel.low
            ? classification.reason
            : 'Your existing filename is already clear and descriptive.',
        recommendedBaseName: _stripExt(keepFull, ext),
        recommendedFileName: keepFull,
        alternatives: [
          SuggestionOption(
            variant: SuggestionVariant.recommended,
            baseName: _stripExt(keepFull, ext),
            fullFileName: keepFull,
            reason: 'Existing filename kept for safety and clarity',
          ),
        ],
        extractedSummaryKeywords: classification.matchedKeywords
            .map((k) => _redactor.redactForFilename(k))
            .where((k) => k.isNotEmpty)
            .take(4)
            .toList(),
        hasLowConfidenceFallback:
            classification.confidenceLevel == ConfidenceLevel.low,
        isSupported: true,
        redactedSensitiveTags: classification.redactedSensitiveTags,
      );
    }

    final recommendedFull = _sanitizer.buildFullFileName(
      baseName: recommendedBase,
      originalExtension: ext,
      maxBaseLength: preferences.maxLength,
      separator: effectiveSeparator,
    );

    // Variant 2: Short (concise entity/subject + type, omits secondary date/unit).
    final shortRawTokens = <String>[
      if (entityTokens.isNotEmpty) ...entityTokens,
      if (subjectTokens.isNotEmpty &&
          !_tokensMatch(subjectTokens, entityTokens))
        ...subjectTokens.take(2),
      ...typeTokens,
    ];
    final shortTokens = activeStore != null
        ? activeStore.applyToTokens(shortRawTokens)
        : shortRawTokens;
    final shortBase = _sanitizer.formatTokens(
      shortTokens,
      separator: effectiveSeparator,
      capitalization: effectiveCaps,
      maxLength: preferences.maxLength,
      fallback: recommendedBase,
    );
    final shortFull = _sanitizer.buildFullFileName(
      baseName: shortBase,
      originalExtension: ext,
      maxBaseLength: preferences.maxLength,
      separator: effectiveSeparator,
    );

    // Variant 3: Detailed (adds semester / unit / domain / reliable date).
    final detailedRawTokens = <String>[
      if (entityTokens.isNotEmpty) ...entityTokens,
      if (subjectTokens.isNotEmpty &&
          !_tokensMatch(subjectTokens, entityTokens))
        ...subjectTokens,
      if (semesterTokens.isNotEmpty) ...semesterTokens,
      if (unitTokens.isNotEmpty && !_containsTokens(subjectTokens, unitTokens))
        ...unitTokens,
      ...typeTokens,
      if (dateStr.isNotEmpty) dateStr,
    ];
    final detailedTokens = activeStore != null
        ? activeStore.applyToTokens(detailedRawTokens)
        : detailedRawTokens;
    final detailedBase = _sanitizer.formatTokens(
      detailedTokens,
      separator: effectiveSeparator,
      capitalization: effectiveCaps,
      maxLength: (preferences.maxLength + 12).clamp(32, 96),
      fallback: recommendedBase,
    );
    final detailedFull = _sanitizer.buildFullFileName(
      baseName: detailedBase,
      originalExtension: ext,
      maxBaseLength: (preferences.maxLength + 12).clamp(32, 96),
      separator: effectiveSeparator,
    );

    // Optional Date-based variant ONLY when a genuine content/event date exists.
    final String? dateFull = reliableDate != null
        ? () {
            final isoDate = FilenameSanitizer.formatDate(
              reliableDate,
              preferences.dateFormat == DateFormatPreference.none
                  ? DateFormatPreference.isoYyyyMmDd
                  : preferences.dateFormat,
            );
            final rawDateToks = <String>[
              if (isoDate.isNotEmpty) isoDate,
              if (entityTokens.isNotEmpty) ...entityTokens,
              if (subjectTokens.isNotEmpty &&
                  !_tokensMatch(subjectTokens, entityTokens))
                ...subjectTokens,
              ...typeTokens,
            ];
            final toks = activeStore != null
                ? activeStore.applyToTokens(rawDateToks)
                : rawDateToks;
            final base = _sanitizer.formatTokens(
              toks,
              separator: effectiveSeparator,
              capitalization: effectiveCaps,
              maxLength: preferences.maxLength,
              fallback: recommendedBase,
            );
            return _sanitizer.buildFullFileName(
              baseName: base,
              originalExtension: ext,
              maxBaseLength: preferences.maxLength,
              separator: effectiveSeparator,
            );
          }()
        : null;

    // Deduplicated up-to-3 distinct options.
    final options = <SuggestionOption>[
      SuggestionOption(
        variant: SuggestionVariant.recommended,
        baseName: _stripExt(recommendedFull, ext),
        fullFileName: recommendedFull,
        reason: classification.reason,
      ),
    ];
    final seenFull = <String>{recommendedFull.toLowerCase()};

    if (seenFull.add(shortFull.toLowerCase())) {
      options.add(
        SuggestionOption(
          variant: SuggestionVariant.short,
          baseName: _stripExt(shortFull, ext),
          fullFileName: shortFull,
          reason: 'Shorter scannable name',
        ),
      );
    }
    if (seenFull.add(detailedFull.toLowerCase())) {
      options.add(
        SuggestionOption(
          variant: SuggestionVariant.detailed,
          baseName: _stripExt(detailedFull, ext),
          fullFileName: detailedFull,
          reason: 'Includes extra context for easy searching',
        ),
      );
    }
    if (options.length < 3 &&
        dateFull != null &&
        seenFull.add(dateFull.toLowerCase())) {
      options.add(
        SuggestionOption(
          variant: SuggestionVariant.dateBased,
          baseName: _stripExt(dateFull, ext),
          fullFileName: dateFull,
          reason: 'Date-first chronological sorting',
        ),
      );
    }

    return SmartRenameSuggestion(
      sourcePath: content.sourcePath,
      originalFileName: content.fileName,
      extension: ext,
      fileSizeBytes: content.fileSizeBytes,
      modifiedAt: content.modifiedAt,
      extractionSource: content.extractionSource,
      classification: classification,
      confidenceScore: classification.confidenceScore,
      confidenceLevel: classification.confidenceLevel,
      confidenceReason: classification.reason,
      recommendedBaseName: _stripExt(recommendedFull, ext),
      recommendedFileName: recommendedFull,
      alternatives: options.take(3).toList(),
      extractedSummaryKeywords: classification.matchedKeywords
          .map((k) => _redactor.redactForFilename(k))
          .where((k) => k.isNotEmpty)
          .take(4)
          .toList(),
      hasLowConfidenceFallback:
          classification.confidenceLevel == ConfidenceLevel.low,
      isSupported: true,
      redactedSensitiveTags: classification.redactedSensitiveTags,
    );
  }

  /// Dynamic live preview helper for Naming Preferences UI.
  String buildPreferencesPreview(
    RenamePreferences preferences, {
    PersonalizationStore? personalizationStore,
  }) {
    final sampleContent = ExtractedContent(
      sourcePath: '/storage/emulated/0/Download/IMG_20260314.pdf',
      fileName: 'IMG_20260314.pdf',
      extension: '.pdf',
      fileSizeBytes: 245760,
      modifiedAt: DateTime(2026, 3, 14),
      extractionSource: ExtractionSource.pdfEmbeddedText,
    );
    final sampleClass = SmartRenameClassification(
      domain: DocumentDomain.finance,
      subtype: DocumentSubtype.invoice,
      categoryLabel: 'Finance',
      documentTypeLabel: 'Invoice',
      entity: 'Acme',
      subjectOrTopic: 'Cloud_Hosting',
      documentDate: DateTime(2026, 3, 14),
      dateSourceLabel: 'document date',
      matchedKeywords: const ['invoice', 'tax invoice'],
      score: 9.2,
      confidenceScore: 0.91,
      confidenceLevel: ConfidenceLevel.high,
      reason: 'Preview sample',
    );
    return generate(
      content: sampleContent,
      classification: sampleClass,
      preferences: preferences,
      personalizationOverride: personalizationStore,
    ).recommendedFileName;
  }

  static const Set<String> _trimmableSubjectConnectors = {
    'and',
    'of',
    'the',
    'in',
    'for',
    'to',
    'with',
    'design',
    'analysis',
  };

  List<String> _stripTrailingOverlap(
    List<String> subjectTokens,
    List<String> typeTokens,
  ) {
    if (subjectTokens.isEmpty || typeTokens.isEmpty) return subjectTokens;
    final out = List<String>.from(subjectTokens);
    // Strip exact trailing overlap with typeTokens (e.g. "... Question Bank" + "Question_Bank").
    if (out.length >= typeTokens.length) {
      final tail = out.sublist(out.length - typeTokens.length);
      var match = true;
      for (var i = 0; i < typeTokens.length; i++) {
        if (tail[i].toLowerCase() != typeTokens[i].toLowerCase()) {
          match = false;
          break;
        }
      }
      if (match) {
        out.removeRange(out.length - typeTokens.length, out.length);
        return out;
      }
    }
    return out;
  }

  List<String> _buildPrimaryTokens({
    required RenamePreferences preferences,
    required DocumentSubtype subtype,
    required DocumentDomain domain,
    required Map<String, String> structuredFields,
    required String? subjectRaw,
    required List<String> categoryTokens,
    required List<String> entityTokens,
    required List<String> subjectTokens,
    required List<String> unitTokens,
    required List<String> semesterTokens,
    required List<String> typeTokens,
    required String dateStr,
    required List<String> fallbackHeadingTokens,
  }) {
    // Only suppress noisy e-commerce product names (e.g. headphones model) when a
    // finance/travel vendor already identifies an invoice/receipt/ticket cleanly.
    final productFromTable = structuredFields['productName'];
    final suppressProductNoise = entityTokens.isNotEmpty &&
        (domain == DocumentDomain.finance || domain == DocumentDomain.travel) &&
        subtype != DocumentSubtype.examFeeReceipt &&
        productFromTable != null &&
        subjectRaw != null &&
        productFromTable.toLowerCase() == subjectRaw.toLowerCase();

    final effectiveSubjectTokens =
        suppressProductNoise ? const <String>[] : subjectTokens;

    final includeSemesterInPrimary = semesterTokens.isNotEmpty &&
        (subtype == DocumentSubtype.labManual ||
            subtype == DocumentSubtype.labRecord ||
            subtype == DocumentSubtype.timetable ||
            subtype == DocumentSubtype.examTimetable ||
            subtype == DocumentSubtype.syllabus ||
            subtype == DocumentSubtype.internalAssessment);

    final coreIdentity = <String>[
      if (entityTokens.isNotEmpty) ...entityTokens,
      if (effectiveSubjectTokens.isNotEmpty &&
          !_tokensMatch(effectiveSubjectTokens, entityTokens))
        ...effectiveSubjectTokens,
      if (unitTokens.isNotEmpty &&
          !_containsTokens(effectiveSubjectTokens, unitTokens))
        ...unitTokens,
    ];
    if (coreIdentity.isEmpty && fallbackHeadingTokens.isNotEmpty) {
      coreIdentity.addAll(fallbackHeadingTokens.take(2));
    }

    switch (preferences.namingStyle) {
      case NamingStyle.dateEntity:
        return [
          if (dateStr.isNotEmpty) dateStr,
          if (preferences.includeCategory) ...categoryTokens,
          ...coreIdentity,
          ...typeTokens,
          if (includeSemesterInPrimary) ...semesterTokens,
        ];
      case NamingStyle.categoryEntityDate:
        return [
          ...categoryTokens,
          ...coreIdentity,
          ...typeTokens,
          if (includeSemesterInPrimary) ...semesterTokens,
          if (dateStr.isNotEmpty) dateStr,
        ];
      case NamingStyle.customTemplate:
        return _expandTemplate(
          template: preferences.customTemplate,
          category: categoryTokens.join(' '),
          entity: entityTokens.join(' '),
          subject: effectiveSubjectTokens.join(' '),
          type: typeTokens.join(' '),
          date: dateStr,
          fallbackTokens: [...coreIdentity, ...typeTokens],
        );
      case NamingStyle.cleanTitleCase:
      case NamingStyle.snakeCase:
      case NamingStyle.descriptive:
        return [
          if (preferences.includeCategory) ...categoryTokens,
          ...coreIdentity,
          ...typeTokens,
          if (includeSemesterInPrimary) ...semesterTokens,
          if (dateStr.isNotEmpty) dateStr,
        ];
    }
  }

  /// Trims overly verbose middle topic words (or optional trailing date on educational
  /// files) before dropping essential document type tokens when exceeding [maxLength].
  List<String> _fitTokensBudget(
    List<String> tokens, {
    required int essentialTailCount,
    required bool hasTrailingDate,
    required bool preferKeepDateOverSubject,
    required int maxLength,
    required String sep,
  }) {
    final fullTail = essentialTailCount + (hasTrailingDate ? 1 : 0);
    if (tokens.length <= fullTail + 1) return tokens;
    if (tokens.join(sep).length <= maxLength) return tokens;

    // For non-finance/travel files (e.g. NPTEL Hall Ticket / Study Notes), if
    // entity + subject + type fits cleanly without the trailing date, drop date
    // before truncating core course/subject words.
    if (hasTrailingDate && !preferKeepDateOverSubject) {
      final withoutDate = tokens.sublist(0, tokens.length - 1);
      if (withoutDate.join(sep).length <= maxLength) {
        return withoutDate;
      }
    }

    final activeTailCount =
        hasTrailingDate && !preferKeepDateOverSubject ? essentialTailCount : fullTail;
    final activeTokens = hasTrailingDate && !preferKeepDateOverSubject
        ? tokens.sublist(0, tokens.length - 1)
        : tokens;

    if (activeTokens.length <= activeTailCount + 1) return activeTokens;

    final headCount = activeTokens.length - activeTailCount;
    final head = List<String>.from(activeTokens.take(headCount));
    final tail = activeTokens.skip(headCount).toList();

    // 1. Drop low-information connector words in head first.
    head.removeWhere(
      (t) =>
          head.length > 1 &&
          _trimmableSubjectConnectors.contains(t.toLowerCase()),
    );
    final combined = [...head, ...tail];
    if (combined.join(sep).length <= maxLength) return combined;

    // 2. If head is still too long, trim middle/trailing head words while keeping at least 1 head word.
    while (head.length > 1 && [...head, ...tail].join(sep).length > maxLength) {
      head.removeLast();
    }
    return [...head, ...tail];
  }

  List<String> _expandTemplate({
    required String template,
    required String category,
    required String entity,
    required String subject,
    required String type,
    required String date,
    required List<String> fallbackTokens,
  }) {
    var expanded = template;
    expanded = expanded.replaceAll('{category}', category);
    expanded =
        expanded.replaceAll('{entity}', entity.isNotEmpty ? entity : subject);
    expanded = expanded.replaceAll('{subject}', subject);
    expanded = expanded.replaceAll('{type}', type);
    expanded = expanded.replaceAll('{date}', date);
    final tokens = _sanitizer.tokenizeAndClean(expanded, stripFillers: false);
    return tokens.isEmpty ? fallbackTokens : tokens;
  }

  List<String> _safeTokens(String? input, {bool stripFillers = true}) {
    if (input == null || input.trim().isEmpty) return const [];
    final redacted = _redactor.redactForFilename(input);
    return _sanitizer.tokenizeAndClean(redacted, stripFillers: stripFillers);
  }

  bool _tokensMatch(List<String> a, List<String> b) {
    if (a.isEmpty || b.isEmpty) return false;
    return a.join(' ').toLowerCase() == b.join(' ').toLowerCase();
  }

  bool _containsTokens(List<String> haystack, List<String> needle) {
    if (needle.isEmpty || haystack.isEmpty) return false;
    final h = haystack.map((e) => e.toLowerCase()).join(' ');
    final n = needle.map((e) => e.toLowerCase()).join(' ');
    return h.contains(n);
  }

  String _fallbackBase(SmartRenameClassification cls, DateTime? date) {
    if (date != null) {
      final y = date.year.toString().padLeft(4, '0');
      final m = date.month.toString().padLeft(2, '0');
      final d = date.day.toString().padLeft(2, '0');
      return '${cls.documentTypeLabel}_$y-$m-$d';
    }
    return cls.documentTypeLabel;
  }

  String _stripExt(String fullName, String ext) {
    if (ext.isNotEmpty && fullName.toLowerCase().endsWith(ext)) {
      return fullName.substring(0, fullName.length - ext.length);
    }
    return fullName;
  }
}
