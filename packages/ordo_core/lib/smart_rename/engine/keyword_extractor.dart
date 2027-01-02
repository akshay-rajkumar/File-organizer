import '../config/smart_rename_rules.dart';
import '../models/smart_rename_models.dart';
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
}

class KeywordExtractionService {
  const KeywordExtractionService({
    SensitiveDataRedactor? redactor,
  }) : _redactor = redactor ?? const SensitiveDataRedactor();

  final SensitiveDataRedactor _redactor;

  static final List<RegExp> _statusBarAndUiNoise = [
    RegExp(r'^\d{1,2}:\d{2}(?:\s*[AP]M)?$', caseSensitive: false),
    RegExp(r'^(?:lte|5g|4g|3g|volte|wi-?fi|no service|searching)\b', caseSensitive: false),
    RegExp(r'^\d{1,3}%$'),
    RegExp(r'^(?:home|back|close|cancel|ok|done|next|skip|share|save|more options)$', caseSensitive: false),
    RegExp(r'^page\s+\d+(?:\s+of\s+\d+)?$', caseSensitive: false),
  ];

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
    final redaction = _redactor.redact(content.rawText);
    final sanitizedText = redaction.sanitizedText;

    final rawLines = sanitizedText
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final cleanLines = <String>[];
    for (final line in rawLines) {
      if (_isUiNoise(line)) continue;
      cleanLines.add(line);
    }

    final cleanTitles = <String>[];
    for (final t in content.titleLines) {
      final r = _redactor.redact(t).sanitizedText;
      if (r.isNotEmpty && !_isUiNoise(r)) cleanTitles.add(r);
    }
    if (cleanTitles.isEmpty && cleanLines.isNotEmpty) {
      cleanTitles.addAll(cleanLines.take(2));
    }

    final cleanHeadings = <String>[];
    for (final h in content.headings) {
      final r = _redactor.redact(h).sanitizedText;
      if (r.isNotEmpty && !_isUiNoise(r)) cleanHeadings.add(r);
    }
    if (cleanHeadings.isEmpty && cleanLines.isNotEmpty) {
      for (final line in cleanLines.take(8)) {
        if (line.length >= 4 && line.length <= 72) {
          cleanHeadings.add(line);
        }
      }
    }

    final entity = _detectEntity(
      titleLines: cleanTitles,
      headings: cleanHeadings,
      cleanLines: cleanLines,
      fullText: sanitizedText,
      catalog: catalog,
    );
    final subject = _detectSubject(
      titleLines: cleanTitles,
      headings: cleanHeadings,
      fullText: sanitizedText,
      catalog: catalog,
    );
    final dateHit = _detectDocumentDate(cleanLines, content.fileName);
    final keywords = _extractTopKeywords(
      cleanLines: cleanLines,
      titleLines: cleanTitles,
    );

    return ExtractedSignals(
      sanitizedText: cleanLines.join('\n'),
      titleLines: cleanTitles,
      headings: cleanHeadings,
      keywords: keywords,
      entity: entity,
      subject: subject,
      documentDate: dateHit?.date,
      dateSourceLabel: dateHit?.sourceLabel,
      redactedTags: redaction.redactedTags,
      filteredLineCount: cleanLines.length,
    );
  }

  bool _isUiNoise(String line) {
    final trimmed = line.trim();
    if (trimmed.length < 2) return true;
    for (final re in _statusBarAndUiNoise) {
      if (re.hasMatch(trimmed)) return true;
    }
    // Reject pure symbol / punctuation noise lines.
    final letterOrDigitCount =
        RegExp(r'[\p{L}\p{N}]', unicode: true).allMatches(trimmed).length;
    if (letterOrDigitCount < 2) return true;
    // Reject garbled OCR with very high non-alphanumeric symbol density.
    if (trimmed.length > 6 && letterOrDigitCount / trimmed.length < 0.40) {
      return true;
    }
    return false;
  }

  String? _detectEntity({
    required List<String> titleLines,
    required List<String> headings,
    required List<String> cleanLines,
    required String fullText,
    required SmartRenameRuleCatalog catalog,
  }) {
    final priorityZone = '${titleLines.join('\n')}\n${headings.join('\n')}';

    // 1. Check known entities in title/headings first, then body.
    for (final candidate in catalog.knownEntities) {
      final re = RegExp(
        r'\b' + RegExp.escape(candidate) + r'\b',
        caseSensitive: false,
      );
      if (re.hasMatch(priorityZone)) return candidate;
    }
    for (final candidate in catalog.knownEntities) {
      final re = RegExp(
        r'\b' + RegExp.escape(candidate) + r'\b',
        caseSensitive: false,
      );
      if (re.hasMatch(fullText)) return candidate;
    }

    // 2. Check structured header/organization patterns line-by-line so lines
    // never bleed into adjacent field labels.
    final orgPatterns = [
      RegExp(
        r'(?:vendor|merchant|billed\s+by|issued\s+by|from|company|institution|university|college|hospital|airline|employer)\s*[:\-]\s*([A-Z][\p{L}0-9&\.\- ]{1,34})',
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
          if (safe.length >= 2 && safe.split(RegExp(r'\s+')).length <= 4) {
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
    required SmartRenameRuleCatalog catalog,
  }) {
    final lowerPriority =
        '${titleLines.join(' ')} ${headings.join(' ')}'.toLowerCase();
    final lowerAll = fullText.toLowerCase();

    for (final entry in catalog.subjectKeywords.entries) {
      final re = RegExp(r'\b' + RegExp.escape(entry.key) + r'\b');
      if (re.hasMatch(lowerPriority)) return entry.value;
    }
    for (final entry in catalog.subjectKeywords.entries) {
      final re = RegExp(r'\b' + RegExp.escape(entry.key) + r'\b');
      if (re.hasMatch(lowerAll)) return entry.value;
    }
    return null;
  }

  ({DateTime date, String sourceLabel})? _detectDocumentDate(
    List<String> lines,
    String fileName,
  ) {
    final labeledDateCue = RegExp(
      r'\b(invoice\s*date|bill\s*date|statement\s*date|exam\s*date|travel\s*date|departure|check-?in|dated|date\s*of\s*issue|issued\s*on)\b',
      caseSensitive: false,
    );
    final ignoreDateCue = RegExp(
      r'\b(printed\s*on|downloaded\s*on|generated\s*on|birth|dob|expires?|valid\s*thru)\b',
      caseSensitive: false,
    );

    ({DateTime date, String sourceLabel, int score})? best;

    void consider(DateTime? dt, int score, String label) {
      if (dt == null || dt.year < 1995 || dt.year > 2040) return;
      if (best == null || score > best!.score) {
        best = (date: dt, sourceLabel: label, score: score);
      }
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (ignoreDateCue.hasMatch(line)) continue;
      final hasExplicitCue = labeledDateCue.hasMatch(line);
      final baseScore = hasExplicitCue ? 10 : (i < 10 ? 5 : 2);

      // ISO YYYY-MM-DD
      for (final m in RegExp(r'\b(20\d{2}|19\d{2})[-/](0?[1-9]|1[0-2])[-/](0?[1-9]|[12]\d|3[01])\b')
          .allMatches(line)) {
        final y = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        final d = int.parse(m.group(3)!);
        consider(
          _safeDate(y, mo, d),
          baseScore + 3,
          hasExplicitCue ? 'document date' : 'content date',
        );
      }

      // DD/MM/YYYY or DD-MM-YYYY
      for (final m in RegExp(r'\b(0?[1-9]|[12]\d|3[01])[-/](0?[1-9]|1[0-2])[-/](20\d{2}|19\d{2})\b')
          .allMatches(line)) {
        final d = int.parse(m.group(1)!);
        final mo = int.parse(m.group(2)!);
        final y = int.parse(m.group(3)!);
        consider(
          _safeDate(y, mo, d),
          baseScore + 2,
          hasExplicitCue ? 'document date' : 'content date',
        );
      }

      // DD MMM YYYY (e.g. 14 Mar 2026)
      for (final m in RegExp(
        r'\b(0?[1-9]|[12]\d|3[01])\s+(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)[,\s]+(20\d{2}|19\d{2})\b',
        caseSensitive: false,
      ).allMatches(line)) {
        final d = int.parse(m.group(1)!);
        final mo = _months[m.group(2)!.toLowerCase()];
        final y = int.parse(m.group(3)!);
        if (mo != null) {
          consider(
            _safeDate(y, mo, d),
            baseScore + 3,
            hasExplicitCue ? 'document date' : 'content date',
          );
        }
      }

      // MMM DD, YYYY (e.g. March 14, 2026)
      for (final m in RegExp(
        r'\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+(0?[1-9]|[12]\d|3[01])[,\s]+(20\d{2}|19\d{2})\b',
        caseSensitive: false,
      ).allMatches(line)) {
        final mo = _months[m.group(1)!.toLowerCase()];
        final d = int.parse(m.group(2)!);
        final y = int.parse(m.group(3)!);
        if (mo != null) {
          consider(
            _safeDate(y, mo, d),
            baseScore + 3,
            hasExplicitCue ? 'document date' : 'content date',
          );
        }
      }
    }

    // Fallback: date encoded cleanly in filename (e.g. Screenshot_20260314-120001)
    if (best == null) {
      final compact = RegExp(r'(20\d{2})(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])')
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
