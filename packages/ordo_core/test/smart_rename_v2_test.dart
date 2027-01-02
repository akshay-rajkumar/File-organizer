import 'dart:io';

import 'package:ordo_core/ordo_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('Smart Rename V2 Engine & Personalization', () {
    test('preserves C++, C#, and technical acronyms cleanly', () {
      const sanitizer = FilenameSanitizer();
      final tokens = sanitizer.tokenizeAndClean('C++ & C# SQL DBMS API NPTEL');
      expect(tokens, containsAll(['C++', 'C#', 'SQL', 'DBMS', 'API', 'NPTEL']));

      final full = sanitizer.buildFullFileName(
        baseName: sanitizer.formatTokens(
          tokens,
          separator: SeparatorStyle.underscore,
          capitalization: CapitalizationStyle.titleCase,
          maxLength: 60,
        ),
        originalExtension: '.pdf',
      );
      expect(full, 'C++_C#_SQL_DBMS_API_NPTEL.pdf');
    });

    test('PersonalizationStore learns only after >= 2 consistent edits and blocks PII', () async {
      final tmpDir = await Directory.systemTemp.createTemp('ordo_p13n_');
      addTearDown(() => tmpDir.delete(recursive: true));
      final storePath = p.join(tmpDir.path, 'personalization_rules.json');

      final store = PersonalizationStore();

      // First edit stays candidate only (not yet promoted).
      expect(
        store.recordConfirmedEdit(
          suggestedBaseName: 'Operating_Systems_Unit_3_Notes',
          userChosenBaseName: 'OS_Unit_3_Notes',
        ),
        isTrue,
      );
      expect(store.rules, isEmpty);

      // Second consistent edit promotes rule cleanly.
      expect(
        store.recordConfirmedEdit(
          suggestedBaseName: 'Operating_Systems_Syllabus',
          userChosenBaseName: 'OS_Syllabus',
        ),
        isTrue,
      );
      expect(store.rules.length, 1);
      expect(store.rules.first.sourcePhrase.toLowerCase(), 'operating systems');
      expect(store.rules.first.preferredToken, 'OS');

      // Blocks PII / numeric IDs / email / phone from being learned.
      store.recordConfirmedEdit(
        suggestedBaseName: 'Suresh_Babu_Invoice',
        userChosenBaseName: 'john@example.com_Invoice',
      );
      expect(store.addOrUpdateManualRule(sourcePhrase: 'Name', preferredToken: 'Akshay'), isFalse);
      expect(store.addOrUpdateManualRule(sourcePhrase: 'Order', preferredToken: '9876543210'), isFalse);

      // Save & reload cleanly.
      await store.saveToFile(storePath);
      final reloaded = await PersonalizationStore.loadFromFile(storePath);
      expect(reloaded.rules.length, 1);

      final applied = reloaded.applyToTokens(['Operating', 'Systems', 'Notes']);
      expect(applied, ['OS', 'Notes']);

      // Can disable and remove/reset.
      reloaded.enabled = false;
      expect(
        reloaded.applyToTokens(['Operating', 'Systems', 'Notes']),
        ['Operating', 'Systems', 'Notes'],
      );
      reloaded.clearAll();
      expect(reloaded.rules, isEmpty);
    });

    test('LayoutAnalyzer pairs spatial bounding boxes and reconciles UI noise', () {
      const reconciler = EvidenceReconciler();
      const analyzer = LayoutAnalyzer();

      final content = ExtractedContent(
        sourcePath: '/tmp/HT.pdf',
        fileName: 'NOC26CS150S684702029.pdf',
        extension: '.pdf',
        fileSizeBytes: 12000,
        modifiedAt: DateTime(2027, 1, 2),
        extractionSource: ExtractionSource.pdfPageOcr,
        rawText: 'Gallery Edit Share Favorite Delete Info\nNPTEL Hall Ticket',
        layoutBlocks: const [
          LayoutBlock(
            text: 'Course Name',
            left: 0.1,
            top: 0.20,
            right: 0.35,
            bottom: 0.24,
            height: 0.04,
          ),
          LayoutBlock(
            text: 'SEM2NOC26: CS150 Cloud Computing',
            left: 0.40,
            top: 0.20,
            right: 0.85,
            bottom: 0.24,
            height: 0.04,
          ),
          LayoutBlock(
            text: 'Candidate Name',
            left: 0.1,
            top: 0.28,
            right: 0.35,
            bottom: 0.32,
            height: 0.04,
          ),
          LayoutBlock(
            text: 'SOWMITHRAN B',
            left: 0.40,
            top: 0.28,
            right: 0.70,
            bottom: 0.32,
            height: 0.04,
          ),
        ],
      );

      final evidence = reconciler.reconcile(content);
      expect(
        evidence.cleanLines.any((l) => l.contains('Gallery Edit Share')),
        isFalse,
      );

      final fields = analyzer.analyze(
        cleanLines: evidence.cleanLines,
        titleLines: evidence.titleLines,
        headings: evidence.headings,
        layoutBlocks: evidence.layoutBlocks,
      );
      expect(fields.courseName, 'Cloud Computing');
    });

    test('produces up to 3 distinct variants and does not force modifiedAt on undated screenshots', () {
      final classifier = DocumentClassifier();
      final store = PersonalizationStore()
        ..addOrUpdateManualRule(
          sourcePhrase: 'Operating Systems',
          preferredToken: 'OS',
        );
      final generator = FilenameGenerationService(personalizationStore: store);

      final notes = ExtractedContent(
        sourcePath: '/tmp/Scan_031.pdf',
        fileName: 'Scan_031.pdf',
        extension: '.pdf',
        fileSizeBytes: 5000,
        modifiedAt: DateTime(2027, 1, 2),
        extractionSource: ExtractionSource.pdfEmbeddedText,
        titleLines: ['Operating Systems Lecture Notes'],
        rawText: 'Subject: Operating Systems\nUnit: 3\nSemester: 4\nLecture Notes Deadlocks',
      );
      final cls = classifier.classify(notes);
      final sug = generator.generate(
        content: notes,
        classification: cls,
        preferences: const RenamePreferences(),
      );
      expect(sug.recommendedFileName, 'OS_Unit_3_Notes.pdf');
      expect(sug.alternatives.length, greaterThanOrEqualTo(2));
      expect(
        sug.alternatives.map((a) => a.fullFileName.toLowerCase()).toSet().length,
        sug.alternatives.length,
      );

      // Undated low-text screenshot must NOT get 2027-01-02 forced onto it.
      final uiShot = ExtractedContent(
        sourcePath: '/tmp/Screenshot_20270102_172640.jpg',
        fileName: 'Screenshot_20270102_172640.jpg',
        extension: '.jpg',
        fileSizeBytes: 25000,
        modifiedAt: DateTime(2027, 1, 2),
        extractionSource: ExtractionSource.imageOcr,
        rawText: '5:26 15% Home Back Settings Cancel',
      );
      final shotCls = classifier.classify(uiShot);
      final shotSug = generator.generate(
        content: uiShot,
        classification: shotCls,
        preferences: const RenamePreferences(),
      );
      expect(shotCls.confidenceLevel, ConfidenceLevel.low);
      expect(shotSug.recommendedFileName, 'Screenshot_20270102_172640.jpg');
    });
  });
}
