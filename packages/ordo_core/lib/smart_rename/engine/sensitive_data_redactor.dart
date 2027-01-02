class RedactionResult {
  const RedactionResult({
    required this.sanitizedText,
    required this.redactedTags,
  });

  final String sanitizedText;
  final List<String> redactedTags;

  bool get hadSensitiveContent => redactedTags.isNotEmpty;
}

/// Strips sensitive PII, credentials, payment numbers, OTPs, medical identifiers,
/// and contact details before filename generation, logging, or persistence.
class SensitiveDataRedactor {
  const SensitiveDataRedactor();

  static final List<({String tag, RegExp pattern, String replacement})> _rules = [
    // OTP / verification codes
    (
      tag: 'otp',
      pattern: RegExp(
        r'\b(?:otp|one[\s\-]*time[\s\-]*password|verification[\s\-]*code|security[\s\-]*code|passcode|pin)\b[\s:is\-]*[0-9]{4,8}\b',
        caseSensitive: false,
      ),
      replacement: ' ',
    ),
    (
      tag: 'otp_prefix',
      pattern: RegExp(
        r'\b[0-9]{4,8}\s+(?:is your|is the)\s+(?:otp|verification code|security code)\b',
        caseSensitive: false,
      ),
      replacement: ' ',
    ),
    // Passwords / API keys / tokens
    (
      tag: 'credential',
      pattern: RegExp(
        r'\b(?:password|passwd|pwd|secret|api[_\-\s]*key|access[_\-\s]*token|bearer)\b[\s:=]+\S+',
        caseSensitive: false,
      ),
      replacement: ' ',
    ),
    (
      tag: 'api_key',
      pattern: RegExp(
        r'\b(?:sk-[A-Za-z0-9_\-]{16,}|AIza[0-9A-Za-z\-_]{20,}|ghp_[0-9A-Za-z]{20,}|xox[baprs]-[0-9A-Za-z\-]{10,})\b',
      ),
      replacement: ' ',
    ),
    // Personal name fields (candidate, student, passenger, customer, recipient, employee)
    (
      tag: 'personal_name',
      pattern: RegExp(
        r'(?:^\s*(?:name|passenger|guest|patient)\s*[:|\-]|\b(?:candidate\s*name|student\s*name|passenger\s*name|applicant\s*name|customer\s*name|employee\s*name|patient\s*name|beneficiary\s*name|cardholder\s*name|account\s*holder|learner\s*name|submitted\s*by|prepared\s*by|awarded\s+to|hereby\s+certifies\s+that|this\s+certificate\s+is\s+awarded\s+to|this\s+certifies\s+that|full\s*name)\b[\s|:\-]*)[A-Za-z][A-Za-z.\s]{1,42}(?=(?:\r?\n|\||$|successfully|age\b))',
        caseSensitive: false,
        multiLine: true,
      ),
      replacement: ' ',
    ),
    // Academic / application / hall-ticket / payment reference IDs
    (
      tag: 'academic_or_ref_id',
      pattern: RegExp(
        r'\b(?:roll\s*(?:no|num|number)|reg(?:istration)?\s*(?:no|num|number|id)|enrol?lment\s*(?:no|num|number)|application\s*(?:no|id|number)|candidate\s*id|hall\s*ticket\s*(?:no|number)|employee\s*id|emp\s*id|student\s*id|order\s*id|booking\s*(?:id|ref(?:erence)?)|pnr\s*(?:no|number)?|utr\s*(?:no|number)?|txn\s*(?:id|no)|transaction\s*(?:id|ref|no)|reference\s*(?:no|id)|prn|usn|seat\s*(?:no|number))\b[\s|:#\-]*[A-Za-z0-9\-\/]{4,28}',
        caseSensitive: false,
      ),
      replacement: ' ',
    ),
    // NPTEL / MOOC roll codes like NOC26CS44 or NOC26CS150S684702029
    (
      tag: 'nptel_roll_id',
      pattern: RegExp(r'\bNOC\d{2}[A-Z]{2,4}\d{2,}[A-Z0-9]*\b'),
      replacement: ' ',
    ),
    // Payment cards (13-19 digits optionally grouped by space or dash)
    (
      tag: 'card_number',
      pattern: RegExp(r'\b(?:\d[ -]*?){13,19}\b'),
      replacement: ' ',
    ),
    // Aadhaar (12 digits grouped 4-4-4 or continuous when preceded/standalone)
    (
      tag: 'aadhaar',
      pattern: RegExp(r'\b\d{4}[\s\-]\d{4}[\s\-]\d{4}\b'),
      replacement: ' ',
    ),
    // PAN card (5 letters, 4 digits, 1 letter)
    (
      tag: 'pan',
      pattern: RegExp(r'\b[A-Z]{5}[0-9]{4}[A-Z]\b'),
      replacement: ' ',
    ),
    // US SSN
    (
      tag: 'ssn',
      pattern: RegExp(r'\b\d{3}-\d{2}-\d{4}\b'),
      replacement: ' ',
    ),
    // Bank account / medical record / passport labeled numbers
    (
      tag: 'labeled_id',
      pattern: RegExp(
        r'\b(?:account\s*(?:no|num|number)|a/c\s*(?:no)?|card\s*(?:no|number)|cvv|cvc|mrn|patient\s*id|uhid|passport\s*(?:no|number)|aadhaar\s*(?:no|number)|ifsc|iban)\b[\s:#\-]*[A-Za-z0-9\-]{4,24}',
        caseSensitive: false,
      ),
      replacement: ' ',
    ),
    // Email addresses
    (
      tag: 'email',
      pattern: RegExp(r'\b[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}\b'),
      replacement: ' ',
    ),
    // Phone numbers (+91 / international / 10+ digit formats)
    (
      tag: 'phone',
      pattern: RegExp(r'(?<!\d)(?:\+?\d{1,3}[\s\-]?)?(?:\(?\d{3}\)?[\s\-]?\d{3}[\s\-]?\d{4}|\d{10})(?!\d)'),
      replacement: ' ',
    ),
    // Street / postal addresses (labeled)
    (
      tag: 'address',
      pattern: RegExp(
        r'\b(?:address|residence|ship to|deliver to)\s*:\s*[^\n]{8,90}',
        caseSensitive: false,
      ),
      replacement: ' ',
    ),
  ];

  RedactionResult redact(String input) {
    if (input.isEmpty) {
      return const RedactionResult(sanitizedText: '', redactedTags: []);
    }
    var current = input;
    final tags = <String>{};

    for (final rule in _rules) {
      if (rule.pattern.hasMatch(current)) {
        tags.add(rule.tag);
        current = current.replaceAll(rule.pattern, rule.replacement);
      }
    }

    current = current.replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
    return RedactionResult(
      sanitizedText: current,
      redactedTags: tags.toList()..sort(),
    );
  }

  /// Redacts any sensitive string before placing it in a filename suggestion or reason.
  String redactForFilename(String candidate) {
    final res = redact(candidate);
    // Also strip standalone 6-12 digit numeric IDs or mixed tracking IDs unless date-like.
    var cleaned = res.sanitizedText;
    cleaned = cleaned.replaceAll(
      RegExp(r'\b(?!19\d\d\b|20\d\d\b)\d{6,}\b'),
      ' ',
    );
    return cleaned.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  }

  /// Returns true if [candidate] looks like PII, a personal identifier, or an unsafe ID.
  bool containsSensitiveToken(String candidate) {
    final trimmed = candidate.trim();
    if (trimmed.isEmpty) return false;
    final res = redact(trimmed);
    if (res.hadSensitiveContent) return true;
    if (RegExp(r'\b(?!19\d\d\b|20\d\d\b)\d{6,}\b').hasMatch(trimmed)) {
      return true;
    }
    return false;
  }
}
