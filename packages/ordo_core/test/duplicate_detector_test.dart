import 'dart:convert';

import 'package:test/test.dart';
import 'package:ordo_core/ordo_core.dart';

import 'test_helpers.dart';

void main() {
  group('DuplicateDetector', () {
    test('skips hashing when file sizes are unique', () async {
      final fs = InMemoryFileSystemAdapter();
      final f1 = fs.putFile('/sandbox/a.pdf', utf8.encode('hello'));
      final f2 = fs.putFile('/sandbox/b.pdf', utf8.encode('hello world!!'));

      final detector = DuplicateDetector(fs);
      final ops = await detector.resolveBatch(
        targetDir: '/sandbox',
        candidates: [
          CandidateMove(
            entry: f1,
            targetCategory: 'Documents',
            targetFilename: f1.name,
            action: OperationAction.move,
            reason: 'ext',
          ),
          CandidateMove(
            entry: f2,
            targetCategory: 'Documents',
            targetFilename: f2.name,
            action: OperationAction.move,
            reason: 'ext',
          ),
        ],
      );

      expect(fs.openReadCalls, isEmpty);
      expect(ops.every((op) => op.fileHash == null), isTrue);
      expect(ops.map((o) => o.destinationPath), [
        '/sandbox/Documents/a.pdf',
        '/sandbox/Documents/b.pdf',
      ]);
    });

    test('routes exact SHA-256 duplicate against existing file to Duplicates/', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile('/sandbox/Documents/existing.pdf', utf8.encode('same-bytes'));
      final incoming = fs.putFile('/sandbox/copy.pdf', utf8.encode('same-bytes'));

      final detector = DuplicateDetector(fs);
      final ops = await detector.resolveBatch(
        targetDir: '/sandbox',
        candidates: [
          CandidateMove(
            entry: incoming,
            targetCategory: 'Documents',
            targetFilename: incoming.name,
            action: OperationAction.move,
            reason: 'ext',
          ),
        ],
      );

      expect(ops.single.action, OperationAction.moveDuplicate);
      expect(ops.single.category, 'Duplicates');
      expect(ops.single.destinationPath, '/sandbox/Duplicates/copy.pdf');
      expect(ops.single.fileHash, isNotNull);
    });

    test('routes in-batch exact duplicate to Duplicates/ and resolves name collisions', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile('/sandbox/Documents/report.pdf', utf8.encode('old-report-content'));
      final sameNameDiffContent =
          fs.putFile('/sandbox/report.pdf', utf8.encode('new-report-content'));
      final dupOfNew =
          fs.putFile('/sandbox/report_copy.pdf', utf8.encode('new-report-content'));

      final detector = DuplicateDetector(fs);
      final ops = await detector.resolveBatch(
        targetDir: '/sandbox',
        candidates: [
          CandidateMove(
            entry: sameNameDiffContent,
            targetCategory: 'Documents',
            targetFilename: 'report.pdf',
            action: OperationAction.move,
            reason: 'ext',
          ),
          CandidateMove(
            entry: dupOfNew,
            targetCategory: 'Documents',
            targetFilename: 'report_copy.pdf',
            action: OperationAction.move,
            reason: 'ext',
          ),
        ],
      );

      expect(ops[0].action, OperationAction.move);
      expect(ops[0].destinationPath, '/sandbox/Documents/report (1).pdf');
      expect(ops[1].action, OperationAction.moveDuplicate);
      expect(ops[1].destinationPath, '/sandbox/Duplicates/report_copy.pdf');
    });

    test('sanitizes illegal FAT32/FUSE characters and enforces case-insensitive collisions when enabled', () async {
      expect(
        AiClassifier.sanitizeStorageFilename('my:bad*file?<name>|.\n .pdf '),
        'my_bad_file__name__.pdf',
      );
      expect(
        AiClassifier.sanitizeFilename(
          'report:final*?  .pdf.',
          originalName: 'doc.pdf',
          originalExtension: 'pdf',
        ),
        'reportfinal.pdf',
      );

      final fs = InMemoryFileSystemAdapter();
      fs.putFile('/sandbox/Documents/Report.pdf', utf8.encode('existing-v1'));
      final incoming = fs.putFile('/sandbox/report.pdf', utf8.encode('new-v2'));

      final detector = DuplicateDetector(fs, caseInsensitivePaths: true);
      final ops = await detector.resolveBatch(
        targetDir: '/sandbox',
        candidates: [
          CandidateMove(
            entry: incoming,
            targetCategory: 'Documents',
            targetFilename: incoming.name,
            action: OperationAction.move,
            reason: 'ext',
          ),
        ],
      );

      expect(ops.single.action, OperationAction.move);
      expect(ops.single.destinationPath, '/sandbox/Documents/report (1).pdf');
    });
  });
}
