import '../models/smart_rename_models.dart';
import 'filename_sanitizer.dart';
import 'sensitive_data_redactor.dart';

class FilenameGenerationService {
  FilenameGenerationService({
    FilenameSanitizer? sanitizer,
    SensitiveDataRedactor? redactor,
  })  : _sanitizer = sanitizer ?? const FilenameSanitizer(),
        _redactor = redactor ?? const SensitiveDataRedactor();

  final FilenameSanitizer _sanitizer;
  final SensitiveDataRedactor _redactor;

  SmartRenameSuggestion generate({
    required ExtractedContent content,
    required SmartRenameClassification classification,
    required RenamePreferences preferences,
  }) {
    final ext = FilenameSanitizer.normalizeExtension(content.extension);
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
        recommendedBaseName: _stripExt(content.fileName, ext),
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

    final entityTokens = _safeTokens(classification.entity);
    final subjectTokens = _safeTokens(classification.subjectOrTopic);
    final typeTokens = _safeTokens(
      classification.documentTypeLabel,
      stripFillers: false,
    );
    final categoryTokens = _safeTokens(
      classification.categoryLabel,
      stripFillers: false,
    );

    final effectiveDate = classification.documentDate ?? content.modifiedAt;
    final dateStr =
        FilenameSanitizer.formatDate(effectiveDate, preferences.dateFormat);
    final monthYearStr =
        FilenameSanitizer.formatDate(effectiveDate, DateFormatPreference.yyyyMm);

    // 1. Recommended style driven by user preferences
    final recommendedTokens = _buildPrimaryTokens(
      preferences: preferences,
      categoryTokens: categoryTokens,
      entityTokens: entityTokens,
      subjectTokens: subjectTokens,
      typeTokens: typeTokens,
      dateStr: dateStr,
      fallbackHeadingTokens: _safeTokens(
        content.titleLines.isNotEmpty
            ? _redactor.redactForFilename(content.titleLines.first)
            : '',
      ).take(3).toList(),
    );

    final recommendedBase = _sanitizer.formatTokens(
      recommendedTokens,
      separator: effectiveSeparator,
      capitalization: effectiveCaps,
      maxLength: preferences.maxLength,
      fallback: _fallbackBase(classification, effectiveDate),
    );
    final recommendedFull = _sanitizer.buildFullFileName(
      baseName: recommendedBase,
      originalExtension: ext,
      maxBaseLength: preferences.maxLength,
      separator: effectiveSeparator,
    );

    // 2. Descriptive alternative (Entity/Subject + Type without forcing date unless empty)
    final descriptiveTokens = <String>[
      if (entityTokens.isNotEmpty) ...entityTokens,
      if (subjectTokens.isNotEmpty &&
          !_tokensMatch(subjectTokens, entityTokens))
        ...subjectTokens,
      ...typeTokens,
      if (monthYearStr.isNotEmpty && entityTokens.isEmpty && subjectTokens.isEmpty)
        monthYearStr,
    ];
    final descriptiveBase = _sanitizer.formatTokens(
      descriptiveTokens,
      separator: effectiveSeparator,
      capitalization: effectiveCaps,
      maxLength: preferences.maxLength,
      fallback: recommendedBase,
    );
    final descriptiveFull = _sanitizer.buildFullFileName(
      baseName: descriptiveBase,
      originalExtension: ext,
      maxBaseLength: preferences.maxLength,
      separator: effectiveSeparator,
    );

    // 3. Date-based alternative (Date + Entity/Subject + Type)
    final isoDate = FilenameSanitizer.formatDate(
      effectiveDate,
      preferences.dateFormat == DateFormatPreference.none
          ? DateFormatPreference.isoYyyyMmDd
          : preferences.dateFormat,
    );
    final dateTokens = <String>[
      if (isoDate.isNotEmpty) isoDate,
      if (entityTokens.isNotEmpty) ...entityTokens,
      if (subjectTokens.isNotEmpty &&
          !_tokensMatch(subjectTokens, entityTokens))
        ...subjectTokens,
      ...typeTokens,
    ];
    final dateBase = _sanitizer.formatTokens(
      dateTokens,
      separator: effectiveSeparator,
      capitalization: effectiveCaps,
      maxLength: preferences.maxLength,
      fallback: recommendedBase,
    );
    final dateFull = _sanitizer.buildFullFileName(
      baseName: dateBase,
      originalExtension: ext,
      maxBaseLength: preferences.maxLength,
      separator: effectiveSeparator,
    );

    // Build deduplicated up-to-3 suggestions.
    final options = <SuggestionOption>[
      SuggestionOption(
        variant: SuggestionVariant.recommended,
        baseName: _stripExt(recommendedFull, ext),
        fullFileName: recommendedFull,
        reason: classification.reason,
      ),
    ];
    final seenFull = <String>{recommendedFull.toLowerCase()};

    if (seenFull.add(descriptiveFull.toLowerCase())) {
      options.add(
        SuggestionOption(
          variant: SuggestionVariant.descriptive,
          baseName: _stripExt(descriptiveFull, ext),
          fullFileName: descriptiveFull,
          reason: 'Focuses on topic & document type',
        ),
      );
    }
    if (seenFull.add(dateFull.toLowerCase())) {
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
  String buildPreferencesPreview(RenamePreferences preferences) {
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
    ).recommendedFileName;
  }

  List<String> _buildPrimaryTokens({
    required RenamePreferences preferences,
    required List<String> categoryTokens,
    required List<String> entityTokens,
    required List<String> subjectTokens,
    required List<String> typeTokens,
    required String dateStr,
    required List<String> fallbackHeadingTokens,
  }) {
    final coreIdentity = <String>[
      if (entityTokens.isNotEmpty) ...entityTokens,
      if (subjectTokens.isNotEmpty &&
          !_tokensMatch(subjectTokens, entityTokens))
        ...subjectTokens,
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
        ];
      case NamingStyle.categoryEntityDate:
        return [
          ...categoryTokens,
          ...coreIdentity,
          ...typeTokens,
          if (dateStr.isNotEmpty) dateStr,
        ];
      case NamingStyle.customTemplate:
        return _expandTemplate(
          template: preferences.customTemplate,
          category: categoryTokens.join(' '),
          entity: entityTokens.join(' '),
          subject: subjectTokens.join(' '),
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
          if (dateStr.isNotEmpty) dateStr,
        ];
    }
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
    expanded = expanded.replaceAll('{entity}', entity.isNotEmpty ? entity : subject);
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

  String _fallbackBase(SmartRenameClassification cls, DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${cls.documentTypeLabel}_$y-$m-$d';
  }

  String _stripExt(String fullName, String ext) {
    if (ext.isNotEmpty && fullName.toLowerCase().endsWith(ext)) {
      return fullName.substring(0, fullName.length - ext.length);
    }
    return fullName;
  }
}
