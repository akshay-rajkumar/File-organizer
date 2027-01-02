import 'package:yaml/yaml.dart';

import '../models/smart_rename_models.dart';

class ClassificationRuleEntry {
  const ClassificationRuleEntry({
    required this.subtype,
    required this.domain,
    required this.typeLabel,
    required this.keywords,
    this.strongPhrases = const [],
    this.negativeKeywords = const [],
    this.baseWeight = 1.0,
    this.supportedExtensions = const [],
  });

  final DocumentSubtype subtype;
  final DocumentDomain domain;
  final String typeLabel;
  final Map<String, double> keywords;
  final List<String> strongPhrases;
  final List<String> negativeKeywords;
  final double baseWeight;
  final List<String> supportedExtensions;

  factory ClassificationRuleEntry.fromMap(Map<dynamic, dynamic> map) {
    final subtype = DocumentSubtype.fromString(map['subtype'] as String?);
    final domain = map['domain'] != null
        ? DocumentDomain.fromString(map['domain'] as String?)
        : subtype.domain;
    final rawKeywords = map['keywords'] as Map<dynamic, dynamic>? ?? const {};
    final keywords = <String, double>{};
    for (final entry in rawKeywords.entries) {
      keywords[entry.key.toString().toLowerCase()] =
          (entry.value as num).toDouble();
    }
    return ClassificationRuleEntry(
      subtype: subtype,
      domain: domain,
      typeLabel: (map['typeLabel'] as String?) ?? subtype.defaultLabel,
      keywords: keywords,
      strongPhrases: (map['strongPhrases'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().toLowerCase())
          .toList(),
      negativeKeywords: (map['negativeKeywords'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().toLowerCase())
          .toList(),
      baseWeight: (map['baseWeight'] as num?)?.toDouble() ?? 1.0,
      supportedExtensions:
          (map['supportedExtensions'] as List<dynamic>? ?? const [])
              .map((e) => e.toString().toLowerCase())
              .toList(),
    );
  }
}

class SmartRenameRuleCatalog {
  const SmartRenameRuleCatalog({
    required this.rules,
    required this.knownEntities,
    required this.subjectKeywords,
    required this.weakFilenamePatterns,
  });

  final List<ClassificationRuleEntry> rules;
  final List<String> knownEntities;
  final Map<String, String> subjectKeywords;
  final List<RegExp> weakFilenamePatterns;

  static final Set<String> supportedExtensions = {
    '.pdf',
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.txt',
    '.md',
    '.csv',
    '.json',
    '.log',
    '.yml',
    '.yaml',
  };

  static bool isSupportedExtension(String ext) {
    final normalized = ext.startsWith('.')
        ? ext.toLowerCase()
        : '.${ext.toLowerCase()}';
    return supportedExtensions.contains(normalized);
  }

  static SmartRenameRuleCatalog defaults() {
    return SmartRenameRuleCatalog(
      rules: _defaultRules,
      knownEntities: _defaultEntities,
      subjectKeywords: _defaultSubjectKeywords,
      weakFilenamePatterns: _defaultWeakPatterns,
    );
  }

  factory SmartRenameRuleCatalog.fromYaml(String yamlContent) {
    final parsed = loadYaml(yamlContent);
    if (parsed is! YamlMap) {
      return SmartRenameRuleCatalog.defaults();
    }
    final defaults = SmartRenameRuleCatalog.defaults();
    final rawRules = parsed['classification_rules'] as YamlList?;
    final mergedRules = <DocumentSubtype, ClassificationRuleEntry>{
      for (final r in defaults.rules) r.subtype: r,
    };
    if (rawRules != null) {
      for (final item in rawRules) {
        if (item is YamlMap) {
          final entry = ClassificationRuleEntry.fromMap(item);
          mergedRules[entry.subtype] = entry;
        }
      }
    }
    final extraEntities = (parsed['known_entities'] as YamlList? ?? const [])
        .map((e) => e.toString())
        .toList();
    final extraSubjects = <String, String>{...defaults.subjectKeywords};
    final rawSubjects = parsed['subject_keywords'];
    if (rawSubjects is YamlMap) {
      for (final e in rawSubjects.entries) {
        extraSubjects[e.key.toString().toLowerCase()] = e.value.toString();
      }
    }
    final extraWeak = <RegExp>[...defaults.weakFilenamePatterns];
    final rawWeak = parsed['weak_filename_patterns'] as YamlList?;
    if (rawWeak != null) {
      for (final pat in rawWeak) {
        extraWeak.add(RegExp(pat.toString(), caseSensitive: false));
      }
    }

    return SmartRenameRuleCatalog(
      rules: mergedRules.values.toList(),
      knownEntities: {...defaults.knownEntities, ...extraEntities}.toList(),
      subjectKeywords: extraSubjects,
      weakFilenamePatterns: extraWeak,
    );
  }

  static final List<RegExp> _defaultWeakPatterns = [
    RegExp(r'^(img|dsc|pxl|mvimg|vid|screenshot|screen_shot|scr|scan|doc|document|file|untitled|image|photo|whatsapp[\s_-]*image|wa[\s_-]*img|camscanner|new[\s_-]*doc|adobe[\s_-]*scan|captured)[_\s\-\.\(\)\d]*$', caseSensitive: false),
    RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false),
    RegExp(r'^[0-9a-f]{16,}$', caseSensitive: false),
    RegExp(r'^\d{6,}(?:[_\-\s\(\)]\d+)*$'),
    RegExp(r'^[a-z]{1,3}\d{5,}$', caseSensitive: false),
    RegExp(r'^.+?\(\d+\)$'),
  ];

  static const List<String> _defaultEntities = [
    'Amazon',
    'Flipkart',
    'Swiggy',
    'Zomato',
    'Uber',
    'Ola',
    'IndiGo',
    'Air India',
    'Vistara',
    'Emirates',
    'Delta',
    'United',
    'MakeMyTrip',
    'Booking',
    'Airbnb',
    'IRCTC',
    'Apple',
    'Google',
    'Microsoft',
    'GitHub',
    'Stripe',
    'PayPal',
    'HDFC',
    'ICICI',
    'SBI',
    'Axis Bank',
    'Kotak',
    'Chase',
    'Coursera',
    'Udemy',
    'NPTEL',
    'MIT',
    'Stanford',
    'Apollo',
    'Practo',
    'Airtel',
    'Jio',
    'Netflix',
    'Spotify',
    'Adobe',
  ];

  static const Map<String, String> _defaultSubjectKeywords = {
    'dbms': 'DBMS',
    'database management': 'DBMS',
    'operating system': 'Operating_Systems',
    'computer network': 'Computer_Networks',
    'data structure': 'Data_Structures',
    'algorithm': 'Algorithms',
    'machine learning': 'Machine_Learning',
    'artificial intelligence': 'AI',
    'software engineering': 'Software_Engineering',
    'calculus': 'Calculus',
    'linear algebra': 'Linear_Algebra',
    'physics': 'Physics',
    'chemistry': 'Chemistry',
    'biology': 'Biology',
    'economics': 'Economics',
    'accounting': 'Accounting',
    'microprocessor': 'Microprocessors',
    'flutter': 'Flutter',
    'kubernetes': 'Kubernetes',
    'docker': 'Docker',
    'android': 'Android',
  };

  static const List<ClassificationRuleEntry> _defaultRules = [
    // Finance
    ClassificationRuleEntry(
      subtype: DocumentSubtype.invoice,
      domain: DocumentDomain.finance,
      typeLabel: 'Invoice',
      strongPhrases: [
        'tax invoice',
        'invoice number',
        'invoice no',
        'bill to',
        'gstin',
        'amount due',
      ],
      keywords: {
        'invoice': 3.2,
        'gst': 2.0,
        'gstin': 2.5,
        'subtotal': 2.2,
        'bill to': 2.4,
        'due date': 2.2,
        'billing': 1.6,
        'hsn': 1.8,
        'total amount': 2.0,
      },
      negativeKeywords: ['boarding pass', 'marksheet'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.receipt,
      domain: DocumentDomain.finance,
      typeLabel: 'Receipt',
      strongPhrases: [
        'payment receipt',
        'order confirmed',
        'paid via',
        'transaction successful',
        'upi transaction',
      ],
      keywords: {
        'receipt': 3.0,
        'paid': 1.8,
        'payment': 1.8,
        'transaction': 2.0,
        'upi': 2.2,
        'order id': 2.2,
        'merchant': 1.8,
        'cashback': 1.5,
        'thank you for your order': 2.4,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.bankStatement,
      domain: DocumentDomain.finance,
      typeLabel: 'Bank_Statement',
      strongPhrases: [
        'account statement',
        'bank statement',
        'opening balance',
        'closing balance',
        'statement period',
      ],
      keywords: {
        'statement': 2.4,
        'opening balance': 2.8,
        'closing balance': 2.8,
        'debit': 1.8,
        'credit': 1.8,
        'ifsc': 2.2,
        'withdrawal': 1.8,
        'deposit': 1.8,
        'branch': 1.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.taxDocument,
      domain: DocumentDomain.finance,
      typeLabel: 'Tax_Document',
      strongPhrases: [
        'income tax',
        'form 16',
        'assessment year',
        'tax return',
        'w-2',
        '1099',
        'tds certificate',
      ],
      keywords: {
        'tax': 2.2,
        'income tax': 3.2,
        'assessment year': 2.8,
        'form 16': 3.2,
        'tds': 2.6,
        'itr': 2.6,
        'deduction': 1.8,
        'w-2': 2.8,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.salarySlip,
      domain: DocumentDomain.finance,
      typeLabel: 'Salary_Slip',
      strongPhrases: [
        'payslip',
        'pay slip',
        'salary slip',
        'net pay',
        'gross earnings',
        'basic pay',
      ],
      keywords: {
        'payslip': 3.4,
        'salary slip': 3.4,
        'net pay': 2.6,
        'gross salary': 2.6,
        'hra': 2.0,
        'provident fund': 2.2,
        'deductions': 1.6,
        'employee id': 1.8,
      },
    ),

    // Education
    ClassificationRuleEntry(
      subtype: DocumentSubtype.studyNotes,
      domain: DocumentDomain.education,
      typeLabel: 'Notes',
      strongPhrases: [
        'lecture notes',
        'study notes',
        'unit 1',
        'module 1',
        'chapter summary',
      ],
      keywords: {
        'notes': 2.4,
        'lecture': 1.8,
        'chapter': 1.8,
        'definition': 1.6,
        'theorem': 2.0,
        'normalization': 2.0,
        'summary': 1.5,
        'unit': 1.4,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.assignment,
      domain: DocumentDomain.education,
      typeLabel: 'Assignment',
      strongPhrases: [
        'assignment',
        'submission deadline',
        'lab manual',
        'homework',
        'problem set',
      ],
      keywords: {
        'assignment': 3.2,
        'homework': 2.8,
        'submission': 2.0,
        'problem set': 2.6,
        'lab report': 2.5,
        'due': 1.2,
        'roll no': 1.8,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.examPaper,
      domain: DocumentDomain.education,
      typeLabel: 'Exam_Paper',
      strongPhrases: [
        'question paper',
        'final examination',
        'midterm exam',
        'maximum marks',
        'answer any',
      ],
      keywords: {
        'exam': 2.6,
        'examination': 2.8,
        'question paper': 3.4,
        'maximum marks': 3.0,
        'semester': 2.0,
        'midterm': 2.8,
        'section a': 2.0,
        'time allowed': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.marksheet,
      domain: DocumentDomain.education,
      typeLabel: 'Marksheet',
      strongPhrases: [
        'grade card',
        'statement of marks',
        'marksheet',
        'cgpa',
        'academic transcript',
      ],
      keywords: {
        'marksheet': 3.4,
        'transcript': 2.6,
        'cgpa': 3.0,
        'sgpa': 3.0,
        'grade': 2.0,
        'credits': 1.8,
        'result': 1.6,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.timetable,
      domain: DocumentDomain.education,
      typeLabel: 'Timetable',
      strongPhrases: [
        'time table',
        'class schedule',
        'exam schedule',
        'timetable',
      ],
      keywords: {
        'timetable': 3.2,
        'time table': 3.2,
        'schedule': 2.0,
        'monday': 1.5,
        'tuesday': 1.5,
        'period': 1.6,
        'room no': 1.8,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.syllabus,
      domain: DocumentDomain.education,
      typeLabel: 'Syllabus',
      strongPhrases: [
        'course syllabus',
        'course outcomes',
        'textbooks',
        'course objectives',
      ],
      keywords: {
        'syllabus': 3.4,
        'curriculum': 2.6,
        'course outcomes': 2.8,
        'prerequisites': 2.0,
        'reference books': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.lectureSlides,
      domain: DocumentDomain.education,
      typeLabel: 'Slides',
      strongPhrases: ['lecture slides', 'presentation deck', 'agenda'],
      keywords: {
        'slides': 2.6,
        'overview': 1.4,
        'introduction': 1.3,
        'objectives': 1.6,
        'key takeaways': 2.0,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.certificate,
      domain: DocumentDomain.education,
      typeLabel: 'Certificate',
      strongPhrases: [
        'certificate of completion',
        'hereby certifies',
        'awarded to',
        'successfully completed',
      ],
      keywords: {
        'certificate': 3.2,
        'certifies': 2.8,
        'completion': 2.4,
        'awarded': 2.2,
        'achievement': 2.0,
        'credential': 2.2,
      },
    ),

    // Travel
    ClassificationRuleEntry(
      subtype: DocumentSubtype.boardingPass,
      domain: DocumentDomain.travel,
      typeLabel: 'Boarding_Pass',
      strongPhrases: [
        'boarding pass',
        'boarding time',
        'gate closes',
        'departure gate',
      ],
      keywords: {
        'boarding pass': 3.8,
        'boarding': 2.4,
        'gate': 2.0,
        'seat': 2.0,
        'pnr': 2.4,
        'terminal': 2.0,
        'flight': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.flightTicket,
      domain: DocumentDomain.travel,
      typeLabel: 'Ticket',
      strongPhrases: [
        'e-ticket',
        'flight confirmation',
        'booking reference',
        'pnr number',
        'train ticket',
      ],
      keywords: {
        'ticket': 2.6,
        'e-ticket': 3.2,
        'pnr': 2.8,
        'departure': 2.2,
        'arrival': 2.2,
        'passenger': 2.4,
        'airline': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.hotelBooking,
      domain: DocumentDomain.travel,
      typeLabel: 'Hotel_Booking',
      strongPhrases: [
        'hotel confirmation',
        'check-in',
        'check-out',
        'reservation confirmed',
      ],
      keywords: {
        'hotel': 2.6,
        'check-in': 2.6,
        'check-out': 2.6,
        'reservation': 2.4,
        'guest': 1.8,
        'nights': 2.0,
        'room': 1.6,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.itinerary,
      domain: DocumentDomain.travel,
      typeLabel: 'Itinerary',
      strongPhrases: ['travel itinerary', 'trip summary', 'day 1'],
      keywords: {
        'itinerary': 3.4,
        'trip': 1.8,
        'excursion': 2.0,
        'check in': 1.6,
      },
    ),

    // Professional
    ClassificationRuleEntry(
      subtype: DocumentSubtype.resume,
      domain: DocumentDomain.professional,
      typeLabel: 'Resume',
      strongPhrases: [
        'work experience',
        'curriculum vitae',
        'technical skills',
        'professional summary',
      ],
      keywords: {
        'resume': 3.0,
        'curriculum vitae': 3.4,
        'experience': 2.0,
        'education': 1.6,
        'skills': 1.8,
        'projects': 1.6,
        'linkedin': 1.8,
        'bachelor': 1.6,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.coverLetter,
      domain: DocumentDomain.professional,
      typeLabel: 'Cover_Letter',
      strongPhrases: ['dear hiring manager', 'cover letter', 'applying for'],
      keywords: {
        'cover letter': 3.4,
        'hiring manager': 2.8,
        'sincerely': 1.8,
        'application': 1.6,
        'position': 1.6,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.contract,
      domain: DocumentDomain.professional,
      typeLabel: 'Agreement',
      strongPhrases: [
        'service agreement',
        'non-disclosure agreement',
        'terms and conditions',
        'parties agree',
        'effective date',
      ],
      keywords: {
        'agreement': 2.8,
        'contract': 3.0,
        'nda': 2.8,
        'confidential': 1.8,
        'governing law': 2.4,
        'signature': 1.8,
        'whereas': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.offerLetter,
      domain: DocumentDomain.professional,
      typeLabel: 'Offer_Letter',
      strongPhrases: [
        'offer of employment',
        'offer letter',
        'compensation package',
        'joining date',
      ],
      keywords: {
        'offer letter': 3.4,
        'employment': 2.2,
        'joining date': 2.4,
        'annual ctc': 2.6,
        'probation': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.meetingNotes,
      domain: DocumentDomain.professional,
      typeLabel: 'Meeting_Notes',
      strongPhrases: [
        'minutes of meeting',
        'meeting notes',
        'action items',
        'attendees',
      ],
      keywords: {
        'minutes': 2.2,
        'action items': 2.8,
        'attendees': 2.4,
        'agenda': 2.0,
        'follow up': 1.8,
        'sprint': 1.8,
      },
    ),

    // Technology
    ClassificationRuleEntry(
      subtype: DocumentSubtype.codeSnippet,
      domain: DocumentDomain.technology,
      typeLabel: 'Code_Notes',
      strongPhrases: [
        'stack trace',
        'exception in thread',
        'import package:',
        'function ',
        'class ',
      ],
      keywords: {
        'exception': 2.0,
        'traceback': 2.6,
        'stacktrace': 2.6,
        'commit': 1.8,
        'endpoint': 2.0,
        'api': 1.8,
        'json': 1.8,
        'dart': 1.8,
        'kotlin': 1.8,
      },
      supportedExtensions: ['.log', '.json', '.yaml', '.yml', '.md', '.txt'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.architectureDiagram,
      domain: DocumentDomain.technology,
      typeLabel: 'Diagram',
      strongPhrases: [
        'architecture diagram',
        'system design',
        'data flow',
        'microservice',
      ],
      keywords: {
        'architecture': 2.8,
        'diagram': 2.6,
        'database': 1.8,
        'gateway': 2.0,
        'client': 1.4,
        'server': 1.4,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.logFile,
      domain: DocumentDomain.technology,
      typeLabel: 'Logs',
      strongPhrases: ['error:', 'warning:', 'debug:', 'info:'],
      keywords: {
        'error': 1.8,
        'fatal': 2.4,
        'warn': 1.8,
        'stdout': 2.0,
        'stderr': 2.0,
      },
      supportedExtensions: ['.log', '.txt'],
    ),

    // Personal
    ClassificationRuleEntry(
      subtype: DocumentSubtype.idDocument,
      domain: DocumentDomain.personal,
      typeLabel: 'ID_Document',
      strongPhrases: [
        'date of birth',
        'government of india',
        'driving licence',
        'driver license',
        'passport',
        'voter id',
      ],
      keywords: {
        'passport': 3.0,
        'aadhaar': 3.2,
        'pan card': 3.2,
        'driving licence': 3.2,
        'driver license': 3.2,
        'identity card': 2.8,
        'date of birth': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.medicalRecord,
      domain: DocumentDomain.personal,
      typeLabel: 'Lab_Report',
      strongPhrases: [
        'laboratory report',
        'pathology',
        'diagnostic centre',
        'reference range',
        'blood test',
      ],
      keywords: {
        'hemoglobin': 2.8,
        'pathology': 3.0,
        'diagnostic': 2.4,
        'lab report': 3.2,
        'specimen': 2.4,
        'reference range': 2.6,
        'patient': 2.0,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.prescription,
      domain: DocumentDomain.personal,
      typeLabel: 'Prescription',
      strongPhrases: ['rx', 'prescription', 'dosage', 'twice daily'],
      keywords: {
        'prescription': 3.4,
        'tablet': 2.0,
        'capsule': 2.0,
        'dosage': 2.6,
        'clinic': 1.8,
        'dr.': 1.8,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.warranty,
      domain: DocumentDomain.personal,
      typeLabel: 'Warranty',
      strongPhrases: ['warranty card', 'serial number', 'warranty period'],
      keywords: {
        'warranty': 3.2,
        'serial no': 2.4,
        'guarantee': 2.2,
        'coverage': 1.8,
      },
    ),
  ];
}
