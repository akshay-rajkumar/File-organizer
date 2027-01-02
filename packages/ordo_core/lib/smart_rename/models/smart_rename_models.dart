import 'dart:convert';

enum DocumentDomain {
  education('Education'),
  finance('Finance'),
  travel('Travel'),
  professional('Professional'),
  technology('Technology'),
  personal('Personal'),
  general('General');

  const DocumentDomain(this.label);
  final String label;

  static DocumentDomain fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw || v.label.toLowerCase() == raw?.toLowerCase()) {
        return v;
      }
    }
    return DocumentDomain.general;
  }
}

enum DocumentSubtype {
  invoice('Invoice', DocumentDomain.finance),
  receipt('Receipt', DocumentDomain.finance),
  bankStatement('Bank_Statement', DocumentDomain.finance),
  taxDocument('Tax_Document', DocumentDomain.finance),
  salarySlip('Salary_Slip', DocumentDomain.finance),
  studyNotes('Notes', DocumentDomain.education),
  assignment('Assignment', DocumentDomain.education),
  labManual('Lab_Manual', DocumentDomain.education),
  labRecord('Lab_Record', DocumentDomain.education),
  examPaper('Exam_Paper', DocumentDomain.education),
  previousYearPaper('Previous_Year_Paper', DocumentDomain.education),
  questionBank('Question_Bank', DocumentDomain.education),
  internalAssessment('Internal_Assessment', DocumentDomain.education),
  examHallTicket('Exam_Hall_Ticket', DocumentDomain.education),
  examRegistration('Exam_Registration', DocumentDomain.education),
  examApplication('Exam_Application', DocumentDomain.education),
  examTimetable('Exam_Timetable', DocumentDomain.education),
  examFeeReceipt('Exam_Fee_Receipt', DocumentDomain.education),
  examResult('Exam_Result', DocumentDomain.education),
  marksheet('Marksheet', DocumentDomain.education),
  timetable('Timetable', DocumentDomain.education),
  syllabus('Syllabus', DocumentDomain.education),
  lectureSlides('Lecture_Slides', DocumentDomain.education),
  certificate('Certificate', DocumentDomain.education),
  courseCertificate('Course_Certificate', DocumentDomain.education),
  internshipCertificate('Internship_Certificate', DocumentDomain.professional),
  boardingPass('Boarding_Pass', DocumentDomain.travel),
  flightTicket('Flight_Ticket', DocumentDomain.travel),
  trainTicket('Train_Ticket', DocumentDomain.travel),
  hotelBooking('Hotel_Booking', DocumentDomain.travel),
  itinerary('Itinerary', DocumentDomain.travel),
  mapLocation('Map_Location', DocumentDomain.travel),
  resume('Resume', DocumentDomain.professional),
  coverLetter('Cover_Letter', DocumentDomain.professional),
  contract('Contract', DocumentDomain.professional),
  offerLetter('Offer_Letter', DocumentDomain.professional),
  jobDescription('Job_Description', DocumentDomain.professional),
  meetingNotes('Meeting_Notes', DocumentDomain.professional),
  presentation('Presentation', DocumentDomain.professional),
  codeSnippet('Code_Snippet', DocumentDomain.technology),
  programmingError('Programming_Error', DocumentDomain.technology),
  architectureDiagram('Architecture_Diagram', DocumentDomain.technology),
  hackathonProblem('Hackathon_Problem', DocumentDomain.technology),
  logFile('Log', DocumentDomain.technology),
  configFile('Config', DocumentDomain.technology),
  idDocument('ID_Document', DocumentDomain.personal),
  medicalRecord('Medical_Report', DocumentDomain.personal),
  prescription('Prescription', DocumentDomain.personal),
  warranty('Warranty', DocumentDomain.personal),
  shoppingProduct('Product_Screenshot', DocumentDomain.general),
  eventAnnouncement('Event_Announcement', DocumentDomain.general),
  socialPost('Social_Post', DocumentDomain.general),
  browserArticle('Web_Article', DocumentDomain.general),
  appInterface('App_Screenshot', DocumentDomain.general),
  screenshot('Screenshot', DocumentDomain.general),
  scannedDocument('Scan', DocumentDomain.general),
  genericDocument('Document', DocumentDomain.general),
  unsupported('Unsupported', DocumentDomain.general);

  const DocumentSubtype(this.defaultLabel, this.domain);
  final String defaultLabel;
  final DocumentDomain domain;

  static DocumentSubtype fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return DocumentSubtype.genericDocument;
  }
}

enum ConfidenceLevel {
  high('Recommended'),
  medium('Needs Review'),
  low('Unsure');

  const ConfidenceLevel(this.label);
  final String label;

  static ConfidenceLevel fromScore(double score) {
    if (score >= 0.78) return ConfidenceLevel.high;
    if (score >= 0.50) return ConfidenceLevel.medium;
    return ConfidenceLevel.low;
  }

  static ConfidenceLevel fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw || v.label.toLowerCase() == raw?.toLowerCase()) {
        return v;
      }
    }
    return ConfidenceLevel.low;
  }
}

enum NamingStyle {
  descriptive('Descriptive', 'Acme Invoice Mar 2026'),
  cleanTitleCase('Clean Title Case', 'Acme Invoice 2026 03 14'),
  dateEntity('Date + Entity', '2026-03-14 Acme Invoice'),
  categoryEntityDate('Category + Entity + Date', 'Finance Acme Invoice 2026-03-14'),
  snakeCase('Snake Case', 'acme_invoice_2026_03_14'),
  customTemplate('Custom Template', '{entity}_{type}_{date}');

  const NamingStyle(this.label, this.example);
  final String label;
  final String example;

  static NamingStyle fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return NamingStyle.descriptive;
  }
}

enum DateFormatPreference {
  isoYyyyMmDd('YYYY-MM-DD'),
  yyyyMm('YYYY-MM'),
  ddMmYyyy('DD-MM-YYYY'),
  none('No Date');

  const DateFormatPreference(this.label);
  final String label;

  static DateFormatPreference fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return DateFormatPreference.isoYyyyMmDd;
  }
}

enum CapitalizationStyle {
  titleCase('Title Case'),
  sentenceCase('Sentence case'),
  lowerCase('lowercase'),
  upperCase('UPPERCASE');

  const CapitalizationStyle(this.label);
  final String label;

  static CapitalizationStyle fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return CapitalizationStyle.titleCase;
  }
}

enum SeparatorStyle {
  underscore('_', 'Underscore (_)'),
  hyphen('-', 'Hyphen (-)'),
  space(' ', 'Space ( )');

  const SeparatorStyle(this.char, this.label);
  final String char;
  final String label;

  static SeparatorStyle fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return SeparatorStyle.underscore;
  }
}

enum ExtractionSource {
  pdfEmbeddedText('PDF Text'),
  pdfPageOcr('PDF OCR'),
  imageOcr('Image OCR'),
  plainText('Text Content'),
  filenameOnly('Filename Only'),
  unsupported('Unsupported');

  const ExtractionSource(this.label);
  final String label;
}

class LayoutBlock {
  const LayoutBlock({
    required this.text,
    this.pageIndex = 0,
    this.left = 0.0,
    this.top = 0.0,
    this.right = 1.0,
    this.bottom = 1.0,
    this.height = 0.02,
    this.isHeaderRegion = false,
    this.isFooterRegion = false,
  });

  final String text;
  final int pageIndex;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double height;
  final bool isHeaderRegion;
  final bool isFooterRegion;

  double get centerY => (top + bottom) * 0.5;
  double get width => (right - left).clamp(0.0, 1.0);

  factory LayoutBlock.fromMap(Map<dynamic, dynamic> map) {
    return LayoutBlock(
      text: (map['text'] as String?) ?? '',
      pageIndex: (map['pageIndex'] as num?)?.toInt() ?? 0,
      left: (map['left'] as num?)?.toDouble() ?? 0.0,
      top: (map['top'] as num?)?.toDouble() ?? 0.0,
      right: (map['right'] as num?)?.toDouble() ?? 1.0,
      bottom: (map['bottom'] as num?)?.toDouble() ?? 1.0,
      height: (map['height'] as num?)?.toDouble() ?? 0.02,
      isHeaderRegion: (map['isHeaderRegion'] as bool?) ?? false,
      isFooterRegion: (map['isFooterRegion'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'text': text,
        'pageIndex': pageIndex,
        'left': left,
        'top': top,
        'right': right,
        'bottom': bottom,
        'height': height,
        'isHeaderRegion': isHeaderRegion,
        'isFooterRegion': isFooterRegion,
      };
}

class ExtractedContent {
  const ExtractedContent({
    required this.sourcePath,
    required this.fileName,
    required this.extension,
    required this.fileSizeBytes,
    required this.modifiedAt,
    required this.extractionSource,
    this.mimeType,
    this.rawText = '',
    this.titleLines = const [],
    this.headings = const [],
    this.ocrBlocks = const [],
    this.layoutBlocks = const [],
    this.secondaryTextBlocks = const [],
    this.metadataFields = const {},
    this.extractionStagesRun = const ['stage1'],
    this.processingMs = 0,
    this.pageCount = 0,
    this.isTruncated = false,
    this.isEncrypted = false,
    this.isUnsupported = false,
    this.warningMessage,
  });

  final String sourcePath;
  final String fileName;
  final String extension;
  final int fileSizeBytes;
  final DateTime modifiedAt;
  final ExtractionSource extractionSource;
  final String? mimeType;

  /// Held transiently in memory during classification; never persisted to logs or history.
  final String rawText;
  final List<String> titleLines;
  final List<String> headings;
  final List<String> ocrBlocks;
  final List<LayoutBlock> layoutBlocks;
  final List<String> secondaryTextBlocks;
  final Map<String, String> metadataFields;
  final List<String> extractionStagesRun;
  final int processingMs;
  final int pageCount;
  final bool isTruncated;
  final bool isEncrypted;
  final bool isUnsupported;
  final String? warningMessage;

  bool get hasUsableText =>
      rawText.trim().isNotEmpty || secondaryTextBlocks.isNotEmpty;
}

class SmartRenameClassification {
  const SmartRenameClassification({
    required this.domain,
    required this.subtype,
    required this.categoryLabel,
    required this.documentTypeLabel,
    this.entity,
    this.subjectOrTopic,
    this.documentDate,
    this.dateSourceLabel,
    this.matchedKeywords = const [],
    this.structuredFields = const {},
    this.score = 0.0,
    required this.confidenceScore,
    required this.confidenceLevel,
    required this.reason,
    this.redactedSensitiveTags = const [],
  });

  final DocumentDomain domain;
  final DocumentSubtype subtype;
  final String categoryLabel;
  final String documentTypeLabel;
  final String? entity;
  final String? subjectOrTopic;
  final DateTime? documentDate;
  final String? dateSourceLabel;
  final List<String> matchedKeywords;
  final Map<String, String> structuredFields;
  final double score;
  final double confidenceScore;
  final ConfidenceLevel confidenceLevel;
  final String reason;
  final List<String> redactedSensitiveTags;
}

enum SuggestionVariant {
  recommended('Recommended'),
  short('Short'),
  detailed('Detailed'),
  descriptive('Descriptive'),
  dateBased('Date-based');

  const SuggestionVariant(this.label);
  final String label;
}

class SuggestionOption {
  const SuggestionOption({
    required this.variant,
    required this.baseName,
    required this.fullFileName,
    required this.reason,
  });

  final SuggestionVariant variant;
  final String baseName;
  final String fullFileName;
  final String reason;
}

class SmartRenameSuggestion {
  const SmartRenameSuggestion({
    required this.sourcePath,
    required this.originalFileName,
    required this.extension,
    required this.fileSizeBytes,
    required this.modifiedAt,
    required this.extractionSource,
    required this.classification,
    required this.confidenceScore,
    required this.confidenceLevel,
    required this.confidenceReason,
    required this.recommendedBaseName,
    required this.recommendedFileName,
    required this.alternatives,
    this.extractedSummaryKeywords = const [],
    this.hasLowConfidenceFallback = false,
    this.isSupported = true,
    this.unsupportedReason,
    this.redactedSensitiveTags = const [],
  });

  final String sourcePath;
  final String originalFileName;
  final String extension;
  final int fileSizeBytes;
  final DateTime modifiedAt;
  final ExtractionSource extractionSource;
  final SmartRenameClassification classification;
  final double confidenceScore;
  final ConfidenceLevel confidenceLevel;
  final String confidenceReason;
  final String recommendedBaseName;
  final String recommendedFileName;
  final List<SuggestionOption> alternatives;
  final List<String> extractedSummaryKeywords;
  final bool hasLowConfidenceFallback;
  final bool isSupported;
  final String? unsupportedReason;
  final List<String> redactedSensitiveTags;

  String get cacheSignature =>
      '$sourcePath|${modifiedAt.millisecondsSinceEpoch}|$fileSizeBytes';

  SmartRenameSuggestion copyWithResolvedName({
    required String resolvedBaseName,
    required String resolvedFileName,
  }) {
    return SmartRenameSuggestion(
      sourcePath: sourcePath,
      originalFileName: originalFileName,
      extension: extension,
      fileSizeBytes: fileSizeBytes,
      modifiedAt: modifiedAt,
      extractionSource: extractionSource,
      classification: classification,
      confidenceScore: confidenceScore,
      confidenceLevel: confidenceLevel,
      confidenceReason: confidenceReason,
      recommendedBaseName: resolvedBaseName,
      recommendedFileName: resolvedFileName,
      alternatives: alternatives,
      extractedSummaryKeywords: extractedSummaryKeywords,
      hasLowConfidenceFallback: hasLowConfidenceFallback,
      isSupported: isSupported,
      unsupportedReason: unsupportedReason,
      redactedSensitiveTags: redactedSensitiveTags,
    );
  }
}

class RenamePreferences {
  const RenamePreferences({
    this.namingStyle = NamingStyle.descriptive,
    this.dateFormat = DateFormatPreference.isoYyyyMmDd,
    this.capitalization = CapitalizationStyle.titleCase,
    this.separator = SeparatorStyle.underscore,
    this.maxLength = 48,
    this.includeCategory = false,
    this.preserveExtension = true,
    this.customTemplate = '{entity}_{type}_{date}',
  });

  final NamingStyle namingStyle;
  final DateFormatPreference dateFormat;
  final CapitalizationStyle capitalization;
  final SeparatorStyle separator;
  final int maxLength;
  final bool includeCategory;
  final bool preserveExtension;
  final String customTemplate;

  RenamePreferences copyWith({
    NamingStyle? namingStyle,
    DateFormatPreference? dateFormat,
    CapitalizationStyle? capitalization,
    SeparatorStyle? separator,
    int? maxLength,
    bool? includeCategory,
    String? customTemplate,
  }) {
    return RenamePreferences(
      namingStyle: namingStyle ?? this.namingStyle,
      dateFormat: dateFormat ?? this.dateFormat,
      capitalization: capitalization ?? this.capitalization,
      separator: separator ?? this.separator,
      maxLength: (maxLength ?? this.maxLength).clamp(16, 120),
      includeCategory: includeCategory ?? this.includeCategory,
      preserveExtension: true,
      customTemplate: customTemplate ?? this.customTemplate,
    );
  }

  Map<String, dynamic> toJson() => {
        'namingStyle': namingStyle.name,
        'dateFormat': dateFormat.name,
        'capitalization': capitalization.name,
        'separator': separator.name,
        'maxLength': maxLength,
        'includeCategory': includeCategory,
        'preserveExtension': true,
        'customTemplate': customTemplate,
      };

  factory RenamePreferences.fromJson(Map<String, dynamic> json) {
    return RenamePreferences(
      namingStyle: NamingStyle.fromString(json['namingStyle'] as String?),
      dateFormat: DateFormatPreference.fromString(json['dateFormat'] as String?),
      capitalization:
          CapitalizationStyle.fromString(json['capitalization'] as String?),
      separator: SeparatorStyle.fromString(json['separator'] as String?),
      maxLength: ((json['maxLength'] as num?)?.toInt() ?? 48).clamp(16, 120),
      includeCategory: json['includeCategory'] as bool? ?? false,
      preserveExtension: true,
      customTemplate:
          (json['customTemplate'] as String?)?.trim().isNotEmpty == true
              ? (json['customTemplate'] as String).trim()
              : '{entity}_{type}_{date}',
    );
  }

  String toJsonString() => jsonEncode(toJson());
}

enum RenameOperationStatus {
  pending,
  completed,
  failed,
  rolledBack,
  needsRecovery;

  static RenameOperationStatus fromString(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return RenameOperationStatus.pending;
  }
}

class SafeRenameRequest {
  const SafeRenameRequest({
    required this.sourcePath,
    required this.newFileName,
    this.sourceUri,
    this.expectedFileSizeBytes,
  });

  final String sourcePath;
  final String newFileName;
  final String? sourceUri;
  final int? expectedFileSizeBytes;
}

class SafeRenameOutcome {
  const SafeRenameOutcome({
    required this.success,
    required this.sourcePath,
    required this.oldFileName,
    required this.newFileName,
    this.newPath,
    this.sourceUri,
    this.newUri,
    this.mechanism = 'direct_fs',
    this.requiresUserConsent = false,
    this.errorCode,
    this.errorMessage,
    this.fileSizeBytes,
  });

  final bool success;
  final String sourcePath;
  final String oldFileName;
  final String newFileName;
  final String? newPath;
  final String? sourceUri;
  final String? newUri;
  final String mechanism;
  final bool requiresUserConsent;
  final String? errorCode;
  final String? errorMessage;
  final int? fileSizeBytes;
}

class RenameOperationRecord {
  const RenameOperationRecord({
    required this.operationId,
    required this.originalPath,
    required this.originalFileName,
    required this.targetPath,
    required this.targetFileName,
    required this.status,
    required this.createdAt,
    this.updatedAt,
    this.originalUri,
    this.targetUri,
    this.fileSizeBytes,
    this.confidenceLevel = ConfidenceLevel.medium,
    this.categoryLabel = 'General',
    this.errorMessage,
  });

  final String operationId;
  final String originalPath;
  final String originalFileName;
  final String targetPath;
  final String targetFileName;
  final RenameOperationStatus status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? originalUri;
  final String? targetUri;
  final int? fileSizeBytes;
  final ConfidenceLevel confidenceLevel;
  final String categoryLabel;
  final String? errorMessage;

  RenameOperationRecord copyWith({
    String? targetPath,
    String? targetFileName,
    RenameOperationStatus? status,
    DateTime? updatedAt,
    String? targetUri,
    String? errorMessage,
  }) {
    return RenameOperationRecord(
      operationId: operationId,
      originalPath: originalPath,
      originalFileName: originalFileName,
      targetPath: targetPath ?? this.targetPath,
      targetFileName: targetFileName ?? this.targetFileName,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      originalUri: originalUri,
      targetUri: targetUri ?? this.targetUri,
      fileSizeBytes: fileSizeBytes,
      confidenceLevel: confidenceLevel,
      categoryLabel: categoryLabel,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  /// Note: Intentionally never stores raw extracted text or raw PII.
  Map<String, dynamic> toJson() => {
        'operationId': operationId,
        'originalPath': originalPath,
        'originalFileName': originalFileName,
        'targetPath': targetPath,
        'targetFileName': targetFileName,
        'status': status.name,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt?.toUtc().toIso8601String(),
        'originalUri': originalUri,
        'targetUri': targetUri,
        'fileSizeBytes': fileSizeBytes,
        'confidenceLevel': confidenceLevel.name,
        'categoryLabel': categoryLabel,
        'errorMessage': errorMessage,
      };

  factory RenameOperationRecord.fromJson(Map<String, dynamic> json) {
    return RenameOperationRecord(
      operationId: json['operationId'] as String,
      originalPath: json['originalPath'] as String,
      originalFileName: json['originalFileName'] as String,
      targetPath: json['targetPath'] as String,
      targetFileName: json['targetFileName'] as String,
      status: RenameOperationStatus.fromString(json['status'] as String?),
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String).toUtc()
          : null,
      originalUri: json['originalUri'] as String?,
      targetUri: json['targetUri'] as String?,
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt(),
      confidenceLevel:
          ConfidenceLevel.fromString(json['confidenceLevel'] as String?),
      categoryLabel: (json['categoryLabel'] as String?) ?? 'General',
      errorMessage: json['errorMessage'] as String?,
    );
  }
}

class RenameBatchRecord {
  const RenameBatchRecord({
    required this.batchId,
    required this.executedAt,
    required this.targetDirectory,
    required this.operations,
    this.completedAt,
    this.undone = false,
    this.undoneAt,
    this.wasInterrupted = false,
  });

  final String batchId;
  final DateTime executedAt;
  final String targetDirectory;
  final List<RenameOperationRecord> operations;
  final DateTime? completedAt;
  final bool undone;
  final DateTime? undoneAt;
  final bool wasInterrupted;

  int get completedCount => operations
      .where((op) => op.status == RenameOperationStatus.completed)
      .length;

  int get failedCount =>
      operations.where((op) => op.status == RenameOperationStatus.failed).length;

  int get rolledBackCount => operations
      .where((op) => op.status == RenameOperationStatus.rolledBack)
      .length;

  int get pendingOrRecoveryCount => operations
      .where(
        (op) =>
            op.status == RenameOperationStatus.pending ||
            op.status == RenameOperationStatus.needsRecovery,
      )
      .length;

  bool get canUndo =>
      !undone &&
      operations.any((op) => op.status == RenameOperationStatus.completed);

  RenameBatchRecord copyWith({
    List<RenameOperationRecord>? operations,
    DateTime? completedAt,
    bool? undone,
    DateTime? undoneAt,
    bool? wasInterrupted,
  }) {
    return RenameBatchRecord(
      batchId: batchId,
      executedAt: executedAt,
      targetDirectory: targetDirectory,
      operations: operations ?? this.operations,
      completedAt: completedAt ?? this.completedAt,
      undone: undone ?? this.undone,
      undoneAt: undoneAt ?? this.undoneAt,
      wasInterrupted: wasInterrupted ?? this.wasInterrupted,
    );
  }

  Map<String, dynamic> toJson() => {
        'batchId': batchId,
        'executedAt': executedAt.toUtc().toIso8601String(),
        'targetDirectory': targetDirectory,
        'completedAt': completedAt?.toUtc().toIso8601String(),
        'undone': undone,
        'undoneAt': undoneAt?.toUtc().toIso8601String(),
        'wasInterrupted': wasInterrupted,
        'operations': operations.map((op) => op.toJson()).toList(),
      };

  factory RenameBatchRecord.fromJson(Map<String, dynamic> json) {
    final ops = (json['operations'] as List<dynamic>? ?? const [])
        .map((e) => RenameOperationRecord.fromJson(e as Map<String, dynamic>))
        .toList();
    return RenameBatchRecord(
      batchId: json['batchId'] as String,
      executedAt: DateTime.parse(json['executedAt'] as String).toUtc(),
      targetDirectory: json['targetDirectory'] as String,
      operations: ops,
      completedAt: json['completedAt'] != null
          ? DateTime.parse(json['completedAt'] as String).toUtc()
          : null,
      undone: json['undone'] as bool? ?? false,
      undoneAt: json['undoneAt'] != null
          ? DateTime.parse(json['undoneAt'] as String).toUtc()
          : null,
      wasInterrupted: json['wasInterrupted'] as bool? ?? false,
    );
  }
}

class DiscoveryCandidate {
  const DiscoveryCandidate({
    required this.path,
    required this.fileName,
    required this.extension,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.reason,
    this.isHighPriority = false,
  });

  final String path;
  final String fileName;
  final String extension;
  final int sizeBytes;
  final DateTime modifiedAt;
  final String reason;
  final bool isHighPriority;

  String get cacheSignature =>
      '$path|${modifiedAt.millisecondsSinceEpoch}|$sizeBytes';
}

class DiscoveryScanResult {
  const DiscoveryScanResult({
    required this.scannedDirectory,
    required this.candidates,
    required this.scannedFileCount,
    required this.scannedAt,
  });

  final String scannedDirectory;
  final List<DiscoveryCandidate> candidates;
  final int scannedFileCount;
  final DateTime scannedAt;

  bool get hasCandidates => candidates.isNotEmpty;
}
