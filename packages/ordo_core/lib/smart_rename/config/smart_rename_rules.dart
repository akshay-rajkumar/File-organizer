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
    RegExp(r'^(img|dsc|pxl|mvimg|vid|screenshot|screen_shot|scr|scan|doc|document|file|untitled|image|photo|picture|whatsapp[\s_-]*image|wa[\s_-]*img|fb_img|camscanner|new[\s_-]*doc|adobe[\s_-]*scan|captured)[_\s\-\.\(\)\d]*$', caseSensitive: false),
    RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false),
    RegExp(r'^[0-9a-f]{16,}$', caseSensitive: false),
    RegExp(r'^\d{6,}(?:[_\-\s\(\)]\d+)*$'),
    RegExp(r'^[a-z]{1,3}\d{5,}$', caseSensitive: false),
    RegExp(r'^[A-Z]{2,5}\d{2}[A-Z0-9]{6,}$'),
    RegExp(r'^.+?\(\d+\)$'),
  ];

  static const List<String> _defaultEntities = [
    'Amazon',
    'Flipkart',
    'Myntra',
    'Nykaa',
    'Meesho',
    'Swiggy',
    'Zomato',
    'Blinkit',
    'Zepto',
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
    'Google Pay',
    'GPay',
    'PhonePe',
    'Paytm',
    'Razorpay',
    'BHIM',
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
    'edX',
    'NPTEL',
    'SWAYAM',
    'MIT',
    'Stanford',
    'IIT Madras',
    'Anna University',
    'VTU',
    'Kaggle',
    'LeetCode',
    'HackerRank',
    'Zoho',
    'Infosys',
    'TCS',
    'Wipro',
    'Accenture',
    'AWS',
    'Sony',
    'Samsung',
    'OnePlus',
    'Anker',
    'Logitech',
    'Apollo',
    'Practo',
    'Airtel',
    'Jio',
    'Netflix',
    'Spotify',
    'Adobe',
  ];

  static const Map<String, String> _defaultSubjectKeywords = {
    'cloud computing': 'Cloud_Computing',
    'c++': 'C++',
    'c#': 'C#',
    'dbms': 'DBMS',
    'database management': 'DBMS',
    'operating system': 'Operating_Systems',
    'computer network': 'Computer_Networks',
    'data structure': 'Data_Structures',
    'algorithm': 'Algorithms',
    'compiler design': 'Compiler_Design',
    'computer architecture': 'Computer_Architecture',
    'theory of computation': 'Theory_of_Computation',
    'cryptography': 'Cryptography',
    'machine learning': 'Machine_Learning',
    'deep learning': 'Deep_Learning',
    'natural language processing': 'NLP',
    'artificial intelligence': 'AI',
    'software engineering': 'Software_Engineering',
    'web development': 'Web_Development',
    'cyber security': 'Cyber_Security',
    'object oriented programming': 'OOP',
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
    'python': 'Python',
    'typescript': 'TypeScript',
    'javascript': 'JavaScript',
    'sql': 'SQL',
    'capture the flag': 'CTF',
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
        'paid successfully',
        'money sent',
      ],
      keywords: {
        'receipt': 3.0,
        'paid': 1.8,
        'payment': 1.8,
        'transaction': 2.0,
        'upi': 2.4,
        'utr': 2.2,
        'order id': 2.2,
        'merchant': 1.8,
        'cashback': 1.5,
        'thank you for your order': 2.4,
      },
      negativeKeywords: ['exam fee', 'examination fee', 'hall ticket'],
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
        'placement preparation',
        'cheat sheet',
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
        'placement': 3.2,
        'preparation guide': 2.8,
        'cheat sheet': 3.0,
        'interview questions': 2.4,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.assignment,
      domain: DocumentDomain.education,
      typeLabel: 'Assignment',
      strongPhrases: [
        'assignment',
        'submission deadline',
        'homework',
        'problem set',
      ],
      keywords: {
        'assignment': 3.2,
        'homework': 2.8,
        'submission': 2.0,
        'problem set': 2.6,
        'due': 1.2,
        'roll no': 1.8,
      },
      negativeKeywords: ['lab manual', 'experiment no', 'certificate of completion'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.labManual,
      domain: DocumentDomain.education,
      typeLabel: 'Lab_Manual',
      strongPhrases: [
        'lab manual',
        'laboratory manual',
        'list of experiments',
        'aim & algorithm',
      ],
      keywords: {
        'lab manual': 3.8,
        'laboratory manual': 3.8,
        'experiment': 2.0,
        'apparatus': 2.0,
        'viva questions': 2.2,
        'procedure': 1.6,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.labRecord,
      domain: DocumentDomain.education,
      typeLabel: 'Lab_Record',
      strongPhrases: [
        'lab record',
        'laboratory record',
        'record note',
        'experiment no',
        'practical record',
      ],
      keywords: {
        'lab record': 3.8,
        'practical record': 3.6,
        'observation': 2.0,
        'aim': 1.6,
        'output': 1.6,
        'experiment': 2.0,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.examHallTicket,
      domain: DocumentDomain.education,
      typeLabel: 'Exam_Hall_Ticket',
      strongPhrases: [
        'hall ticket',
        'admit card',
        'examination center',
        'examination centre',
        'exam centre',
        'reporting time',
        'gate closure',
      ],
      keywords: {
        'hall ticket': 4.2,
        'admit card': 4.0,
        'exam centre': 3.0,
        'test centre': 2.8,
        'examination center': 3.0,
        'reporting time': 2.6,
        'seat number': 2.4,
        'roll number': 2.0,
        'shift': 1.6,
        'forenoon': 2.0,
        'afternoon': 2.0,
      },
      negativeKeywords: ['certificate of completion', 'question paper', 'answer any', 'exam timetable'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.examRegistration,
      domain: DocumentDomain.education,
      typeLabel: 'Exam_Registration',
      strongPhrases: [
        'exam registration',
        'course registration',
        'registration form',
        'registration details',
        'registered courses',
        'registration confirmation',
        'application status',
      ],
      keywords: {
        'registration': 3.4,
        'registered': 2.6,
        'exam registration': 4.0,
        'enrollment': 2.2,
        'application id': 2.2,
        'confirmation': 1.8,
      },
      negativeKeywords: ['hall ticket', 'admit card', 'certificate of completion', 'question paper', 'fee receipt'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.examApplication,
      domain: DocumentDomain.education,
      typeLabel: 'Exam_Application',
      strongPhrases: [
        'exam application',
        'examination application',
        'application form',
        'arrear exam form',
      ],
      keywords: {
        'exam application': 3.8,
        'application form': 3.2,
        'applicant': 2.2,
        'applying for': 2.0,
        'declaration': 1.6,
      },
      negativeKeywords: ['hall ticket', 'admit card', 'certificate of completion'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.examFeeReceipt,
      domain: DocumentDomain.education,
      typeLabel: 'Exam_Fee_Receipt',
      strongPhrases: [
        'exam fee receipt',
        'examination fee receipt',
        'fee payment receipt',
        'semester fee receipt',
        'tuition fee receipt',
      ],
      keywords: {
        'exam fee': 3.6,
        'examination fee': 3.6,
        'fee receipt': 3.6,
        'challan': 2.6,
        'paid': 1.6,
        'transaction': 1.6,
      },
      negativeKeywords: ['hall ticket', 'admit card', 'question paper'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.examTimetable,
      domain: DocumentDomain.education,
      typeLabel: 'Exam_Timetable',
      strongPhrases: [
        'exam timetable',
        'examination timetable',
        'exam schedule',
        'examination schedule',
        'date sheet',
        'controller of examinations',
      ],
      keywords: {
        'exam timetable': 4.0,
        'examination timetable': 4.0,
        'date sheet': 3.6,
        'exam schedule': 3.6,
        'examination schedule': 3.6,
        'forenoon': 2.0,
        'afternoon': 2.0,
        'session': 1.6,
        'subject code': 2.4,
      },
      negativeKeywords: ['hall ticket', 'admit card', 'certificate of completion'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.internalAssessment,
      domain: DocumentDomain.education,
      typeLabel: 'Internal_Assessment',
      strongPhrases: [
        'internal assessment',
        'continuous internal evaluation',
        'cia test',
        'internal marks',
        'unit test',
      ],
      keywords: {
        'internal assessment': 3.8,
        'cia': 2.6,
        'unit test': 3.0,
        'internal marks': 3.2,
        'max marks': 2.0,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.questionBank,
      domain: DocumentDomain.education,
      typeLabel: 'Question_Bank',
      strongPhrases: [
        'question bank',
        'important questions',
        'two mark questions',
        'part a',
        'part b',
      ],
      keywords: {
        'question bank': 4.0,
        'important questions': 3.4,
        '2 marks': 2.4,
        '16 marks': 2.6,
        'bank': 1.4,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.previousYearPaper,
      domain: DocumentDomain.education,
      typeLabel: 'Previous_Year_Question_Paper',
      strongPhrases: [
        'previous year question',
        'past question paper',
        'model question paper',
        'university question paper',
      ],
      keywords: {
        'previous year': 3.8,
        'past paper': 3.4,
        'model paper': 3.2,
        'question paper': 3.0,
        'regulation': 2.0,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.internshipCertificate,
      domain: DocumentDomain.professional,
      typeLabel: 'Internship_Certificate',
      strongPhrases: [
        'internship certificate',
        'internship completion certificate',
        'certificate of internship',
        'completed internship',
        'summer internship',
      ],
      keywords: {
        'internship': 4.2,
        'intern': 2.6,
        'certificate': 2.8,
        'stipend': 1.8,
        'duration': 1.6,
      },
      negativeKeywords: ['offer letter', 'job description'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.examResult,
      domain: DocumentDomain.education,
      typeLabel: 'Exam_Result',
      strongPhrases: [
        'exam result',
        'score card',
        'consolidated score',
        'proctored exam score',
        'assignment score',
        'final score',
      ],
      keywords: {
        'result': 2.8,
        'score': 2.6,
        'percentile': 2.4,
        'marks obtained': 2.8,
        'exam score': 3.2,
        'proctored': 2.2,
        'passed': 1.8,
      },
      negativeKeywords: [
        'hall ticket',
        'admit card',
        'registration form',
        'question paper',
        'internship',
      ],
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
        'question paper': 3.8,
        'maximum marks': 3.2,
        'answer any': 3.0,
        'midterm': 2.8,
        'section a': 2.2,
        'time allowed': 2.4,
        'examination': 2.0,
        'exam': 1.4,
        'semester': 1.6,
      },
      negativeKeywords: [
        'hall ticket',
        'admit card',
        'registration',
        'registered',
        'certificate of completion',
        'successfully completed',
        'score card',
        'exam result',
        'previous year',
        'past paper',
      ],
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
        'class timetable',
        'class schedule',
      ],
      keywords: {
        'timetable': 3.2,
        'time table': 3.2,
        'schedule': 1.8,
        'monday': 1.5,
        'tuesday': 1.5,
        'period': 1.8,
        'room no': 1.8,
      },
      negativeKeywords: [
        'examination timetable',
        'exam timetable',
        'exam schedule',
        'examination schedule',
        'controller of examinations',
        'date sheet',
      ],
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
      subtype: DocumentSubtype.courseCertificate,
      domain: DocumentDomain.education,
      typeLabel: 'Course_Certificate',
      strongPhrases: [
        'certificate of completion',
        'online certification',
        'hereby certifies',
        'successfully completed the course',
        'successfully completed',
        'awarded this certificate',
      ],
      keywords: {
        'certificate': 3.4,
        'certification': 3.4,
        'certifies': 2.8,
        'completed': 2.2,
        'completion': 2.6,
        'elite': 2.2,
        'credits': 1.8,
        'roll no': 1.4,
        'awarded': 2.2,
      },
      negativeKeywords: [
        'hall ticket',
        'admit card',
        'registration form',
        'question paper',
        'internship',
      ],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.certificate,
      domain: DocumentDomain.education,
      typeLabel: 'Certificate',
      strongPhrases: [
        'certificate of achievement',
        'certificate of appreciation',
        'credential id',
      ],
      keywords: {
        'achievement': 2.2,
        'appreciation': 2.4,
        'credential': 2.4,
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
      typeLabel: 'Flight_Ticket',
      strongPhrases: [
        'e-ticket',
        'flight confirmation',
        'booking reference',
        'flight ticket',
      ],
      keywords: {
        'ticket': 2.4,
        'e-ticket': 3.2,
        'pnr': 2.6,
        'departure': 2.2,
        'arrival': 2.2,
        'passenger': 2.4,
        'airline': 2.6,
        'flight': 2.6,
      },
      negativeKeywords: ['train no', 'coach', 'berth', 'irctc'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.trainTicket,
      domain: DocumentDomain.travel,
      typeLabel: 'Train_Ticket',
      strongPhrases: [
        'electronic reservation slip',
        'irctc',
        'train ticket',
        'train no',
      ],
      keywords: {
        'irctc': 3.6,
        'train': 2.8,
        'coach': 2.6,
        'berth': 2.6,
        'pnr': 2.6,
        'boarding station': 2.6,
        'tatkal': 2.6,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.mapLocation,
      domain: DocumentDomain.travel,
      typeLabel: 'Map_Route',
      strongPhrases: [
        'directions to',
        'google maps',
        'fastest route',
        'start navigation',
      ],
      keywords: {
        'directions': 3.0,
        'min drive': 2.8,
        'km': 1.6,
        'eta': 2.4,
        'route': 2.4,
        'nearby': 2.0,
        'traffic': 2.0,
      },
      supportedExtensions: ['.png', '.jpg', '.jpeg', '.webp'],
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
      typeLabel: 'Architecture_Diagram',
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

    ClassificationRuleEntry(
      subtype: DocumentSubtype.jobDescription,
      domain: DocumentDomain.professional,
      typeLabel: 'Job_Description',
      strongPhrases: [
        'job description',
        'we are hiring',
        'roles and responsibilities',
        'required qualifications',
        'apply now',
      ],
      keywords: {
        'hiring': 2.8,
        'job': 2.2,
        'responsibilities': 2.6,
        'qualifications': 2.4,
        'ctc': 2.2,
        'full-time': 2.2,
        'opening': 1.8,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.hackathonProblem,
      domain: DocumentDomain.technology,
      typeLabel: 'Hackathon_Problem_Statement',
      strongPhrases: [
        'problem statement',
        'hackathon',
        'challenge track',
        'judging criteria',
        'submission guidelines',
      ],
      keywords: {
        'hackathon': 3.6,
        'problem statement': 3.4,
        'track': 1.8,
        'prototype': 2.2,
        'prize pool': 2.4,
        'team size': 2.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.shoppingProduct,
      domain: DocumentDomain.general,
      typeLabel: 'Product_Page',
      strongPhrases: [
        'add to cart',
        'buy now',
        'free delivery',
        'emi starts',
        'in stock',
      ],
      keywords: {
        'add to cart': 3.6,
        'buy now': 3.4,
        'mrp': 2.4,
        'wishlist': 2.4,
        'reviews': 1.8,
        'rating': 1.8,
        'specifications': 2.0,
      },
      negativeKeywords: ['order confirmed', 'paid via', 'tax invoice', 'upi transaction'],
      supportedExtensions: ['.png', '.jpg', '.jpeg', '.webp'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.programmingError,
      domain: DocumentDomain.technology,
      typeLabel: 'Error_Log',
      strongPhrases: [
        'gradle build failed',
        'nullpointerexception',
        'exception in thread',
        'fatal exception',
        'compilation failed',
        'syntaxerror',
        'typeerror',
      ],
      keywords: {
        'exception': 2.8,
        'traceback': 3.0,
        'stacktrace': 3.0,
        'error': 2.2,
        'failed': 2.0,
        'caused by': 2.6,
        'exit code': 2.6,
        'line': 1.2,
      },
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.eventAnnouncement,
      domain: DocumentDomain.general,
      typeLabel: 'Event_Poster',
      strongPhrases: [
        'register now',
        'save the date',
        'keynote speaker',
        'guest lecture',
        'tech summit',
      ],
      keywords: {
        'workshop': 2.8,
        'webinar': 3.0,
        'conference': 2.8,
        'devfest': 3.4,
        'symposium': 3.2,
        'venue': 2.2,
        'rsvp': 2.6,
        'speakers': 2.2,
      },
      negativeKeywords: ['hall ticket', 'admit card', 'job description'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.socialPost,
      domain: DocumentDomain.general,
      typeLabel: 'Social_Post',
      strongPhrases: [
        'reposted by',
        'likes comments shares',
        'view replies',
      ],
      keywords: {
        'reposted': 2.8,
        'retweet': 3.0,
        'instagram': 3.0,
        'followers': 2.4,
        'following': 2.0,
        'likes': 2.2,
        'comments': 1.8,
      },
      supportedExtensions: ['.png', '.jpg', '.jpeg', '.webp'],
    ),
    ClassificationRuleEntry(
      subtype: DocumentSubtype.browserArticle,
      domain: DocumentDomain.general,
      typeLabel: 'Article',
      strongPhrases: [
        'min read',
        'table of contents',
        'published on',
        'subscribe to newsletter',
        'reading list',
      ],
      keywords: {
        'min read': 3.4,
        'article': 2.6,
        'tutorial': 2.6,
        'guide': 2.2,
        'documentation': 2.4,
        'blog': 2.4,
        'medium': 2.2,
        'geeksforgeeks': 2.6,
        'cheatsheet': 2.6,
        'author': 1.8,
        'bookmark': 1.6,
      },
      negativeKeywords: ['add to cart', 'paid via', 'hall ticket', 'admit card'],
      supportedExtensions: ['.png', '.jpg', '.jpeg', '.webp'],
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
