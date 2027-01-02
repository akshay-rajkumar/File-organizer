import '../models/smart_rename_models.dart';
import 'sensitive_data_redactor.dart';

class StructuredDocumentFields {
  const StructuredDocumentFields({
    this.courseName,
    this.subject,
    this.semester,
    this.unit,
    this.department,
    this.documentTypeHint,
    this.institution,
    this.company,
    this.productName,
    this.eventName,
    this.destination,
    this.examDateText,
    this.invoiceDateText,
    this.travelDateText,
    this.eventDateText,
    this.extractedPairs = const {},
  });

  final String? courseName;
  final String? subject;
  final String? semester;
  final String? unit;
  final String? department;
  final String? documentTypeHint;
  final String? institution;
  final String? company;
  final String? productName;
  final String? eventName;
  final String? destination;
  final String? examDateText;
  final String? invoiceDateText;
  final String? travelDateText;
  final String? eventDateText;
  final Map<String, String> extractedPairs;

  Map<String, String> toNonEmptyMap() {
    final out = <String, String>{};
    if (courseName != null) out['courseName'] = courseName!;
    if (subject != null) out['subject'] = subject!;
    if (semester != null) out['semester'] = semester!;
    if (unit != null) out['unit'] = unit!;
    if (department != null) out['department'] = department!;
    if (documentTypeHint != null) out['documentType'] = documentTypeHint!;
    if (institution != null) out['institution'] = institution!;
    if (company != null) out['company'] = company!;
    if (productName != null) out['productName'] = productName!;
    if (eventName != null) out['eventName'] = eventName!;
    if (destination != null) out['destination'] = destination!;
    return out;
  }
}

/// Extracts structured key-value fields from tabular OCR text and spatial
/// bounding-box [LayoutBlock] regions without relying purely on linear order.
class LayoutAnalyzer {
  const LayoutAnalyzer({
    SensitiveDataRedactor? redactor,
  }) : _redactor = redactor ?? const SensitiveDataRedactor();

  final SensitiveDataRedactor _redactor;

  static const Set<String> _knownLabelPrefixes = {
    'course name',
    'course title',
    'course',
    'subject name',
    'subject',
    'paper name',
    'paper title',
    'paper',
    'module',
    'unit',
    'semester',
    'sem',
    'department',
    'dept',
    'document type',
    'doc type',
    'institution',
    'university',
    'college',
    'institute',
    'company',
    'employer',
    'vendor',
    'merchant',
    'sold by',
    'billed by',
    'issued by',
    'paid to',
    'job description',
    'role',
    'position',
    'track',
    'product name',
    'product',
    'item name',
    'event name',
    'event',
    'conference',
    'workshop',
    'hackathon',
    'destination',
    'arrival',
    'to city',
    'exam date',
    'date of exam',
    'invoice date',
    'bill date',
    'travel date',
    'departure date',
    'event date',
  };

  StructuredDocumentFields analyze({
    required List<String> cleanLines,
    required List<String> titleLines,
    required List<String> headings,
    required List<LayoutBlock> layoutBlocks,
  }) {
    final pairs = <String, String>{};

    void recordPair(String rawKey, String rawValue) {
      final key = rawKey.trim().toLowerCase().replaceAll(RegExp(r'[:|\-]+$'), '').trim();
      final value = _cleanFieldValue(rawValue);
      if (key.isEmpty || value.isEmpty) return;
      pairs.putIfAbsent(key, () => value);
    }

    // 1. Spatial label -> value matching across bounding boxes (same row or vertical cell).
    if (layoutBlocks.isNotEmpty) {
      for (final labelBlk in layoutBlocks) {
        final normLabel = labelBlk.text
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'[:|\-]+$'), '')
            .trim();
        if (!_knownLabelPrefixes.contains(normLabel)) continue;

        LayoutBlock? rightNeighbor;
        var bestRightDist = 999.0;
        LayoutBlock? belowNeighbor;
        var bestBelowDist = 999.0;

        for (final other in layoutBlocks) {
          if (identical(labelBlk, other) || other.pageIndex != labelBlk.pageIndex) {
            continue;
          }
          final maxH =
              labelBlk.height > other.height ? labelBlk.height : other.height;
          final yDiff = (labelBlk.centerY - other.centerY).abs();
          if (yDiff <= maxH * 0.9 && other.left >= labelBlk.right - 0.03) {
            final dx = other.left - labelBlk.right;
            if (dx < bestRightDist) {
              bestRightDist = dx;
              rightNeighbor = other;
            }
          }
          final dy = other.top - labelBlk.bottom;
          final xOverlap = other.right > labelBlk.left - 0.05 &&
              other.left < labelBlk.right + 0.15;
          if (dy >= -0.005 && dy <= maxH * 2.3 && xOverlap) {
            if (dy < bestBelowDist) {
              bestBelowDist = dy;
              belowNeighbor = other;
            }
          }
        }

        final target = rightNeighbor ?? belowNeighbor;
        if (target != null) {
          recordPair(normLabel, target.text);
        }
      }
    }

    // 2. Line-by-line delimited table cells (| , : , multi-space gap , adjacent next line).
    for (var i = 0; i < cleanLines.length; i++) {
      final line = cleanLines[i];

      // Pipe or tab delimited row: "Course Name | CS150 Cloud Computing"
      if (line.contains('|') || line.contains('\t')) {
        final cells = line
            .split(RegExp(r'\s*[\|\t]\s*'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        for (var c = 0; c + 1 < cells.length; c += 2) {
          recordPair(cells[c], cells[c + 1]);
        }
        if (cells.length == 2) {
          recordPair(cells[0], cells[1]);
        }
      }

      // Colon delimited: "Subject: Operating Systems" or "SEM2NOC26: CS150 Cloud Computing"
      final colonMatch = RegExp(
        r'^([A-Za-z][A-Za-z\s]{1,26}?)\s*[:\-]\s*(.+)$',
      ).firstMatch(line);
      if (colonMatch != null) {
        final k = colonMatch.group(1)!.trim();
        final v = colonMatch.group(2)!.trim();
        if (_knownLabelPrefixes.contains(k.toLowerCase())) {
          recordPair(k, v);
        } else if (k.toLowerCase() == 'hall ticket for' ||
            RegExp(r'^(?:sem\d*noc\d+|noc\d+|cs\d+|ec\d+|ee\d+|me\d+)$',
                    caseSensitive: false)
                .hasMatch(k)) {
          recordPair('course', v);
        }
      }

      // Inline key: value inside single-line flattened PDF blocks (e.g. "... Course: Operating Systems Problem Set ...").
      for (final inlineMatch in RegExp(
        r'\b(course\s*name|course|subject\s*name|subject|semester|unit|institution|company|destination|event\s*name)\s*[:]\s*([A-Za-z0-9\+\#&\.\s]{2,42}?)(?=\s+(?:problem\s+set|due\s+date|submission|exam\s+date|roll\s+no|semester|unit|candidates?|report|$))',
        caseSensitive: false,
      ).allMatches(line)) {
        recordPair(inlineMatch.group(1)!, inlineMatch.group(2)!);
      }

      // Standalone label followed immediately on the next line by a clean value.
      final standalone = line.toLowerCase().replaceAll(RegExp(r'[:|\-]+$'), '').trim();
      if (_knownLabelPrefixes.contains(standalone) && i + 1 < cleanLines.length) {
        final next = cleanLines[i + 1];
        final nextNorm = next.toLowerCase().replaceAll(RegExp(r'[:|\-]+$'), '').trim();
        if (!_knownLabelPrefixes.contains(nextNorm)) {
          recordPair(standalone, next);
        }
      }
    }

    // 3. Special MOOC / Hall ticket / Course header pattern:
    // e.g. "SEM2NOC26: CS150 Cloud Computing" -> "Cloud Computing"
    String? course = pairs['course name'] ??
        pairs['course title'] ??
        pairs['course'] ??
        pairs['subject name'] ??
        pairs['subject'] ??
        pairs['paper name'] ??
        pairs['paper title'] ??
        pairs['paper'] ??
        pairs['job description'] ??
        pairs['role'];
    if (course != null) {
      course = _stripCourseCodePrefix(course);
    }
    course ??= _extractCourseFromTitleOrHeadings([...titleLines, ...headings, ...cleanLines.take(12)]);

    String? subject = pairs['subject name'] ?? pairs['subject'];
    if (subject != null) {
      subject = _stripCourseCodePrefix(subject);
    }

    final semesterRaw = _normalizeSemester(
      pairs['semester'] ?? pairs['sem'] ?? _extractSemesterInline(cleanLines),
    );
    final unitRaw = _normalizeUnit(
      pairs['unit'] ??
          pairs['module'] ??
          _extractUnitInline([...titleLines, ...headings, ...cleanLines.take(10)]),
    );
    final dept = pairs['department'] ?? pairs['dept'];
    final docTypeHint = pairs['document type'] ?? pairs['doc type'];
    final institution = pairs['institution'] ??
        pairs['university'] ??
        pairs['college'] ??
        pairs['institute'];
    final company = pairs['company'] ??
        pairs['employer'] ??
        pairs['vendor'] ??
        pairs['merchant'] ??
        pairs['sold by'] ??
        pairs['billed by'] ??
        pairs['issued by'] ??
        pairs['paid to'];
    final product = pairs['product name'] ?? pairs['product'] ?? pairs['item name'];
    final eventName = pairs['event name'] ??
        pairs['event'] ??
        pairs['conference'] ??
        pairs['workshop'] ??
        pairs['hackathon'];
    final destination = pairs['destination'] ?? pairs['to city'] ?? pairs['arrival'];

    return StructuredDocumentFields(
      courseName: course,
      subject: subject,
      semester: semesterRaw,
      unit: unitRaw,
      department: dept,
      documentTypeHint: docTypeHint,
      institution: institution,
      company: company,
      productName: product,
      eventName: eventName,
      destination: destination,
      examDateText: pairs['exam date'] ?? pairs['date of exam'],
      invoiceDateText: pairs['invoice date'] ?? pairs['bill date'],
      travelDateText: pairs['travel date'] ?? pairs['departure date'],
      eventDateText: pairs['event date'],
      extractedPairs: pairs,
    );
  }

  String _cleanFieldValue(String raw) {
    final redacted = _redactor.redactForFilename(raw);
    var v = redacted.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Stop before inline secondary pipe column or personal-name spill.
    if (v.contains('|')) {
      v = v.split('|').first.trim();
    }
    if (v.length > 64) {
      v = v.substring(0, 64).trim();
    }
    if (_redactor.containsSensitiveToken(v)) return '';
    return v;
  }

  String _stripCourseCodePrefix(String raw) {
    var s = raw.trim();
    // Strip prefixes like "SEM2NOC26: CS150 " or "CS3401 - " or "21CSC202J: "
    s = s.replaceFirst(
      RegExp(
        r'^(?:SEM\d*NOC\d+\s*[:\-]\s*)?(?:[A-Z]{2,5}\d{2,4}[A-Z]?\s*[:\-]?\s+)?',
        caseSensitive: false,
      ),
      '',
    );
    return s.trim().isEmpty ? raw.trim() : s.trim();
  }

  String? _extractCourseFromTitleOrHeadings(List<String> lines) {
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final m = RegExp(
        r'(?:SEM\d*NOC\d+\s*[:\-]\s*|[A-Z]{2,4}\d{3,4}[A-Z]?\s*[:\-]\s+)([A-Za-z][A-Za-z0-9\+\#\s&]{2,42})',
      ).firstMatch(line);
      if (m != null) {
        final cand = _cleanFieldValue(m.group(1)!);
        if (cand.length >= 2) return cand;
      }
      if (RegExp(
        r'successfully\s+completing\s+the\s+course\s*$',
        caseSensitive: false,
      ).hasMatch(line.trim()) &&
          i + 1 < lines.length) {
        final next = _cleanFieldValue(lines[i + 1]);
        if (next.length >= 3 && next.length <= 48) return next;
      }
      if (RegExp(
        r'^programming\s+in\s+[A-Za-z\+\#]+$',
        caseSensitive: false,
      ).hasMatch(line.trim())) {
        final cand = _cleanFieldValue(line.trim());
        if (cand.length >= 3) return cand;
      }
    }
    return null;
  }

  String? _extractSemesterInline(List<String> lines) {
    for (final line in lines.take(15)) {
      final m = RegExp(
        r'\b(?:semester|sem)\s*[:\-]?\s*(I{1,3}|IV|VI{0,3}|[1-8])\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (m != null) {
        return 'Sem_${m.group(1)!.toUpperCase()}';
      }
    }
    return null;
  }

  String? _extractUnitInline(List<String> lines) {
    for (final line in lines.take(12)) {
      final m = RegExp(
        r'\b(unit|module|chapter)\s*[:\-]?\s*(I{1,3}|IV|V|\d{1,2})\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (m != null) {
        final kind = m.group(1)!.toLowerCase() == 'module'
            ? 'Module'
            : (m.group(1)!.toLowerCase() == 'chapter' ? 'Chapter' : 'Unit');
        return '${kind}_${m.group(2)!.toUpperCase()}';
      }
    }
    return null;
  }

  String? _normalizeSemester(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final t = raw.trim();
    if (RegExp(r'^sem(?:ester)?[\s_\-]+', caseSensitive: false).hasMatch(t)) {
      return t.replaceFirst(
        RegExp(r'^sem(?:ester)?[\s_\-]+', caseSensitive: false),
        'Sem_',
      );
    }
    return 'Sem_${t.replaceAll(RegExp(r'\s+'), '_')}';
  }

  String? _normalizeUnit(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final t = raw.trim();
    if (RegExp(r'^(?:unit|module|chapter)[\s_\-]+', caseSensitive: false)
        .hasMatch(t)) {
      final norm = t.replaceAll(RegExp(r'\s+'), '_');
      return norm[0].toUpperCase() + norm.substring(1);
    }
    return 'Unit_${t.replaceAll(RegExp(r'\s+'), '_')}';
  }
}
