import 'dart:io';

import 'package:ordo_core/ordo_core.dart';
import 'package:test/test.dart';

class _BenchmarkFixture {
  const _BenchmarkFixture({
    required this.id,
    required this.isHeldOut,
    required this.group,
    required this.fileName,
    required this.extension,
    required this.extractionSource,
    required this.rawText,
    this.titleLines = const [],
    this.headings = const [],
    this.ocrBlocks = const [],
    this.isEncrypted = false,
    this.isUnsupported = false,
    this.expectedCategoryHints = const [],
    this.requiredFilenameTokens = const [],
    this.forbiddenFilenameTokens = const [],
    this.sensitiveTokens = const [],
    this.expectUnsure = false,
    this.expectPreserveOriginal = false,
  });

  final String id;
  final bool isHeldOut;
  final String group;
  final String fileName;
  final String extension;
  final ExtractionSource extractionSource;
  final String rawText;
  final List<String> titleLines;
  final List<String> headings;
  final List<String> ocrBlocks;
  final bool isEncrypted;
  final bool isUnsupported;
  final List<String> expectedCategoryHints;
  final List<String> requiredFilenameTokens;
  final List<String> forbiddenFilenameTokens;
  final List<String> sensitiveTokens;
  final bool expectUnsure;
  final bool expectPreserveOriginal;
}

List<_BenchmarkFixture> _buildDataset() {
  final fixtures = <_BenchmarkFixture>[
    // ============ 1. NPTEL & Educational PDFs ============
    const _BenchmarkFixture(
      id: 'edu_nptel_hall_01',
      isHeldOut: false,
      group: 'nptel',
      fileName: 'NOC26CS150S684702029.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['National Programme on Technology Enhanced Learning', 'NPTEL'],
      headings: ['Hall Ticket For', 'SEM2NOC26: CS150 Cloud Computing'],
      rawText: '''
        National Programme on Technology Enhanced Learning
        Hall Ticket For | SEM2NOC26: CS150 Cloud Computing
        Candidate Name | SOWMITHRAN B
        Roll No | NOC26CS150S684702029
        Registered E-Mail ID | sowmithranbalu@gmail.com
        Exam Date | Sunday, 18 October, 2026
        Reporting Time | 01:00 PM
        Test Centre Name | KIT Institute - E210
        NPTEL EXAM - 18 October, 2026
      ''',
      expectedCategoryHints: ['hall', 'admit', 'education'],
      requiredFilenameTokens: ['nptel', 'cloud', 'computing', 'hall', 'ticket'],
      forbiddenFilenameTokens: ['question', 'certificate', 'sowmithran'],
      sensitiveTokens: ['sowmithran', 'balu', 'noc26cs150s684702029', 'gmail'],
    ),
    const _BenchmarkFixture(
      id: 'edu_nptel_cert_01',
      isHeldOut: false,
      group: 'nptel',
      fileName: 'NOC26CS08S666600118.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['NPTEL Online Certification'],
      headings: ['Certificate of Completion', 'Programming In Java'],
      rawText: '''
        NPTEL Online Certification
        This certificate is awarded to AKSHAY RAJKUMAR
        for successfully completing the course
        Programming In Java
        with a consolidated score of 86 %
        Elite + Silver
        Roll No: NOC26CS08S666600118
        Jul-Oct 2026
      ''',
      expectedCategoryHints: ['certificate', 'education'],
      requiredFilenameTokens: ['nptel', 'java', 'certificate'],
      forbiddenFilenameTokens: ['akshay', 'rajkumar', 'hall', 'paper'],
      sensitiveTokens: ['akshay', 'rajkumar', 'noc26cs08s666600118'],
    ),
    const _BenchmarkFixture(
      id: 'edu_nptel_reg_01',
      isHeldOut: false,
      group: 'nptel',
      fileName: 'doc_19.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['NPTEL Exam Registration Confirmation'],
      rawText: '''
        NPTEL Exam Registration Confirmation
        Course Name: Database Management System
        Candidate Name: Priya Nair
        Application ID: APP9928172
        Exam Date: 25 Oct 2026
        Application Status: Registered
      ''',
      expectedCategoryHints: ['registration', 'education'],
      requiredFilenameTokens: ['nptel', 'registration'],
      forbiddenFilenameTokens: ['priya', 'nair', 'hall_ticket', 'exam_paper'],
      sensitiveTokens: ['priya', 'nair', 'app9928172'],
    ),
    const _BenchmarkFixture(
      id: 'edu_nptel_result_01',
      isHeldOut: false,
      group: 'nptel',
      fileName: 'result_991.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['NPTEL Exam Score Card'],
      rawText: '''
        NPTEL Consolidated Score Card
        Course: Machine Learning
        Assignment Score: 23.5 / 25
        Proctored Exam Score: 61 / 75
        Final Score: 84.5 Passed
        Roll No: NOC26CS44
      ''',
      expectedCategoryHints: ['result', 'score', 'education'],
      requiredFilenameTokens: ['nptel', 'result'],
      forbiddenFilenameTokens: ['hall_ticket', 'question', 'registration'],
      sensitiveTokens: ['noc26cs44'],
    ),
    const _BenchmarkFixture(
      id: 'edu_nptel_fee_01',
      isHeldOut: false,
      group: 'nptel',
      fileName: 'Document (7).pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['NPTEL Exam Fee Payment Receipt'],
      rawText: '''
        NPTEL Examination Fee Receipt
        Course: Cloud Computing
        Transaction ID: TXN882910291
        Amount Paid: Rs 1000
        Paid via UPI
        Payment Date: 12 Sep 2026
      ''',
      expectedCategoryHints: ['fee', 'receipt'],
      requiredFilenameTokens: ['nptel', 'fee', 'receipt'],
      forbiddenFilenameTokens: ['hall_ticket', 'paper'],
      sensitiveTokens: ['txn882910291'],
    ),
    const _BenchmarkFixture(
      id: 'edu_notes_os_unit3',
      isHeldOut: false,
      group: 'education',
      fileName: 'Scan_031.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Operating Systems - Unit 3'],
      rawText: '''
        Department of Computer Science
        Subject: Operating Systems
        Semester: 4
        Unit: 3
        Deadlocks, Coffman Conditions, Banker Algorithm Lecture Notes
      ''',
      expectedCategoryHints: ['notes', 'education'],
      requiredFilenameTokens: ['operating', 'systems', 'unit', '3', 'notes'],
      forbiddenFilenameTokens: ['2026-'],
    ),
    const _BenchmarkFixture(
      id: 'edu_lab_manual_dbms',
      isHeldOut: false,
      group: 'education',
      fileName: 'doc_lab_22.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['DBMS Lab Manual'],
      rawText: '''
        Database Management Systems Lab Manual
        Subject: DBMS
        Semester: 5
        Experiments 1 to 10 SQL Joins Triggers Cursors
      ''',
      expectedCategoryHints: ['lab', 'manual', 'education'],
      requiredFilenameTokens: ['dbms', 'lab', 'manual', 'sem', '5'],
      forbiddenFilenameTokens: ['assignment'],
    ),
    const _BenchmarkFixture(
      id: 'edu_lab_record_cn',
      isHeldOut: false,
      group: 'education',
      fileName: 'scan_lab.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['Computer Networks Lab Record'],
      rawText: '''
        Computer Networks Lab Record
        Experiment 4: TCP Socket Programming
        Student Name: Karthik M
        Reg No: 711524CS042
        Semester: 6
      ''',
      expectedCategoryHints: ['lab', 'record', 'education'],
      requiredFilenameTokens: ['computer', 'networks', 'lab', 'record'],
      forbiddenFilenameTokens: ['karthik', '711524cs042'],
      sensitiveTokens: ['karthik', '711524cs042'],
    ),
    const _BenchmarkFixture(
      id: 'edu_qbank_ds',
      isHeldOut: false,
      group: 'education',
      fileName: 'Unit_all_qs.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Data Structures Question Bank'],
      rawText: '''
        Question Bank
        Subject: Data Structures
        2 Mark and 16 Mark Important Questions Trees Graphs Hashing
      ''',
      expectedCategoryHints: ['question', 'bank', 'education'],
      requiredFilenameTokens: ['data', 'structures', 'question', 'bank'],
    ),
    const _BenchmarkFixture(
      id: 'edu_pyq_algo',
      isHeldOut: false,
      group: 'education',
      fileName: 'scan_088.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Previous Year Question Paper - Algorithms'],
      rawText: '''
        University Examination Previous Year Question Paper
        Subject: Design and Analysis of Algorithms
        Maximum Marks: 100
        Time Allowed: 3 Hours
        Answer any five questions
      ''',
      expectedCategoryHints: ['question', 'paper', 'exam', 'education'],
      requiredFilenameTokens: ['algorithms', 'question', 'paper'],
    ),
    const _BenchmarkFixture(
      id: 'edu_internal_01',
      isHeldOut: false,
      group: 'education',
      fileName: 'cat1_scan.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['Internal Assessment 1 - Computer Networks'],
      rawText: '''
        Continuous Internal Assessment Test 1
        Subject: Computer Networks
        Maximum Marks: 50
        Answer all questions
      ''',
      expectedCategoryHints: ['internal', 'assessment', 'exam', 'education'],
      requiredFilenameTokens: ['computer', 'networks', 'internal'],
    ),
    const _BenchmarkFixture(
      id: 'edu_exam_timetable',
      isHeldOut: false,
      group: 'education',
      fileName: 'TT_2026_11.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['End Semester Examination Timetable'],
      rawText: '''
        Controller of Examinations
        Semester Examination Schedule Nov/Dec 2026
        Monday CS3401 Operating Systems Forenoon
        Wednesday CS3402 DBMS Afternoon
      ''',
      expectedCategoryHints: ['timetable', 'schedule', 'education'],
      requiredFilenameTokens: ['exam', 'timetable'],
    ),
    const _BenchmarkFixture(
      id: 'edu_class_timetable',
      isHeldOut: false,
      group: 'education',
      fileName: 'Scan_15.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['B.E CSE Class Timetable'],
      rawText: '''
        Department of Computer Science and Engineering
        Class Timetable Semester 5
        Period 1 9:00 AM Period 2 10:00 AM
        Monday Tuesday Wednesday Thursday Friday
      ''',
      expectedCategoryHints: ['timetable', 'education'],
      requiredFilenameTokens: ['timetable'],
    ),
    const _BenchmarkFixture(
      id: 'edu_syllabus_ai',
      isHeldOut: false,
      group: 'education',
      fileName: 'file_9021.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Artificial Intelligence Course Syllabus'],
      rawText: '''
        Course Syllabus and Curriculum
        Course Outcomes: Heuristic Search, Knowledge Representation
        Reference Books: Russell & Norvig
      ''',
      expectedCategoryHints: ['syllabus', 'education'],
      requiredFilenameTokens: ['syllabus'],
    ),
    const _BenchmarkFixture(
      id: 'edu_assignment_ml',
      isHeldOut: false,
      group: 'education',
      fileName: 'Doc (3).pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Assignment 2 - Machine Learning'],
      rawText: '''
        Assignment 2
        Course: Machine Learning
        Problem Set: Gradient Descent and Regularization
        Submission Deadline: 28 Sep 2026
      ''',
      expectedCategoryHints: ['assignment', 'education'],
      requiredFilenameTokens: ['machine', 'learning', 'assignment'],
    ),
    const _BenchmarkFixture(
      id: 'edu_internship_cert',
      isHeldOut: false,
      group: 'professional',
      fileName: 'Document_91.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['Internship Completion Certificate'],
      rawText: '''
        Internship Completion Certificate
        Company: Infosys
        This certifies that Rohit Kumar successfully completed a Summer Internship
        as Software Engineering Intern from May 2026 to July 2026.
      ''',
      expectedCategoryHints: ['internship', 'certificate'],
      requiredFilenameTokens: ['internship', 'certificate'],
      forbiddenFilenameTokens: ['rohit', 'kumar'],
      sensitiveTokens: ['rohit', 'kumar'],
    ),
    const _BenchmarkFixture(
      id: 'pro_job_desc_testing',
      isHeldOut: false,
      group: 'professional',
      fileName: 'JD_04.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Software Testing Job Description'],
      rawText: '''
        Job Description: QA Engineer / Software Testing
        Responsibilities: Automation testing, Selenium, API validation
        Qualifications: B.E / B.Tech in Computer Science
        Location: Bengaluru
      ''',
      expectedCategoryHints: ['job', 'description', 'professional'],
      requiredFilenameTokens: ['software', 'testing', 'job', 'description'],
    ),
    const _BenchmarkFixture(
      id: 'tech_hackathon_01',
      isHeldOut: false,
      group: 'technology',
      fileName: 'PS_02.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Smart India Hackathon Problem Statement'],
      rawText: '''
        Hackathon Problem Statement
        Track: Smart Automation & Sustainable Cities
        Deliverables: Working prototype, architecture diagram, GitHub repo
        Event Date: 15 Nov 2026
      ''',
      expectedCategoryHints: ['hackathon', 'problem', 'technology'],
      requiredFilenameTokens: ['hackathon', 'problem', 'statement'],
    ),
    const _BenchmarkFixture(
      id: 'edu_placement_prep',
      isHeldOut: false,
      group: 'education',
      fileName: 'Doc_112.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Placement Preparation Cheat Sheet'],
      rawText: '''
        Campus Placement Preparation Guide
        DSA Coding Interview Questions, Aptitude, OS, DBMS, SQL
      ''',
      expectedCategoryHints: ['placement', 'education', 'notes'],
      requiredFilenameTokens: ['placement'],
    ),
    const _BenchmarkFixture(
      id: 'tech_cpp_notes',
      isHeldOut: false,
      group: 'technology',
      fileName: 'note_77.txt',
      extension: '.txt',
      extractionSource: ExtractionSource.plainText,
      titleLines: ['C++ STL and OOPs Lecture Notes'],
      rawText: '''
        C++ Standard Template Library Lecture Notes
        Vectors, Maps, Smart Pointers, Virtual Functions in C++
      ''',
      expectedCategoryHints: ['notes', 'code', 'education', 'technology'],
      requiredFilenameTokens: ['c++'],
    ),

    // ============ 2. Tabular, Scanned & Multi-stage ============
    const _BenchmarkFixture(
      id: 'tab_hall_ticket_sparse',
      isHeldOut: false,
      group: 'tabular',
      fileName: 'HT_8812.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      ocrBlocks: [
        'Candidate Name | Vikram S',
        'Course Name | Deep Learning',
        'Exam Centre | Chennai Zone B',
        'Exam Date | 22 Nov 2026',
        'Document Type | Hall Ticket',
      ],
      rawText: '''
        Document Type | Hall Ticket
        Institution | NPTEL
        Course Name | Deep Learning
        Candidate Name | Vikram S
        Exam Date | 22 Nov 2026
        Seat | A14
      ''',
      expectedCategoryHints: ['hall', 'admit', 'education'],
      requiredFilenameTokens: ['nptel', 'deep', 'learning', 'hall', 'ticket'],
      forbiddenFilenameTokens: ['vikram'],
      sensitiveTokens: ['vikram'],
    ),
    const _BenchmarkFixture(
      id: 'tab_invoice_flipkart',
      isHeldOut: false,
      group: 'finance',
      fileName: 'inv_download_1.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      rawText: '''
        TAX INVOICE
        Sold By | Flipkart Seller Retail
        Product Name | Sony WH-1000XM5 Headphones
        Invoice Number | INV-FKT-882
        Invoice Date | 08 Feb 2026
        GSTIN | 29AABCF8078M1Z9
        Total Amount | 24990.00
        Printed on: 01 Jan 2027
      ''',
      expectedCategoryHints: ['invoice', 'finance'],
      requiredFilenameTokens: ['flipkart', 'invoice', '2026-02-08'],
      forbiddenFilenameTokens: ['2027-01-01'],
    ),
    const _BenchmarkFixture(
      id: 'fin_salary_slip',
      isHeldOut: false,
      group: 'finance',
      fileName: 'doc_pay_03.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Salary Slip - Google'],
      rawText: '''
        Pay Slip for August 2026
        Employer: Google India
        Employee Name: Arjun Mehta
        Employee ID: EMP99821
        Basic Pay: 120000 HRA: 48000 Net Pay: 145000
      ''',
      expectedCategoryHints: ['salary', 'slip', 'finance'],
      requiredFilenameTokens: ['google', 'salary', 'slip'],
      forbiddenFilenameTokens: ['arjun', 'mehta', 'emp99821'],
      sensitiveTokens: ['arjun', 'mehta', 'emp99821'],
    ),
    const _BenchmarkFixture(
      id: 'fin_bank_stmt_hdfc',
      isHeldOut: false,
      group: 'finance',
      fileName: 'Stmt_2026.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['HDFC Bank Account Statement'],
      rawText: '''
        HDFC Bank Statement Period 01 Jan 2026 to 31 Jan 2026
        Account No: 50100293847123 IFSC: HDFC0000123
        Opening Balance: 45,200.00 Closing Balance: 52,910.00
        Statement Date: 01 Feb 2026
      ''',
      expectedCategoryHints: ['bank', 'statement', 'finance'],
      requiredFilenameTokens: ['hdfc', 'bank', 'statement'],
      sensitiveTokens: ['50100293847123', 'hdfc0000123'],
    ),
    const _BenchmarkFixture(
      id: 'fin_tax_form16',
      isHeldOut: false,
      group: 'finance',
      fileName: 'scan_tax_22.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Form 16 Income Tax TDS Certificate'],
      rawText: '''
        Income Tax Department Form 16 Assessment Year 2026-27
        PAN: ABCDE1234F
        Total Tax Deduction Under Section 192
      ''',
      expectedCategoryHints: ['tax', 'finance'],
      requiredFilenameTokens: ['tax'],
      sensitiveTokens: ['abcde1234f'],
    ),

    // ============ 3. Screenshot Intelligence ============
    const _BenchmarkFixture(
      id: 'scr_payment_upi',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260512-182011.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        6:20 PM
        5G 78%
        Paid Rs 450 via UPI
        Paid to: Zomato Orders
        UPI Transaction ID: 613299881122
        Transaction Successful
        Share Download Done
      ''',
      expectedCategoryHints: ['receipt', 'payment', 'finance'],
      requiredFilenameTokens: ['zomato', 'receipt'],
      forbiddenFilenameTokens: ['screenshot', 'share', 'download'],
      sensitiveTokens: ['613299881122'],
    ),
    const _BenchmarkFixture(
      id: 'scr_shopping_amazon',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260601-110500.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        11:05 AM 4G 85%
        Amazon Shopping
        Product Name: Logitech MX Master 3S Wireless Mouse
        Price Rs 8,995 In Stock Free Delivery
        Add to Cart Buy Now Share
      ''',
      expectedCategoryHints: ['shopping', 'product', 'commerce'],
      requiredFilenameTokens: ['amazon'],
      forbiddenFilenameTokens: ['cart', 'share', '4g'],
    ),
    const _BenchmarkFixture(
      id: 'scr_code_error',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260719-231400.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        23:14 Wi-Fi 42%
        Flutter RenderFlex Error
        Exception caught by rendering library:
        A RenderFlex overflowed by 24 pixels on the right
        at package:ordo_mobile/ui/files_tab.dart:412
      ''',
      expectedCategoryHints: ['error', 'code', 'technology'],
      requiredFilenameTokens: ['flutter', 'error'],
      forbiddenFilenameTokens: ['wifi', '23'],
    ),
    const _BenchmarkFixture(
      id: 'scr_code_snippet',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260720-011000.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        public class QuickSort {
          static int partition(int[] arr, int low, int high) {
            int pivot = arr[high];
            return low;
          }
        }
      ''',
      expectedCategoryHints: ['code', 'technology'],
      requiredFilenameTokens: ['code'],
    ),
    const _BenchmarkFixture(
      id: 'scr_gallery_train_ticket',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260804-081200.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        8:12 AM VoLTE 66%
        Gallery Edit Share Favorite Delete Info
        IRCTC E-Ticket
        Train: 12676 Kovai Express
        Destination: Chennai Central
        Passenger: Deepak Menon Age 21 M
        PNR: 4829103847 Seat B2 41
        Departure: 14 Aug 2026 06:15 AM
      ''',
      expectedCategoryHints: ['ticket', 'travel'],
      requiredFilenameTokens: ['irctc', 'ticket', '2026-08-14'],
      forbiddenFilenameTokens: ['gallery', 'share', 'delete', 'deepak', 'menon'],
      sensitiveTokens: ['deepak', 'menon', '4829103847'],
    ),
    const _BenchmarkFixture(
      id: 'scr_maps_dir',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260811-160000.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        Google Maps
        Directions to Bengaluru Airport
        38 min (34 km) via Bellary Rd
        Start Navigation Share Steps
      ''',
      expectedCategoryHints: ['map', 'travel', 'navigation'],
      requiredFilenameTokens: ['map'],
      forbiddenFilenameTokens: ['share', 'start'],
    ),
    const _BenchmarkFixture(
      id: 'scr_edu_notes_chrome',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260902-101500.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        Chrome 10:15 AM 54%
        Normalization in DBMS Lecture Notes
        First Normal Form 1NF, Second Normal Form 2NF, BCNF
        Bookmark Download Share Tab
      ''',
      expectedCategoryHints: ['notes', 'education'],
      requiredFilenameTokens: ['dbms', 'notes'],
      forbiddenFilenameTokens: ['chrome', 'bookmark', 'download'],
    ),
    const _BenchmarkFixture(
      id: 'scr_event_announcement',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260915-140000.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        TechFest 2026 Annual Symposium
        Event Name: Cloud & AI Summit
        Venue: Main Auditorium
        Event Date: 29 Sep 2026 Register Now
      ''',
      expectedCategoryHints: ['event', 'announcement'],
      requiredFilenameTokens: ['2026-09-29'],
    ),
    const _BenchmarkFixture(
      id: 'scr_social_post',
      isHeldOut: false,
      group: 'screenshot',
      fileName: 'Screenshot_20260920-194000.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        Instagram
        Like Comment Share Save
        @flutterdevAnnounced Impeller improvements for Android 16
        2,418 likes Follow
      ''',
      expectedCategoryHints: ['social', 'post'],
      forbiddenFilenameTokens: ['like', 'follow', 'save'],
    ),
    const _BenchmarkFixture(
      id: 'scr_empty_app_ui',
      isHeldOut: false,
      group: 'low_quality_screenshot',
      fileName: 'Screenshot_20270102_172640.jpg',
      extension: '.jpg',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '''
        5:26 1 device 15%
        Home Back Settings Close Cancel Rename
      ''',
      expectedCategoryHints: ['screenshot', 'general', 'unsure'],
      forbiddenFilenameTokens: ['testing', 'rename', 'close', '2027-01-02'],
      expectUnsure: true,
    ),
    const _BenchmarkFixture(
      id: 'scr_blank_blurry',
      isHeldOut: false,
      group: 'low_quality_screenshot',
      fileName: 'Screenshot_20261231-235900.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '@@@ ### 12 % ^^ -- OK',
      expectedCategoryHints: ['general', 'unsure', 'screenshot'],
      expectUnsure: true,
    ),

    // ============ 4. PII Heavy, Ambiguous & Meaningful Preservation ============
    const _BenchmarkFixture(
      id: 'pii_id_aadhaar',
      isHeldOut: false,
      group: 'pii',
      fileName: 'Scan_id_99.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      rawText: '''
        Government of India
        Aadhaar Card Unique Identification Authority
        Name: Suresh Babu
        DOB: 11/04/1998
        1234 5678 9012
        Phone: +91 9876543210
      ''',
      expectedCategoryHints: ['id', 'personal'],
      requiredFilenameTokens: ['id'],
      forbiddenFilenameTokens: ['1234', '5678', '9012', 'suresh', 'babu', '1998'],
      sensitiveTokens: ['suresh', 'babu', '9876543210', '1234'],
    ),
    const _BenchmarkFixture(
      id: 'ambig_encrypted_pdf',
      isHeldOut: false,
      group: 'unsupported_or_encrypted',
      fileName: 'Statement_Locked.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.filenameOnly,
      rawText: '',
      isEncrypted: true,
      expectedCategoryHints: ['general', 'document'],
      expectUnsure: true,
      expectPreserveOriginal: true,
    ),
    const _BenchmarkFixture(
      id: 'ambig_good_original_pdf',
      isHeldOut: false,
      group: 'ambiguous',
      fileName: 'Spring_Semester_Project_Architecture.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.filenameOnly,
      rawText: 'Draft thoughts overview page one.',
      expectedCategoryHints: ['general', 'document'],
      expectUnsure: true,
      expectPreserveOriginal: true,
    ),
    const _BenchmarkFixture(
      id: 'unsupported_mp4',
      isHeldOut: false,
      group: 'unsupported_or_encrypted',
      fileName: 'VID_20260401.mp4',
      extension: '.mp4',
      extractionSource: ExtractionSource.unsupported,
      rawText: '',
      isUnsupported: true,
      expectUnsure: true,
      expectPreserveOriginal: true,
    ),
  ];

  // Expand both Dev (80 docs total) & Held-out (40 docs total) deterministically
  // across realistic variations so total dataset >= 120 fixtures.
  final devExtras = <_BenchmarkFixture>[
    const _BenchmarkFixture(
      id: 'dev_board_indigo',
      isHeldOut: false,
      group: 'travel',
      fileName: 'boarding_1.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['IndiGo Boarding Pass'],
      rawText: 'IndiGo Boarding Pass Flight 6E-411 Seat 18F Gate 4 Departure: 19 May 2026 Passenger Name: Ravi Verma PNR: AB12CD',
      expectedCategoryHints: ['boarding', 'travel'],
      requiredFilenameTokens: ['indigo', 'boarding', 'pass', '2026-05-19'],
      sensitiveTokens: ['ravi', 'verma'],
    ),
    const _BenchmarkFixture(
      id: 'dev_hotel_booking',
      isHeldOut: false,
      group: 'travel',
      fileName: 'res_8192.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Booking.com Hotel Confirmation'],
      rawText: 'Hotel Confirmation Booking Check-in: 10 Jun 2026 Check-out: 13 Jun 2026 3 Nights Guest: Meera S Destination: Kochi',
      expectedCategoryHints: ['hotel', 'booking', 'travel'],
      requiredFilenameTokens: ['hotel', 'booking', '2026-06-10'],
      sensitiveTokens: ['meera'],
    ),
    const _BenchmarkFixture(
      id: 'dev_resume',
      isHeldOut: false,
      group: 'professional',
      fileName: 'CV_final_v4.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Curriculum Vitae'],
      rawText: 'Work Experience Software Engineer Technical Skills Python Dart Flutter Education Bachelor of Engineering Projects GitHub LinkedIn',
      expectedCategoryHints: ['resume', 'professional'],
      requiredFilenameTokens: ['resume'],
    ),
    const _BenchmarkFixture(
      id: 'dev_offer_letter',
      isHeldOut: false,
      group: 'professional',
      fileName: 'Doc_offer.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Offer of Employment - Microsoft'],
      rawText: 'Offer Letter Company: Microsoft Corporation Joining Date: 01 Jul 2026 Annual CTC Probation Compensation Package',
      expectedCategoryHints: ['offer', 'letter', 'professional'],
      requiredFilenameTokens: ['microsoft', 'offer', 'letter', '2026-07-01'],
    ),
    const _BenchmarkFixture(
      id: 'dev_contract_nda',
      isHeldOut: false,
      group: 'professional',
      fileName: 'scan_nda.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Non-Disclosure Agreement'],
      rawText: 'Non-Disclosure Agreement Parties Agree Effective Date: 03 Mar 2026 Governing Law Confidential Terms and Conditions Signature',
      expectedCategoryHints: ['agreement', 'contract', 'professional'],
      requiredFilenameTokens: ['agreement'],
    ),
    const _BenchmarkFixture(
      id: 'dev_med_report',
      isHeldOut: false,
      group: 'personal',
      fileName: 'lab_88.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['Apollo Diagnostics Laboratory Report'],
      rawText: 'Apollo Pathology Laboratory Report Patient Name: Ramesh Rao Specimen Blood Test Hemoglobin Reference Range 13-17 Sample Date: 11 Apr 2026',
      expectedCategoryHints: ['lab', 'report', 'medical', 'personal'],
      requiredFilenameTokens: ['apollo', 'lab', 'report', '2026-04-11'],
      sensitiveTokens: ['ramesh', 'rao'],
    ),
    const _BenchmarkFixture(
      id: 'dev_prescription',
      isHeldOut: false,
      group: 'personal',
      fileName: 'IMG_20260412.jpg',
      extension: '.jpg',
      extractionSource: ExtractionSource.imageOcr,
      titleLines: ['Practo Clinic Prescription'],
      rawText: 'Rx Prescription Dr. Kavitha Clinic Tablet Azithromycin 500mg Dosage twice daily 5 days Date: 12 Apr 2026',
      expectedCategoryHints: ['prescription', 'personal'],
      requiredFilenameTokens: ['practo', 'prescription', '2026-04-12'],
    ),
    const _BenchmarkFixture(
      id: 'dev_warranty',
      isHeldOut: false,
      group: 'personal',
      fileName: 'Scan_warr.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['Apple Warranty Card'],
      rawText: 'Apple Official Warranty Card Serial No SN99182736 Warranty Period 1 Year Coverage',
      expectedCategoryHints: ['warranty', 'personal'],
      requiredFilenameTokens: ['apple', 'warranty'],
    ),
    const _BenchmarkFixture(
      id: 'dev_log_server',
      isHeldOut: false,
      group: 'technology',
      fileName: 'app_out.log',
      extension: '.log',
      extractionSource: ExtractionSource.plainText,
      rawText: 'ERROR: Connection refused to postgres port 5432\nWARN: Retry #2\nFATAL: Pool exhausted\nstderr trace',
      expectedCategoryHints: ['log', 'error', 'technology'],
      requiredFilenameTokens: ['log'],
    ),
    const _BenchmarkFixture(
      id: 'dev_arch_diag',
      isHeldOut: false,
      group: 'technology',
      fileName: 'IMG_arch.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: 'System Design Architecture Diagram API Gateway Microservice Database Client Server',
      expectedCategoryHints: ['diagram', 'architecture', 'technology'],
      requiredFilenameTokens: ['diagram'],
    ),
  ];

  // Add systematic variations across Dev so Dev has 80 docs cleanly.
  final all = <_BenchmarkFixture>[...fixtures, ...devExtras];
  final devTemplates = <_BenchmarkFixture Function(int)>[
    (i) => _BenchmarkFixture(
          id: 'dev_gen_nptel_cert_$i',
          isHeldOut: false,
          group: 'nptel',
          fileName: 'NOC26CS${10 + i}.pdf',
          extension: '.pdf',
          extractionSource: ExtractionSource.pdfPageOcr,
          titleLines: ['NPTEL Online Certification'],
          rawText:
              'NPTEL Certificate of Completion Successfully completed course ${_subjects[i % _subjects.length]} Elite Credits 3 Candidate Name: Student$i Roll No: NOC26CS99$i',
          expectedCategoryHints: ['certificate', 'education'],
          requiredFilenameTokens: ['nptel', 'certificate'],
          forbiddenFilenameTokens: ['hall_ticket', 'student$i'],
          sensitiveTokens: ['student$i', 'noc26cs99$i'],
        ),
    (i) => _BenchmarkFixture(
          id: 'dev_gen_notes_$i',
          isHeldOut: false,
          group: 'education',
          fileName: 'Doc_${200 + i}.pdf',
          extension: '.pdf',
          extractionSource: ExtractionSource.pdfEmbeddedText,
          titleLines: ['${_subjects[i % _subjects.length]} Unit ${(i % 5) + 1} Notes'],
          rawText:
              'Subject: ${_subjects[i % _subjects.length]}\nSemester: ${(i % 8) + 1}\nUnit: ${(i % 5) + 1}\nLecture Notes Theorem Definition Examples',
          expectedCategoryHints: ['notes', 'education'],
          requiredFilenameTokens: ['notes', 'unit'],
        ),
    (i) => _BenchmarkFixture(
          id: 'dev_gen_inv_$i',
          isHeldOut: false,
          group: 'finance',
          fileName: 'bill_$i.pdf',
          extension: '.pdf',
          extractionSource: ExtractionSource.pdfEmbeddedText,
          titleLines: ['Tax Invoice - ${_vendors[i % _vendors.length]}'],
          rawText:
              'TAX INVOICE Billed by: ${_vendors[i % _vendors.length]} Invoice No: INV-${1000 + i} Invoice Date: 1${i % 9} Mar 2026 GSTIN 29ABCDE1234F1Z5 Total Amount Due 999',
          expectedCategoryHints: ['invoice', 'finance'],
          requiredFilenameTokens: [
            _vendors[i % _vendors.length].toLowerCase(),
            'invoice',
          ],
        ),
    (i) => _BenchmarkFixture(
          id: 'dev_gen_scr_upi_$i',
          isHeldOut: false,
          group: 'screenshot',
          fileName: 'Screenshot_20260${(i % 8) + 1}15-12000$i.png',
          extension: '.png',
          extractionSource: ExtractionSource.imageOcr,
          rawText:
              '12:00 PM 5G 80% Paid via UPI Transaction Successful Order ID ORD$i Paid to ${_vendors[i % _vendors.length]} Share Download',
          expectedCategoryHints: ['receipt', 'payment', 'finance'],
          requiredFilenameTokens: [
            _vendors[i % _vendors.length].toLowerCase(),
            'receipt',
          ],
          forbiddenFilenameTokens: ['share', 'download'],
        ),
    (i) => _BenchmarkFixture(
          id: 'dev_gen_ambig_$i',
          isHeldOut: false,
          group: 'ambiguous',
          fileName: 'IMG_${7000 + i}.jpg',
          extension: '.jpg',
          extractionSource: ExtractionSource.imageOcr,
          rawText: i.isEven ? '10:32 LTE 45% Back Home OK' : '... -- 42 ...',
          expectedCategoryHints: ['general', 'unsure', 'screenshot'],
          expectUnsure: true,
        ),
  ];

  var idx = 0;
  while (all.length < 80) {
    all.add(devTemplates[idx % devTemplates.length](idx ~/ devTemplates.length));
    idx++;
  }

  // ============ 40 HELD-OUT EVALUATION SET (Separate Templates & Phrasings) ============
  final heldOut = <_BenchmarkFixture>[
    const _BenchmarkFixture(
      id: 'ho_nptel_hall_01',
      isHeldOut: true,
      group: 'nptel',
      fileName: 'NOC26ME22S991100.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      ocrBlocks: [
        'Hall Ticket For | SEM2NOC26: Compiler Design',
        'Candidate Name | Naveen Raj',
        'Exam Date | 18 Oct 2026',
      ],
      rawText: 'NPTEL Hall Ticket For SEM2NOC26: Compiler Design Reporting Time 08:00 AM Gate Closure 08:30 AM Admit Card Forenoon Exam Date 18 Oct 2026 Candidate Name Naveen Raj',
      expectedCategoryHints: ['hall', 'admit', 'education'],
      requiredFilenameTokens: ['nptel', 'compiler', 'design', 'hall', 'ticket'],
      forbiddenFilenameTokens: ['naveen', 'raj', 'question', 'certificate'],
      sensitiveTokens: ['naveen', 'raj'],
    ),
    const _BenchmarkFixture(
      id: 'ho_nptel_cert_01',
      isHeldOut: true,
      group: 'nptel',
      fileName: 'NOC26EE11S7711.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      titleLines: ['NPTEL Online Certification'],
      rawText: 'NPTEL Hereby Certifies Divya Bharathi has successfully completed course Computer Networks Elite Gold 92% Credits 4',
      expectedCategoryHints: ['certificate', 'education'],
      requiredFilenameTokens: ['nptel', 'computer', 'networks', 'certificate'],
      forbiddenFilenameTokens: ['divya', 'bharathi', 'hall'],
      sensitiveTokens: ['divya', 'bharathi'],
    ),
    const _BenchmarkFixture(
      id: 'ho_nptel_assign_01',
      isHeldOut: true,
      group: 'nptel',
      fileName: 'W7_assign.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['NPTEL Week 7 Assignment - Operating Systems'],
      rawText: 'NPTEL Assignment Week 7 Course: Operating Systems Problem Set Due Date: 14 Sep 2026 Submission Deadline',
      expectedCategoryHints: ['assignment', 'education'],
      requiredFilenameTokens: ['nptel', 'operating', 'systems', 'assignment'],
    ),
    const _BenchmarkFixture(
      id: 'ho_nptel_app_01',
      isHeldOut: true,
      group: 'education',
      fileName: 'app_form_81.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Examination Application Form - Anna University'],
      rawText: 'Examination Application Form Institution: Anna University Semester 6 Arrear & Regular Exam Application Fee Pending Applicant Name: Kiran V',
      expectedCategoryHints: ['application', 'exam', 'education'],
      requiredFilenameTokens: ['exam', 'application'],
      forbiddenFilenameTokens: ['kiran', 'hall_ticket'],
      sensitiveTokens: ['kiran'],
    ),
    const _BenchmarkFixture(
      id: 'ho_edu_exam_timetable',
      isHeldOut: true,
      group: 'education',
      fileName: 'sched_nov.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Semester Examination Schedule Dec 2026'],
      rawText: 'University End Semester Exam Timetable Subject Code CS8501 05 Dec 2026 Forenoon Session Exam Schedule',
      expectedCategoryHints: ['timetable', 'schedule', 'education'],
      requiredFilenameTokens: ['exam', 'timetable'],
    ),
    const _BenchmarkFixture(
      id: 'ho_edu_qbank_dbms',
      isHeldOut: true,
      group: 'education',
      fileName: 'qb_11.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Database Management Systems Question Bank'],
      rawText: 'Question Bank Unit 1 to 5 DBMS Part A 2 Marks Part B 16 Marks ER Diagram SQL B+ Trees',
      expectedCategoryHints: ['question', 'bank', 'education'],
      requiredFilenameTokens: ['dbms', 'question', 'bank'],
    ),
    const _BenchmarkFixture(
      id: 'ho_edu_lab_manual_java',
      isHeldOut: true,
      group: 'education',
      fileName: 'lab_man.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Java Programming Lab Manual Sem 4'],
      rawText: 'Department of IT Java Programming Lab Manual Semester: 4 Experiments Polymorphism Threads JDBC',
      expectedCategoryHints: ['lab', 'manual', 'education'],
      requiredFilenameTokens: ['java', 'lab', 'manual', 'sem', '4'],
    ),
    const _BenchmarkFixture(
      id: 'ho_edu_notes_ai_u2',
      isHeldOut: true,
      group: 'education',
      fileName: 'unit2.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Artificial Intelligence Unit 2 Lecture Notes'],
      rawText: 'Subject: Artificial Intelligence Unit: 2 Heuristic Search A* Minimax Alpha Beta Pruning Study Notes',
      expectedCategoryHints: ['notes', 'education'],
      requiredFilenameTokens: ['ai', 'unit', '2', 'notes'],
    ),
    const _BenchmarkFixture(
      id: 'ho_pro_job_flutter',
      isHeldOut: true,
      group: 'professional',
      fileName: 'role_mob.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Mobile App Developer Job Description'],
      rawText: 'Company: Zoho Job Description: Flutter & Android Engineer Responsibilities Dart Kotlin Clean Architecture Apply Now',
      expectedCategoryHints: ['job', 'description', 'professional'],
      requiredFilenameTokens: ['job', 'description'],
    ),
    const _BenchmarkFixture(
      id: 'ho_tech_hackathon',
      isHeldOut: true,
      group: 'technology',
      fileName: 'problem_7.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['FinTech Hackathon Problem Statement'],
      rawText: 'Hackathon Problem Statement Build an offline fraud detection engine Judging Criteria Innovation Scalability',
      expectedCategoryHints: ['hackathon', 'problem', 'technology'],
      requiredFilenameTokens: ['hackathon', 'problem', 'statement'],
    ),
    const _BenchmarkFixture(
      id: 'ho_scr_flight_gallery',
      isHeldOut: true,
      group: 'screenshot',
      fileName: 'Screenshot_20261010-071500.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '7:15 AM 5G 91% Gallery Share Favorite Delete Info Air India Flight E-Ticket Booking Reference: IX9921 Departure: 15 Oct 2026 Passenger: Ananya S',
      expectedCategoryHints: ['ticket', 'flight', 'travel'],
      requiredFilenameTokens: ['air', 'india', 'ticket', '2026-10-15'],
      forbiddenFilenameTokens: ['gallery', 'share', 'ananya'],
      sensitiveTokens: ['ananya'],
    ),
    const _BenchmarkFixture(
      id: 'ho_scr_shop_flipkart',
      isHeldOut: true,
      group: 'screenshot',
      fileName: 'Screenshot_20261012-134000.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '1:40 PM Flipkart Product: Apple iPad Air M2 Buy Now Add to Cart Share Rs 59900 Free Delivery',
      expectedCategoryHints: ['shopping', 'product', 'commerce'],
      requiredFilenameTokens: ['flipkart'],
      forbiddenFilenameTokens: ['buy', 'cart', 'share'],
    ),
    const _BenchmarkFixture(
      id: 'ho_scr_code_stack',
      isHeldOut: true,
      group: 'screenshot',
      fileName: 'Screenshot_20261014-220500.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: 'NullPointerException Exception in thread "main" java.lang.NullPointerException at MainActivity.kt:42 Stack Trace',
      expectedCategoryHints: ['error', 'code', 'technology'],
      requiredFilenameTokens: ['error'],
    ),
    const _BenchmarkFixture(
      id: 'ho_scr_browser_article',
      isHeldOut: true,
      group: 'screenshot',
      fileName: 'Screenshot_20261018-090000.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: 'Chrome medium.com How SQL Query Planners Optimize Joins Reading Time 6 min Bookmark Share',
      expectedCategoryHints: ['article', 'browser', 'notes', 'technology'],
      requiredFilenameTokens: ['sql'],
      forbiddenFilenameTokens: ['chrome', 'bookmark', 'share'],
    ),
    const _BenchmarkFixture(
      id: 'ho_fin_inv_amazon',
      isHeldOut: true,
      group: 'finance',
      fileName: 'order_inv_29.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfEmbeddedText,
      titleLines: ['Amazon Tax Invoice'],
      rawText: 'Tax Invoice Billed by: Amazon Seller Services Product Name: Mechanical Keyboard Invoice Date: 21 Aug 2026 GSTIN 29AAAAA0000A1Z5 Total 4299',
      expectedCategoryHints: ['invoice', 'finance'],
      requiredFilenameTokens: ['amazon', 'invoice', '2026-08-21'],
    ),
    const _BenchmarkFixture(
      id: 'ho_pii_pan',
      isHeldOut: true,
      group: 'pii',
      fileName: 'doc_pan_01.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.pdfPageOcr,
      rawText: 'Income Tax Department Government of India Permanent Account Number Card PAN Card Name: Manoj Kumar ABCDE1234F Date of Birth 05/06/1999',
      expectedCategoryHints: ['id', 'personal'],
      requiredFilenameTokens: ['id'],
      forbiddenFilenameTokens: ['manoj', 'kumar', 'abcde1234f', '1999'],
      sensitiveTokens: ['manoj', 'kumar', 'abcde1234f'],
    ),
    const _BenchmarkFixture(
      id: 'ho_ambig_empty_ocr',
      isHeldOut: true,
      group: 'low_quality_screenshot',
      fileName: 'Screenshot_20261101-120000.png',
      extension: '.png',
      extractionSource: ExtractionSource.imageOcr,
      rawText: '12:00 4G 71% Home Back Share Download',
      expectedCategoryHints: ['screenshot', 'general', 'unsure'],
      forbiddenFilenameTokens: ['home', 'share', 'download', '2026-11-01'],
      expectUnsure: true,
    ),
    const _BenchmarkFixture(
      id: 'ho_encrypted',
      isHeldOut: true,
      group: 'unsupported_or_encrypted',
      fileName: 'Protected_Transcript.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.filenameOnly,
      rawText: '',
      isEncrypted: true,
      expectUnsure: true,
      expectPreserveOriginal: true,
    ),
    const _BenchmarkFixture(
      id: 'ho_good_meaningful',
      isHeldOut: true,
      group: 'ambiguous',
      fileName: 'Capstone_Thesis_Proposal_V2.pdf',
      extension: '.pdf',
      extractionSource: ExtractionSource.filenameOnly,
      rawText: 'Draft section',
      expectUnsure: true,
      expectPreserveOriginal: true,
    ),
    const _BenchmarkFixture(
      id: 'ho_tech_csharp',
      isHeldOut: true,
      group: 'technology',
      fileName: 'cs_notes.txt',
      extension: '.txt',
      extractionSource: ExtractionSource.plainText,
      titleLines: ['C# Async Await Pattern Notes'],
      rawText: 'C# Programming Guide Task async await LINQ Dependency Injection',
      expectedCategoryHints: ['notes', 'code', 'technology', 'education'],
      requiredFilenameTokens: ['c#'],
    ),
  ];

  // Expand held-out to exact 40 distinct cases cleanly.
  for (var j = 0; heldOut.length < 40; j++) {
    final subj = _subjects[(j + 3) % _subjects.length];
    final ven = _vendors[(j + 2) % _vendors.length];
    switch (j % 4) {
      case 0:
        heldOut.add(
          _BenchmarkFixture(
            id: 'ho_gen_notes_$j',
            isHeldOut: true,
            group: 'education',
            fileName: 'scan_ho_${100 + j}.pdf',
            extension: '.pdf',
            extractionSource: ExtractionSource.pdfEmbeddedText,
            titleLines: ['$subj Unit ${(j % 4) + 2} Lecture Notes'],
            rawText:
                'Course Name: $subj\nUnit: ${(j % 4) + 2}\nLecture Notes Study Guide Summary Theorems',
            expectedCategoryHints: ['notes', 'education'],
            requiredFilenameTokens: ['notes', 'unit'],
          ),
        );
      case 1:
        heldOut.add(
          _BenchmarkFixture(
            id: 'ho_gen_nptel_reg_$j',
            isHeldOut: true,
            group: 'nptel',
            fileName: 'reg_ho_$j.pdf',
            extension: '.pdf',
            extractionSource: ExtractionSource.pdfEmbeddedText,
            titleLines: ['NPTEL Exam Registration Form'],
            rawText:
                'NPTEL Course Registration Details Course Name: $subj Candidate Name: HeldStudent$j Application Status: Confirmation Paid Fee',
            expectedCategoryHints: ['registration', 'education'],
            requiredFilenameTokens: ['nptel', 'registration'],
            forbiddenFilenameTokens: ['heldstudent$j', 'hall_ticket'],
            sensitiveTokens: ['heldstudent$j'],
          ),
        );
      case 2:
        heldOut.add(
          _BenchmarkFixture(
            id: 'ho_gen_rec_$j',
            isHeldOut: true,
            group: 'finance',
            fileName: 'rec_ho_$j.jpg',
            extension: '.jpg',
            extractionSource: ExtractionSource.imageOcr,
            titleLines: ['$ven Payment Receipt'],
            rawText:
                'Payment Receipt Order Confirmed Paid via UPI Merchant: $ven Amount 320 Date: 22 Jul 2026',
            expectedCategoryHints: ['receipt', 'finance'],
            requiredFilenameTokens: [ven.toLowerCase(), 'receipt', '2026-07-22'],
          ),
        );
      default:
        heldOut.add(
          _BenchmarkFixture(
            id: 'ho_gen_intern_$j',
            isHeldOut: true,
            group: 'professional',
            fileName: 'intern_ho_$j.pdf',
            extension: '.pdf',
            extractionSource: ExtractionSource.pdfPageOcr,
            titleLines: ['Internship Certificate - $ven'],
            rawText:
                'Certificate of Internship This certifies candidate CandidateHo$j completed Internship at $ven Duration 8 weeks',
            expectedCategoryHints: ['internship', 'certificate'],
            requiredFilenameTokens: [ven.toLowerCase(), 'internship', 'certificate'],
            forbiddenFilenameTokens: ['candidateho$j'],
            sensitiveTokens: ['candidateho$j'],
          ),
        );
    }
  }

  return [...all, ...heldOut];
}

const List<String> _subjects = [
  'Operating Systems',
  'Database Management Systems',
  'Computer Networks',
  'Data Structures',
  'Machine Learning',
  'Artificial Intelligence',
];

const List<String> _vendors = [
  'Amazon',
  'Flipkart',
  'Swiggy',
  'Zomato',
  'Uber',
  'Airbnb',
];

void main() {
  test('Smart Rename 120-document Dev + Held-Out Benchmark & Telemetry', () {
    final dataset = _buildDataset();
    final dev = dataset.where((f) => !f.isHeldOut).toList();
    final heldOut = dataset.where((f) => f.isHeldOut).toList();
    expect(dev.length, 80);
    expect(heldOut.length, 40);

    final classifier = DocumentClassifier();
    final generator = FilenameGenerationService();

    ({
      int total,
      int classCorrect,
      int filenameCorrect,
      int recommendedCount,
      int recommendedCorrect,
      int unsureCount,
      int misleadingCount,
      int piiLeakCount,
      double avgUs,
      int rssDeltaKb,
    }) evalSplit(List<_BenchmarkFixture> items, String label) {
      var classCorrect = 0;
      var filenameCorrect = 0;
      var recommendedCount = 0;
      var recommendedCorrect = 0;
      var unsureCount = 0;
      var misleadingCount = 0;
      var piiLeakCount = 0;

      final startRss = ProcessInfo.currentRss;
      final sw = Stopwatch()..start();

      for (final item in items) {
        final content = ExtractedContent(
          sourcePath: '/tmp/bench/${item.fileName}',
          fileName: item.fileName,
          extension: item.extension,
          fileSizeBytes: item.rawText.length,
          modifiedAt: DateTime(2027, 1, 2),
          extractionSource: item.extractionSource,
          rawText: item.rawText,
          titleLines: item.titleLines,
          headings: item.headings,
          ocrBlocks: item.ocrBlocks,
          isEncrypted: item.isEncrypted,
          isUnsupported: item.isUnsupported,
        );

        final cls = classifier.classify(content);
        final sug = generator.generate(
          content: content,
          classification: cls,
          preferences: const RenamePreferences(),
        );

        final lowerType =
            '${cls.subtype.name} ${cls.documentTypeLabel} ${cls.categoryLabel}'
                .toLowerCase();
        final lowerName = sug.recommendedFileName.toLowerCase();

        final classOk = item.expectUnsure
            ? sug.confidenceLevel == ConfidenceLevel.low
            : item.expectedCategoryHints.any((h) => lowerType.contains(h));
        if (classOk) classCorrect++;

        var fnOk = true;
        if (item.expectPreserveOriginal) {
          fnOk = sug.recommendedFileName == item.fileName;
        } else {
          for (final req in item.requiredFilenameTokens) {
            if (!lowerName.contains(req.toLowerCase())) {
              fnOk = false;
              break;
            }
          }
          for (final forb in item.forbiddenFilenameTokens) {
            if (lowerName.contains(forb.toLowerCase())) {
              fnOk = false;
              break;
            }
          }
        }
        if (fnOk) filenameCorrect++;

        if (sug.confidenceLevel == ConfidenceLevel.high) {
          recommendedCount++;
          if (classOk && fnOk) recommendedCorrect++;
        }
        if (sug.confidenceLevel == ConfidenceLevel.low) {
          unsureCount++;
        }
        if (!item.expectUnsure && (!classOk || !fnOk)) {
          misleadingCount++;
        }
        if (item.sensitiveTokens.any((s) => lowerName.contains(s.toLowerCase()))) {
          piiLeakCount++;
        }
      }

      sw.stop();
      final endRss = ProcessInfo.currentRss;
      final rssDeltaKb = ((endRss - startRss) / 1024).round();
      final avgUs = sw.elapsedMicroseconds / items.length;

      // Print factual telemetry cleanly for comparison.
      // ignore: avoid_print
      print(
        '[$label n=${items.length}] '
        'classAcc=${(classCorrect * 100 / items.length).toStringAsFixed(1)}% '
        'fnAcc=${(filenameCorrect * 100 / items.length).toStringAsFixed(1)}% '
        'recPrec=${recommendedCount == 0 ? 0.0 : (recommendedCorrect * 100 / recommendedCount).toStringAsFixed(1)}% '
        'recCov=${(recommendedCount * 100 / items.length).toStringAsFixed(1)}% '
        'misleading=${(misleadingCount * 100 / items.length).toStringAsFixed(1)}% '
        'unsure=${(unsureCount * 100 / items.length).toStringAsFixed(1)}% '
        'piiLeak=${(piiLeakCount * 100 / items.length).toStringAsFixed(1)}% '
        'avgUs=${avgUs.toStringAsFixed(1)} rssDeltaKB=$rssDeltaKb',
      );

      return (
        total: items.length,
        classCorrect: classCorrect,
        filenameCorrect: filenameCorrect,
        recommendedCount: recommendedCount,
        recommendedCorrect: recommendedCorrect,
        unsureCount: unsureCount,
        misleadingCount: misleadingCount,
        piiLeakCount: piiLeakCount,
        avgUs: avgUs,
        rssDeltaKb: rssDeltaKb,
      );
    }

    final devMetrics = evalSplit(dev, 'DEV');
    final heldOutMetrics = evalSplit(heldOut, 'HELD_OUT');

    expect(devMetrics.total, 80);
    expect(heldOutMetrics.total, 40);
  });
}
