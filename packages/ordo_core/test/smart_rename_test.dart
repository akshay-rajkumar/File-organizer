import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:ordo_core/ordo_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('SensitiveDataRedactor', () {
    const redactor = SensitiveDataRedactor();

    test('strips OTP, passwords, PAN, Aadhaar, card, email, phone, and API keys', () {
      const input = '''
        Acme Payment Receipt
        Your OTP is 492817 for transaction.
        483920 is your verification code.
        Password: MySecretPassword!99
        Bearer sk-abcdef1234567890abcdef123456
        PAN ABCDE1234F Aadhaar 1234 5678 9012
        Card 4532 1122 3344 5566
        Phone: +91 9876543210 Email: john.doe@example.com
      ''';
      final result = redactor.redact(input);
      expect(result.hadSensitiveContent, isTrue);
      expect(result.sanitizedText, isNot(contains('492817')));
      expect(result.sanitizedText, isNot(contains('483920')));
      expect(result.sanitizedText, isNot(contains('MySecretPassword')));
      expect(result.sanitizedText, isNot(contains('sk-abcdef')));
      expect(result.sanitizedText, isNot(contains('ABCDE1234F')));
      expect(result.sanitizedText, isNot(contains('1234 5678 9012')));
      expect(result.sanitizedText, isNot(contains('4532 1122')));
      expect(result.sanitizedText, isNot(contains('9876543210')));
      expect(result.sanitizedText, isNot(contains('john.doe@example.com')));
      expect(result.sanitizedText, contains('Acme Payment Receipt'));
    });
  });

  group('DocumentClassifier & FilenameGenerationService', () {
    final classifier = DocumentClassifier();
    final generator = FilenameGenerationService();

    ExtractedContent makeContent({
      required String name,
      required String ext,
      required String text,
      ExtractionSource source = ExtractionSource.pdfEmbeddedText,
      List<String> titleLines = const [],
      bool isEncrypted = false,
    }) {
      return ExtractedContent(
        sourcePath: '/tmp/test/$name$ext',
        fileName: '$name$ext',
        extension: ext,
        fileSizeBytes: text.length,
        modifiedAt: DateTime(2026, 2, 10),
        extractionSource: source,
        rawText: text,
        titleLines: titleLines,
        isEncrypted: isEncrypted,
      );
    }

    test('classifies finance invoice with high confidence and extracted document date', () {
      final content = makeContent(
        name: 'Document (1)',
        ext: '.pdf',
        titleLines: ['TAX INVOICE', 'Acme Solutions'],
        text: '''
          TAX INVOICE
          Billed by: Acme
          Invoice Number: INV-8841
          Invoice Date: 14 Mar 2026
          GSTIN: 29ABCDE1234F1Z5
          Total Amount Due: \$420.00
          Printed on: 01 Jan 2027
        ''',
      );
      final cls = classifier.classify(content);
      expect(cls.domain, DocumentDomain.finance);
      expect(cls.subtype, DocumentSubtype.invoice);
      expect(cls.entity, 'Acme Solutions');
      expect(cls.documentDate, DateTime(2026, 3, 14));
      expect(cls.confidenceLevel, ConfidenceLevel.high);

      final suggestion = generator.generate(
        content: content,
        classification: cls,
        preferences: const RenamePreferences(),
      );
      expect(
        suggestion.recommendedFileName,
        'Acme_Solutions_Invoice_2026-03-14.pdf',
      );
      expect(suggestion.alternatives.length, greaterThanOrEqualTo(2));
      expect(suggestion.recommendedFileName, endsWith('.pdf'));
    });

    test('classifies education DBMS notes with title prominence', () {
      final content = makeContent(
        name: 'Scan_04',
        ext: '.pdf',
        titleLines: ['DBMS Lecture Notes - Unit 1'],
        text: '''
          DBMS Lecture Notes
          Chapter 1: Database Management Systems and Normalization
          Definition of BCNF and 3NF theorem examples.
        ''',
      );
      final cls = classifier.classify(content);
      expect(cls.domain, DocumentDomain.education);
      expect(cls.subtype, DocumentSubtype.studyNotes);
      expect(cls.subjectOrTopic, 'DBMS');
      expect(cls.confidenceLevel, ConfidenceLevel.high);

      final suggestion = generator.generate(
        content: content,
        classification: cls,
        preferences: const RenamePreferences(),
      );
      expect(suggestion.recommendedFileName, contains('DBMS'));
      expect(suggestion.recommendedFileName, endsWith('.pdf'));
    });

    test('classifies travel boarding pass and ignores status bar noise', () {
      final content = makeContent(
        name: 'Screenshot_20260402-0941',
        ext: '.png',
        source: ExtractionSource.imageOcr,
        text: '''
          9:41
          5G
          98%
          IndiGo Boarding Pass
          Passenger Name: Rahul Sharma
          Flight 6E-204 Departure Gate 14 Seat 12A
          PNR: XY89KL
          Departure: 02 Apr 2026
        ''',
      );
      final cls = classifier.classify(content);
      expect(cls.domain, DocumentDomain.travel);
      expect(cls.subtype, DocumentSubtype.boardingPass);
      expect(cls.entity, 'IndiGo');
      expect(cls.documentDate, DateTime(2026, 4, 2));

      final suggestion = generator.generate(
        content: content,
        classification: cls,
        preferences: const RenamePreferences(),
      );
      expect(suggestion.recommendedFileName, contains('IndiGo'));
      expect(suggestion.recommendedFileName, contains('Boarding_Pass'));
      expect(suggestion.recommendedFileName, endsWith('.png'));
    });

    test('applies naming styles, separators, capitalization, and custom template', () {
      final content = makeContent(
        name: 'file_123',
        ext: '.jpg',
        titleLines: ['Swiggy Payment Receipt'],
        text: 'Swiggy Payment Receipt Order ID 812 Paid via UPI Date: 2026-03-14',
      );
      final cls = classifier.classify(content);

      final snake = generator.generate(
        content: content,
        classification: cls,
        preferences: const RenamePreferences(
          namingStyle: NamingStyle.snakeCase,
        ),
      );
      expect(snake.recommendedFileName, 'swiggy_receipt_2026-03-14.jpg');

      final hyphenDateFirst = generator.generate(
        content: content,
        classification: cls,
        preferences: const RenamePreferences(
          namingStyle: NamingStyle.dateEntity,
          separator: SeparatorStyle.hyphen,
        ),
      );
      expect(
        hyphenDateFirst.recommendedFileName,
        '2026-03-14-Swiggy-Receipt.jpg',
      );

      final custom = generator.generate(
        content: content,
        classification: cls,
        preferences: const RenamePreferences(
          namingStyle: NamingStyle.customTemplate,
          customTemplate: '{category}_{entity}_{type}',
          separator: SeparatorStyle.underscore,
        ),
      );
      expect(custom.recommendedFileName, 'Finance_Swiggy_Receipt.jpg');
    });

    test('restrains confidence on single keyword or garbled OCR noise', () {
      final noise = makeContent(
        name: 'IMG_001',
        ext: '.jpg',
        source: ExtractionSource.imageOcr,
        text: r'@@@ ### $$$ 12 34 %%% &&&',
      );
      final noiseCls = classifier.classify(noise);
      expect(noiseCls.confidenceLevel, ConfidenceLevel.low);

      final singleKeyword = makeContent(
        name: 'random',
        ext: '.txt',
        source: ExtractionSource.plainText,
        text: 'This random paragraph mentions hotel once without other clues.',
      );
      final singleCls = classifier.classify(singleKeyword);
      expect(singleCls.confidenceLevel, isNot(ConfidenceLevel.high));
    });

    test('handles encrypted PDF safely with plain-language message', () {
      final encrypted = makeContent(
        name: 'Document_Locked',
        ext: '.pdf',
        text: '',
        isEncrypted: true,
      );
      final cls = classifier.classify(encrypted);
      expect(cls.confidenceLevel, ConfidenceLevel.low);
      expect(cls.confidenceLevel.label, 'Unsure');
      expect(cls.reason, 'This PDF is password-protected.');
      final suggestion = generator.generate(
        content: encrypted,
        classification: cls,
        preferences: const RenamePreferences(),
      );
      expect(suggestion.recommendedFileName, endsWith('.pdf'));
    });

    test('differentiates NPTEL certificate, hall ticket, registration, assignment & result cleanly', () {
      final cert = makeContent(
        name: 'doc_1',
        ext: '.pdf',
        titleLines: ['NPTEL Online Certification'],
        text: 'NPTEL Online Certification Certificate of Completion Successfully completed the course Programming in Java Elite',
      );
      final hallTicket = makeContent(
        name: 'doc_2',
        ext: '.pdf',
        titleLines: ['NPTEL Hall Ticket'],
        text: 'NPTEL Examination Centre Reporting Time 8:00 AM Admit Card Forenoon Shift Roll Number 1234',
      );
      final registration = makeContent(
        name: 'doc_3',
        ext: '.pdf',
        titleLines: ['NPTEL Exam Registration'],
        text: 'NPTEL Course Registration Details Registered Courses Application Status Registration Fee',
      );
      final assignment = makeContent(
        name: 'doc_4',
        ext: '.pdf',
        titleLines: ['NPTEL Assignment Week 4'],
        text: 'NPTEL Assignment Submission Deadline Problem Set Due',
      );
      final result = makeContent(
        name: 'doc_5',
        ext: '.pdf',
        titleLines: ['NPTEL Exam Result'],
        text: 'NPTEL Score Card Proctored Exam Score 84 Assignment Score Total Score Passed',
      );

      final sCert = generator.generate(
        content: cert,
        classification: classifier.classify(cert),
        preferences: const RenamePreferences(),
      );
      final sHall = generator.generate(
        content: hallTicket,
        classification: classifier.classify(hallTicket),
        preferences: const RenamePreferences(),
      );
      final sReg = generator.generate(
        content: registration,
        classification: classifier.classify(registration),
        preferences: const RenamePreferences(),
      );
      final sAssign = generator.generate(
        content: assignment,
        classification: classifier.classify(assignment),
        preferences: const RenamePreferences(),
      );
      final sResult = generator.generate(
        content: result,
        classification: classifier.classify(result),
        preferences: const RenamePreferences(),
      );

      expect(sCert.recommendedFileName, 'NPTEL_Course_Certificate.pdf');
      expect(sHall.recommendedFileName, 'NPTEL_Exam_Hall_Ticket.pdf');
      expect(sReg.recommendedFileName, 'NPTEL_Exam_Registration.pdf');
      expect(sAssign.recommendedFileName, 'NPTEL_Assignment.pdf');
      expect(sResult.recommendedFileName, 'NPTEL_Exam_Result.pdf');
      expect(sHall.confidenceReason, contains('NPTEL'));
      expect(sHall.confidenceReason, isNot(contains('Detected "')));
    });

    test('preserves meaningful existing filename when extraction confidence is low', () {
      final goodButUnreadable = makeContent(
        name: 'Spring_Semester_Project_Draft',
        ext: '.pdf',
        text: '',
      );
      final cls = classifier.classify(goodButUnreadable);
      expect(cls.confidenceLevel, ConfidenceLevel.low);
      expect(cls.reason, "We couldn't identify this document clearly.");
      final suggestion = generator.generate(
        content: goodButUnreadable,
        classification: cls,
        preferences: const RenamePreferences(),
      );
      expect(suggestion.recommendedFileName, 'Spring_Semester_Project_Draft.pdf');
    });
  });

  group('FilenameSanitizer & RenameConflictResolver', () {
    const sanitizer = FilenameSanitizer();
    const resolver = RenameConflictResolver();

    test('removes invalid path characters and enforces max base length cleanly', () {
      final cleaned = sanitizer.buildFullFileName(
        baseName: 'Acme: Tax/Invoice*? <Final> (1) Long_Title_Extra_Details',
        originalExtension: '.PDF',
        maxBaseLength: 28,
      );
      expect(cleaned, endsWith('.pdf'));
      expect(cleaned, isNot(contains('/')));
      expect(cleaned, isNot(contains(':')));
      expect(cleaned, isNot(contains('*')));
      expect(p.basenameWithoutExtension(cleaned).length, lessThanOrEqualTo(28));
    });

    test('preserves Unicode letters safely without corruption', () {
      final tokens = sanitizer.tokenizeAndClean('Résumé Société Générale 2026');
      final formatted = sanitizer.formatTokens(
        tokens,
        separator: SeparatorStyle.underscore,
        capitalization: CapitalizationStyle.titleCase,
        maxLength: 48,
      );
      expect(formatted.isNotEmpty, isTrue);
      expect(formatted, contains('Société'));
    });

    test('resolves case-insensitive disk and batch collisions cleanly', () {
      final planned = <String>{};
      final existing = {'Acme_Invoice_2026-03-14.pdf', 'acme_invoice_2026-03-14_2.PDF'};

      final first = resolver.resolveUniqueFileName(
        desiredBaseName: 'Acme_Invoice_2026-03-14',
        originalExtension: '.pdf',
        currentFileName: 'doc1.pdf',
        existingSiblingNames: existing,
        plannedBatchNames: planned,
      );
      expect(first, 'Acme_Invoice_2026-03-14_3.pdf');

      final second = resolver.resolveUniqueFileName(
        desiredBaseName: 'Acme_Invoice_2026-03-14',
        originalExtension: '.pdf',
        currentFileName: 'doc2.pdf',
        existingSiblingNames: existing,
        plannedBatchNames: planned,
      );
      expect(second, 'Acme_Invoice_2026-03-14_4.pdf');
    });
  });

  group('TextFileContentExtractor, Pipeline & RenameHistoryRepository', () {
    late Directory tempDir;
    late Directory historyDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ordo_smart_rename_');
      historyDir = Directory(p.join(tempDir.path, 'history'));
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('handles bounded large text files and binary-as-txt gracefully', () async {
      final largeTxt = File(p.join(tempDir.path, 'big_log.txt'));
      await largeTxt.writeAsString('Error: database timeout\n' * 15000);
      const extractor = TextFileContentExtractor(maxBytes: 4096);
      final extracted = await extractor.extract(sourcePath: largeTxt.path);
      expect(extracted.isTruncated, isTrue);
      expect(extracted.rawText.length, lessThanOrEqualTo(4096));

      final fakeTxt = File(p.join(tempDir.path, 'binary.txt'));
      await fakeTxt.writeAsBytes(List<int>.filled(256, 0));
      final binaryRes = await extractor.extract(sourcePath: fakeTxt.path);
      expect(binaryRes.extractionSource, ExtractionSource.filenameOnly);
    });

    test('executes safe batch rename, preserves SHA-256 content, and supports undo across restart', () async {
      final workDir = Directory(p.join(tempDir.path, 'docs'));
      await workDir.create(recursive: true);

      final f1 = File(p.join(workDir.path, 'Document (1).txt'));
      final f2 = File(p.join(workDir.path, 'Scan_02.txt'));
      const content1 = 'TAX INVOICE\nBilled by: Acme\nInvoice Date: 14 Mar 2026\nTotal Amount: 500';
      const content2 = 'DBMS Lecture Notes\nNormalization and Relational Algebra\nChapter 1';
      await f1.writeAsString(content1);
      await f2.writeAsString(content2);

      final hash1Before = sha256.convert(await f1.readAsBytes()).toString();
      final hash2Before = sha256.convert(await f2.readAsBytes()).toString();

      final repo1 = RenameHistoryRepository(dataDirectory: historyDir.path);
      final pipeline = SmartRenamePipeline(
        extractionService: ContentExtractionService(),
        safeRenamePort: const DirectFileSafeRenameAdapter(),
        historyRepository: repo1,
      );

      final s1 = await pipeline.analyzeFile(
        sourcePath: f1.path,
        preferences: const RenamePreferences(),
      );
      final s2 = await pipeline.analyzeFile(
        sourcePath: f2.path,
        preferences: const RenamePreferences(),
      );

      final batch = await pipeline.executeBatch(
        targetDirectory: workDir.path,
        items: [
          BatchExecutionItem(
            sourcePath: f1.path,
            desiredFullFileName: s1.recommendedFileName,
            confidenceLevel: s1.confidenceLevel,
            categoryLabel: s1.classification.categoryLabel,
          ),
          BatchExecutionItem(
            sourcePath: f2.path,
            desiredFullFileName: s2.recommendedFileName,
            confidenceLevel: s2.confidenceLevel,
            categoryLabel: s2.classification.categoryLabel,
          ),
        ],
      );

      expect(batch.completedCount, 2);
      expect(await f1.exists(), isFalse);
      expect(await f2.exists(), isFalse);

      final renamed1 = File(batch.operations[0].targetPath);
      final renamed2 = File(batch.operations[1].targetPath);
      expect(await renamed1.exists(), isTrue);
      expect(await renamed2.exists(), isTrue);
      expect(sha256.convert(await renamed1.readAsBytes()).toString(), hash1Before);
      expect(sha256.convert(await renamed2.readAsBytes()).toString(), hash2Before);

      // Verify zero raw extracted text or PII leaked into persisted JSON history.
      final rawJson = await File(p.join(historyDir.path, 'batches', '${batch.batchId}.json')).readAsString();
      expect(rawJson, isNot(contains('Relational Algebra')));
      expect(rawJson, isNot(contains('Billed by:')));

      // Simulate fresh repository after app restart and undo full batch.
      final repoAfterRestart = RenameHistoryRepository(dataDirectory: historyDir.path);
      final batches = await repoAfterRestart.listBatches();
      expect(batches.length, 1);
      final undoRes = await repoAfterRestart.undoBatch(
        batchId: batch.batchId,
        renamePort: const DirectFileSafeRenameAdapter(),
      );
      expect(undoRes.restoredCount, 2);
      expect(await f1.exists(), isTrue);
      expect(await f2.exists(), isTrue);
      expect(sha256.convert(await f1.readAsBytes()).toString(), hash1Before);
      expect(sha256.convert(await f2.readAsBytes()).toString(), hash2Before);
    });

    test('recovers interrupted pending batch after crash', () async {
      final workDir = Directory(p.join(tempDir.path, 'crash_test'));
      await workDir.create(recursive: true);
      final movedTarget = File(p.join(workDir.path, 'Acme_Invoice.txt'));
      final untouchedOriginal = File(p.join(workDir.path, 'Scan_02.txt'));
      await movedTarget.writeAsString('invoice data');
      await untouchedOriginal.writeAsString('other data');

      final repo = RenameHistoryRepository(dataDirectory: historyDir.path);
      final pendingBatch = RenameBatchRecord(
        batchId: 'interrupted-1',
        executedAt: DateTime.now().toUtc(),
        targetDirectory: workDir.path,
        operations: [
          RenameOperationRecord(
            operationId: 'op-1',
            originalPath: p.join(workDir.path, 'Doc_1.txt'),
            originalFileName: 'Doc_1.txt',
            targetPath: movedTarget.path,
            targetFileName: 'Acme_Invoice.txt',
            status: RenameOperationStatus.pending,
            createdAt: DateTime.now().toUtc(),
          ),
          RenameOperationRecord(
            operationId: 'op-2',
            originalPath: untouchedOriginal.path,
            originalFileName: 'Scan_02.txt',
            targetPath: p.join(workDir.path, 'Notes.txt'),
            targetFileName: 'Notes.txt',
            status: RenameOperationStatus.pending,
            createdAt: DateTime.now().toUtc(),
          ),
        ],
      );
      await repo.recordPendingBatch(pendingBatch);

      final recovered = await repo.recoverUnfinishedBatches();
      expect(recovered.length, 1);
      expect(recovered.first.wasInterrupted, isTrue);
      expect(recovered.first.operations[0].status, RenameOperationStatus.completed);
      expect(recovered.first.operations[1].status, RenameOperationStatus.failed);
    });
  });

  group('SmartRenameDiscoveryScanner', () {
    test('identifies vague filenames and skips already meaningful names', () async {
      final dir = await Directory.systemTemp.createTemp('ordo_discovery_');
      try {
        final weak1 = File(p.join(dir.path, 'Screenshot_20260314-120001.png'));
        final weak2 = File(p.join(dir.path, 'Document (1).pdf'));
        final good = File(p.join(dir.path, 'Acme_Invoice_2026-03-14.pdf'));
        final hidden = File(p.join(dir.path, '.hidden_secret.txt'));
        await weak1.writeAsBytes([1, 2, 3]);
        await weak2.writeAsBytes([1, 2, 3]);
        await good.writeAsBytes([1, 2, 3]);
        await hidden.writeAsBytes([1, 2, 3]);

        final scanner = SmartRenameDiscoveryScanner();
        final scan = await scanner.scanDirectory(
          dir.path,
          minFileAgeSeconds: 0,
        );
        final names = scan.candidates.map((c) => c.fileName).toList();
        expect(names, contains('Screenshot_20260314-120001.png'));
        expect(names, contains('Document (1).pdf'));
        expect(names, isNot(contains('Acme_Invoice_2026-03-14.pdf')));
        expect(names, isNot(contains('.hidden_secret.txt')));
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}
