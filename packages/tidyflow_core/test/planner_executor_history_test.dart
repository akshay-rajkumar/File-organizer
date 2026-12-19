import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tidyflow_core/tidyflow_core.dart';

import 'test_helpers.dart';

void main() {
  group('Planner, Executor, and HistoryStore', () {
    test('Planner builds dry-run plan without mutating filesystem and handles cold archive', () async {
      final now = DateTime.utc(2026, 12, 19, 12, 0);
      final fs = InMemoryFileSystemAdapter();
      fs.putFile(
        '/sandbox/old_notes.txt',
        utf8.encode('old'),
        modifiedAt: DateTime.utc(2026, 1, 15),
      );
      fs.putFile(
        '/sandbox/invoice_dec.pdf',
        utf8.encode('inv'),
        modifiedAt: now.subtract(const Duration(days: 1)),
      );
      fs.putFile(
        '/sandbox/partial.crdownload',
        utf8.encode('part'),
        modifiedAt: now.subtract(const Duration(days: 1)),
      );

      final config = RuleConfig.defaults().copyWith(coldArchiveDays: 90);
      final planner = Planner(fs: fs, config: config);

      final plan = await planner.buildPlan('/sandbox', now: now);

      expect(plan.moveCount, 2);
      expect(plan.archiveCount, 1);
      expect(plan.skipCount, 1);

      final archiveOp = plan.operations.firstWhere(
        (op) => op.sourcePath.endsWith('old_notes.txt'),
      );
      expect(archiveOp.action, OperationAction.archive);
      expect(archiveOp.destinationPath, '/sandbox/Archive/2026-01/old_notes.txt');

      final invoiceOp = plan.operations.firstWhere(
        (op) => op.sourcePath.endsWith('invoice_dec.pdf'),
      );
      expect(invoiceOp.destinationPath, '/sandbox/Finance/invoice_dec.pdf');

      // Nothing mutated during buildPlan
      expect(await fs.exists('/sandbox/old_notes.txt'), isTrue);
      expect(await fs.exists('/sandbox/Finance'), isFalse);
    });

    test('Executor executes selected operations, continues on error, and HistoryStore undoes cleanly', () async {
      final fs = InMemoryFileSystemAdapter();
      final dataDir = await Directory.systemTemp.createTemp('tidyflow_hist_');
      addTearDown(() => dataDir.delete(recursive: true));

      final modified = DateTime.utc(2026, 12, 10);
      fs.putFile('/sandbox/photo.jpg', utf8.encode('img'), modifiedAt: modified);
      fs.putFile('/sandbox/locked.pdf', utf8.encode('pdf'), modifiedAt: modified);
      fs.putFile('/sandbox/unselected.txt', utf8.encode('txt'), modifiedAt: modified);

      fs.failMoveForPaths.add('/sandbox/locked.pdf');

      final planner = Planner(fs: fs, config: RuleConfig.defaults());
      final plan = await planner.buildPlan(
        '/sandbox',
        now: DateTime.utc(2026, 12, 19),
      );

      final history = HistoryStore(dataDirectory: dataDir.path, fs: fs);
      final executor = Executor(fs: fs, historyStore: history);

      final batch = await executor.execute(
        plan,
        selectedSourcePaths: {'/sandbox/photo.jpg', '/sandbox/locked.pdf'},
      );

      expect(batch.successCount, 1);
      expect(batch.failureCount, 1);
      expect(await fs.exists('/sandbox/Images/photo.jpg'), isTrue);
      expect(await fs.exists('/sandbox/photo.jpg'), isFalse);
      // Unselected file untouched
      expect(await fs.exists('/sandbox/unselected.txt'), isTrue);

      // Put a new file at original photo.jpg path to verify collision-safe undo
      fs.putFile('/sandbox/photo.jpg', utf8.encode('new-photo'), modifiedAt: modified);

      final undoBatch = await history.undoLast();
      expect(undoBatch, isNotNull);
      expect(undoBatch!.successCount, 1);
      expect(await fs.exists(p.join('/sandbox', 'photo (restored 1).jpg')), isTrue);
      expect(await fs.exists('/sandbox/Images/photo.jpg'), isFalse);
      // Empty created directory removed
      expect(await fs.exists('/sandbox/Images'), isFalse);

      // Second undoLast returns null because latest batch was already undone
      expect(await history.undoLast(), isNull);
    });

    test('Cross-batch undo restores batches independently and preserves non-empty directories', () async {
      final fs = InMemoryFileSystemAdapter();
      final dataDir = await Directory.systemTemp.createTemp('tidyflow_cross_');
      addTearDown(() => dataDir.delete(recursive: true));

      final modified = DateTime.utc(2026, 12, 10);
      final now = DateTime.utc(2026, 12, 19);
      final planner = Planner(fs: fs, config: RuleConfig.defaults());
      final history = HistoryStore(dataDirectory: dataDir.path, fs: fs);
      final executor = Executor(fs: fs, historyStore: history);

      // Batch 1 moves first.txt -> Documents/first.txt (creates Documents/)
      fs.putFile('/sandbox/first.txt', utf8.encode('1'), modifiedAt: modified);
      final plan1 = await planner.buildPlan('/sandbox', now: now);
      final batch1 = await executor.execute(plan1);
      expect(batch1.createdDirectories, ['/sandbox/Documents']);

      // Batch 2 moves second.txt -> Documents/second.txt (Documents already exists)
      fs.putFile('/sandbox/second.txt', utf8.encode('2'), modifiedAt: modified);
      final plan2 = await planner.buildPlan('/sandbox', now: now);
      final batch2 = await executor.execute(plan2);
      expect(batch2.createdDirectories, isEmpty);

      // Undo Batch 1 first -> Documents/ must NOT be deleted because second.txt is still inside
      await history.undoBatch(batch1.batchId);
      expect(await fs.exists('/sandbox/first.txt'), isTrue);
      expect(await fs.exists('/sandbox/Documents'), isTrue);
      expect(await fs.exists('/sandbox/Documents/second.txt'), isTrue);

      // Undo remaining active batch (Batch 2) via undoLast()
      final undo2 = await history.undoLast();
      expect(undo2, isNotNull);
      expect(await fs.exists('/sandbox/second.txt'), isTrue);
      expect(await fs.exists('/sandbox/Documents/second.txt'), isFalse);
    });
  });
}
