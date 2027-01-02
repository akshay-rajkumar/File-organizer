import '../config/smart_rename_rules.dart';
import '../models/smart_rename_models.dart';
import 'evidence_reconciler.dart';
import 'layout_analyzer.dart';
import 'sensitive_data_redactor.dart';

class ExtractedSignals {
  const ExtractedSignals({
    required this.sanitizedText,
    required this.titleLines,
    required this.headings,
    required this.keywords,
    required this.entity,
    required this.subject,
    required this.documentDate,
    required this.dateSourceLabel,
    required this.redactedTags,
    required this.filteredLineCount,
    this.structuredFields = const {},
    this.unit,
    this.semester,
    this.isLowTextDensity = false,
  });

  final String sanitizedText;
  final List<String> titleLines;
  final List<String> headings;
  final List<String> keywords;
  final String? entity;
  final String? subject;
  final DateTime? documentDate;
  final String? dateSourceLabel;
  final List<String> redactedTags;
  final int filteredLineCount;
  final Map<String, String> structuredFields;
  final String? unit;
  final String? semester;
  final bool isLowTextDensity;
}

class KeywordExtractionService {
  const KeywordExtractionService({
    SensitiveDataRedactor? redactor,
    EvidenceReconciler? reconciler,
    LayoutAnalyzer? layoutAnalyzer,
  })  : _redactor = redactor ?? const SensitiveDataRedactor(),
        _reconciler = reconciler ?? const EvidenceReconciler(),
        _layoutAnalyzer = layoutAnalyzer ?? const LayoutAnalyzer();

  final SensitiveDataRedactor _redactor;
  final EvidenceReconciler _reconciler;
  final LayoutAnalyzer _layoutAnalyzer;

  static const Set<String> _stopwords = {
    'the',
    'and',
    'for',
    'with',
    'from',
    'this',
    'that',
    'your',
    'you',
    'are',
    'was',
    'were',
    'have',
    'has',
    'had',
    'not',
    'but',
    'all',
    'any',
    'can',
    'will',
    'into',
    'about',
    'more',
    'date',
    'time',
    'name',
    'total',
    'amount',
    'number',
    'page',
    'copy',
    'please',
    'thank',
    'thanks',
    'details',
    'status',
    'http',
    'https',
    'www',
    'com',
  };

  static const Map<String, int> _months = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  ExtractedSignals extract(
    ExtractedContent content,
    SmartRenameRuleCatalog catalog,
  ) {
    final evidence = _reconciler.reconcile(content);
    final structured = _layoutAnalyzer.analyze(
      cleanLines: evidence.cleanLines,
      titleLines: evidence.titleLines,
      headings: evidence.headings,
      layoutBlocks: evidence.layoutBlocks,
    );

    final entity = _detectEntity(
      titleLines: evidence.titleLines,
      headings: evidence.headings,
      cleanLines: evidence.cleanLines,
      fullText: evidence.sanitizedText,
      structured: structured,
      catalog: catalog,
    );
    final subject = _detectSubject(
      titleLines: evidence.titleLines,
      headings: evidence.headings,
      fullText: evidence.sanitizedText,
      structured: structured,
      catalog: catalog,
      entity: entity,
    );

    final isScreenshotName = RegExp(
      r'^(?:screenshot|screen_shot|scr)[_\s\-]?',
      caseSensitive: false,
    ).hasMatch(content.fileName);

    final dateHit = _detectDocumentDate(
      evidence.cleanLines,
      content.fileName,
      structured: structured,
      allowScreenshotFilenameDate:
          !isScreenshotName || !evidence.isLowTextDensity,
    );

    final keywords = _extractTopKeywords(
      cleanLines: evidence.cleanLines,
      titleLines: evidence.titleLines,
    );

    return ExtractedSignals(
      sanitizedText: evidence.sanitizedText,
      titleLines: evidence.titleLines,
      headings: evidence.headings,
      keywords: keywords,
      entity: entity,
      subject: subject,
      documentDate: dateHit?.date,
      dateSourceLabel: dateHit?.sourceLabel,
      redactedTags: evidence.redactedTags,
      filteredLineCount: evidence.cleanLines.length,
      structuredFields: structured.toNonEmptyMap(),
      unit: structured.unit,
      semester: structured.semester,
      isLowTextDensity: evidence.isLowTextDensity,
    );
  }

  String? _detectEntity({
    required List<String> titleLines,
    required List<String> headings,
    required List<String> cleanLines,
    required String fullText,
    required StructuredDocumentFields structured,
    required SmartRenameRuleCatalog catalog,
  }) {
    final priorityZone = '${titleLines.join('\n')}\n${headings.join('\n')}';

    // 1. Check known entities in title/headings first.
    for (final candidate in catalog.knownEntities) {
      final re = RegExp(
        r'\b' + RegExp.escape(candidate) + r'\b',
        caseSensitive: false,
      );
      if (re.hasMatch(priorityZone)) return candidate;
    }

    // 2. Full organization phrases in title/heading lines (e.g. "Acme Solutions").
    final titleOrgPattern = RegExp(
      r'\b([A-Z][A-Za-z0-9&]{2,20}(?:\s+[A-Z][A-Za-z0-9&]{2,20}){0,2}\s+(?:University|Institute|College|Hospital|Airlines|Bank|Technologies|Solutions|Pvt\s+Ltd|Inc|LLC))\b',
    );
    for (final line in titleLines) {
      final m = titleOrgPattern.firstMatch(line);
      if (m != null) {
        final safe = _redactor.redactForFilename(m.group(1)!.trim());
        if (safe.length >= 2 &&
            !_redactor.containsSensitiveToken(safe) &&
            safe.split(RegExp(r'\s+')).length <= 4) {
          return safe;
        }
      }
    }

    // 3. Structured company / institution from tabular labels.
    final structuredOrg = structured.company ?? structured.institution;
    if (structuredOrg != null && structuredOrg.isNotEmpty) {
      final safe = _redactor.redactForFilename(structuredOrg);
      if (safe.length >= 2 && safe.split(RegExp(r'\s+')).length <= 4) {
        return safe;
      }
    }

    // 3. Known entities anywhere in document body (ignoring repo/profile deliverable mentions).
    for (final candidate in catalog.knownEntities) {
      if (candidate == 'GitHub' &&
          RegExp(r'\bgithub\s+(?:repo|repository|link|url|profile)\b',
                  caseSensitive: false)
              .hasMatch(fullText)) {
        continue;
      }
      final re = RegExp(
        r'\b' + RegExp.escape(candidate) + r'\b',
        caseSensitive: false,
      );
      if (re.hasMatch(fullText)) return candidate;
    }

    // 4. Organization regex fallback (never extracts personal names).
    final orgPatterns = [
      RegExp(
        r'(?:vendor|merchant|billed\s+by|issued\s+by|company|institution|university|college|hospital|airline|employer|paid\s+to)\s*[:\-]\s*([A-Z][\p{L}0-9&\.\- ]{1,34})',
        caseSensitive: false,
        unicode: true,
      ),
      RegExp(
        r'\b([A-Z][A-Za-z0-9&]{2,20}(?:\s+[A-Z][A-Za-z0-9&]{2,20}){0,2}\s+(?:University|Institute|College|Hospital|Airlines|Bank|Technologies|Solutions|Pvt\s+Ltd|Inc|LLC))\b',
      ),
    ];
    final candidateLines = [...titleLines, ...cleanLines.take(25)];
    for (final line in candidateLines) {
      for (final pat in orgPatterns) {
        final m = pat.firstMatch(line);
        if (m != null) {
          final raw = m.group(1)?.trim() ?? '';
          final safe = _redactor.redactForFilename(raw);
          if (safe.length >= 2 &&
              !_redactor.containsSensitiveToken(safe) &&
              safe.split(RegExp(r'\s+')).length <= 4) {
            return safe;
          }
        }
      }
    }
    return null;
  }

  String? _detectSubject({
    required List<String> titleLines,
    required List<String> headings,
    required String fullText,
    required StructuredDocumentFields structured,
    required SmartRenameRuleCatalog catalog,
    required String? entity,
  }) {
    // 1. Canonical subject keywords in title/headings ALWAYS win first so
    // "Database Management Systems" becomes concise "DBMS" instead of trailing words.
    final lowerPriority =
        '${titleLines.join(' ')} ${headings.join(' ')}'.toLowerCase();
    final lowerAll = fullText.toLowerCase();

    for (final entry in catalog.subjectKeywords.entries) {
      final re = RegExp(
        r'(?<!\w)' + RegExp.escape(entry.key) + r's?(?!\w)',
      );
      if (re.hasMatch(lowerPriority)) return entry.value;
    }

    // 2. Direct structured topic (Course Name, Subject, Product, Event, Destination).
    final directTopic = structured.courseName ??
        structured.subject ??
        structured.productName ??
        structured.eventName ??
        structured.destination;
    if (directTopic != null && directTopic.isNotEmpty) {
      final lowerTopic = directTopic.toLowerCase();
      for (final entry in catalog.subjectKeywords.entries) {
        if (RegExp(r'(?<!\w)' + RegExp.escape(entry.key) + r's?(?!\w)')
            .hasMatch(lowerTopic)) {
          return entry.value;
        }
      }
      if (entity == null ||
          directTopic.toLowerCase() != entity.toLowerCase()) {
        return directTopic;
      }
    }

    // 3. Concise Placement Preparation heading check.
    if (lowerPriority.contains('placement preparation') ||
        lowerPriority.contains('campus placement')) {
      return 'Placement_Preparation';
    }

    // 4. Skip single-subject extraction on multi-subject timetables / date sheets unless title names one.
    final isTimetableDoc = RegExp(
      r'\b(?:timetable|time\s*table|exam(?:ination)?\s+schedule|date\s*sheet)\b',
      caseSensitive: false,
    ).hasMatch(lowerAll);
    if (isTimetableDoc) {
      return null;
    }

    if (lowerAll.contains('internship')) {
      return null;
    }
    for (final entry in catalog.subjectKeywords.entries) {
      final re = RegExp(
        r'(?<!\w)' + RegExp.escape(entry.key) + r's?(?!\w)',
      );
      if (re.hasMatch(lowerAll)) return entry.value;
    }
    return null;
  }

  ({DateTime date, String sourceLabel})? _detectDocumentDate(
    List<String> lines,
    String fileName, {
    required StructuredDocumentFields structured,
    required bool allowScreenshotFilenameDate,
  }) {
    final labeledDateCue = RegExp(
      r'\b(invoice\s*date|bill\s*date|statement\s*date|exam\s*date|date\s*of\s*exam|travel\s*date|departure|check-?in|event\s*date|payment\s*date|paid\s*on|order\s*date|sample\s*date|report\s*date|test\s*date|dated|date\s*of\s*issue|issued\s*on|awarded\s*on)\b',
      caseSensitive: false,
    );
    final ignoreDateCue = RegExp(
      r'\b(printed\s*on|downloaded\s*on|generated\s*on|last\s*updated|birth|dob|expires?|valid\s*thru|valid\s*till|copyright|member\s*since)\b',
      caseSensitive: false,
    );

    ({DateTime date, String sourceLabel, int score})? best;

    void consider(DateTime? dt, int score, String label) {
      if (dt == null || dt.year < 1995 || dt.year > 2040) return;
      if (best == null || score > best!.score) {
        best = (date: dt, sourceLabel: label, score: score);
      }
    }

    void scanLine(String line, int baseScore, String label) {
      // ISO YYYY-MM-DD
      for (final m in RegExp(
        r'\b(20\d{2}|19\d{2})[-/](0?[1-9]|1[0-2])[-/](0?[1-9]|[12]\d|3[01])\b',
      ).allMatches(line)) {
        consider(
          _safeDate(
            int.parse(m.group(1)!),
            int.parse(m.group(2)!),
            int.parse(m.group(3)!),
          ),
          baseScore + 3,
          label,
        );
      }
      // DD/MM/YYYY or DD-MM-YYYY
      for (final m in RegExp(
        r'\b(0?[1-9]|[12]\d|3[01])[-/](0?[1-9]|1[0-2])[-/](20\d{2}|19\d{2})\b',
      ).allMatches(line)) {
        consider(
          _safeDate(
            int.parse(m.group(3)!),
            int.parse(m.group(2)!),
            int.parse(m.group(1)!),
          ),
          baseScore + 2,
          label,
        );
      }
      // DD MMM YYYY (e.g. 14 Mar 2026)
      for (final m in RegExp(
        r'\b(0?[1-9]|[12]\d|3[01])\s+(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)[,\s]+(20\d{2}|19\d{2})\b',
        caseSensitive: false,
      ).allMatches(line)) {
        final mo = _months[m.group(2)!.toLowerCase()];
        if (mo != null) {
          consider(
            _safeDate(
              int.parse(m.group(3)!),
              mo,
              int.parse(m.group(1)!),
            ),
            baseScore + 3,
            label,
          );
        }
      }
      // MMM DD, YYYY (e.g. March 14, 2026)
      for (final m in RegExp(
        r'\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+(0?[1-9]|[12]\d|3[01])[,\s]+(20\d{2}|19\d{2})\b',
        caseSensitive: false,
      ).allMatches(line)) {
        final mo = _months[m.group(1)!.toLowerCase()];
        if (mo != null) {
          consider(
            _safeDate(
              int.parse(m.group(3)!),
              mo,
              int.parse(m.group(2)!),
            ),
            baseScore + 3,
            label,
          );
        }
      }
    }

    // 1. Check labeled tabular dates first.
    for (final rawDateText in [
      structured.examDateText,
      structured.invoiceDateText,
      structured.travelDateText,
      structured.eventDateText,
    ]) {
      if (rawDateText != null && rawDateText.isNotEmpty) {
        scanLine(rawDateText, 16, 'document date');
      }
    }

    // 2. Scan clean lines (excluding print/download/DOB/expiry cues).
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (ignoreDateCue.hasMatch(line)) continue;
      final hasExplicitCue = labeledDateCue.hasMatch(line);
      final baseScore = hasExplicitCue ? 12 : (i < 12 ? 5 : 2);
      scanLine(line, baseScore, hasExplicitCue ? 'document date' : 'content date');
    }

    // 3. Filename date fallback ONLY when allowed (never for sparse/UI-only screenshots).
    if (best == null && allowScreenshotFilenameDate) {
      final compact = RegExp(r'(20\d{2})[\-_]?(0[1-9]|1[0-2])[\-_]?(0[1-9]|[12]\d|3[01])')
          .firstMatch(fileName);
      if (compact != null) {
        final dt = _safeDate(
          int.parse(compact.group(1)!),
          int.parse(compact.group(2)!),
          int.parse(compact.group(3)!),
        );
        if (dt != null) {
          return (date: dt, sourceLabel: 'filename date');
        }
      }
    }

    if (best == null) return null;
    return (date: best!.date, sourceLabel: best!.sourceLabel);
  }

  DateTime? _safeDate(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) return null;
    return dt;
  }

  List<String> _extractTopKeywords({
    required List<String> cleanLines,
    required List<String> titleLines,
  }) {
    final counts = <String, double>{};
    void addTokens(String text, double weight) {
      for (final m in RegExp(r'\b[\p{L}][\p{L}\p{N}]{2,24}\b', unicode: true)
          .allMatches(text)) {
        final word = m.group(0)!;
        final lower = word.toLowerCase();
        if (_stopwords.contains(lower)) continue;
        if (RegExp(r'^\d+$').hasMatch(word)) continue;
        counts[word] = (counts[word] ?? 0) + weight;
      }
    }

    for (final t in titleLines) {
      addTokens(t, 3.0);
    }
    for (final line in cleanLines.take(25)) {
      addTokens(line, 1.0);
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(6).map((e) => e.key).toList();
  }
}
