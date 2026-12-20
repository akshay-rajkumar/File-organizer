import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tidyflow_core/tidyflow_core.dart';

import 'test_helpers.dart';

class _NativeHashInMemoryFs extends InMemoryFileSystemAdapter
    implements NativeHashFileSystemAdapter {
  int nativeHashCallCount = 0;
  int openReadCallCount = 0;

  @override
  Future<Stream<List<int>>> openRead(String path) {
    openReadCallCount++;
    return super.openRead(path);
  }

  @override
  Future<String?> computeSha256(String path) async {
    nativeHashCallCount++;
    // Use fixed synthetic digest per unique content in memory via super.openRead
    final stream = await super.openRead(path);
    final chunks = await stream.toList();
    final bytes = [for (final c in chunks) ...c];
    // Simple deterministic hex marker verifying native path was called instead
    // of DuplicateDetector calling openRead directly.
    return bytes.length == 4 ? 'abcd1234' : 'deadbeef_${bytes.length}';
  }
}

void main() {
  group('VirtualPath SAF handling', () {
    const safRoot = 'saf::Y29udGVudDovL3RyZWUvcHJpbWFyeSUzQURvd25sb2Fk';

    test('join, normalize, dirname, basename, and relativeSegments handle saf:: roots cleanly', () {
      expect(VirtualPath.isVirtual(safRoot), isTrue);
      expect(VirtualPath.isVirtual('/home/user/Downloads'), isFalse);

      final filePath = VirtualPath.join(safRoot, 'Archive', '2026-12', 'doc.pdf');
      expect(filePath, '$safRoot/Archive/2026-12/doc.pdf');
      expect(VirtualPath.dirname(filePath), '$safRoot/Archive/2026-12');
      expect(VirtualPath.basename(filePath), 'doc.pdf');
      expect(VirtualPath.dirname('$safRoot/doc.pdf'), safRoot);

      expect(
        VirtualPath.relativeSegments('$safRoot/Archive/2026-12', from: safRoot),
        ['Archive', '2026-12'],
      );
      expect(
        VirtualPath.normalize('$safRoot/Archive/../Documents/./file.txt'),
        '$safRoot/Documents/file.txt',
      );
    });

    test('DuplicateDetector uses NativeHashFileSystemAdapter.computeSha256 when implemented', () async {
      final fs = _NativeHashInMemoryFs();
      const safRootHandle = 'saf::dGVzdF9zYWZfdHJlZQ==';
      fs.putFile('$safRootHandle/a.pdf', utf8.encode('1234'));
      fs.putFile('$safRootHandle/b.pdf', utf8.encode('5678'));

      final detector = DuplicateDetector(fs);
      final plan = await Planner(fs: fs, config: RuleConfig.defaults(), duplicateDetector: detector)
          .buildPlan(safRootHandle, now: DateTime.utc(2026, 12, 19));

      expect(fs.nativeHashCallCount, 2);
      expect(fs.openReadCallCount, 0);
      expect(plan.duplicateCount, 1);
      expect(plan.operations.any((o) => o.destinationPath == '$safRootHandle/Duplicates/b.pdf'), isTrue);
    });

    test('Full Planner -> Executor -> HistoryStore undo flow works on saf:: handle', () async {
      final fs = InMemoryFileSystemAdapter();
      final tempDir = await Directory.systemTemp.createTemp('tidyflow_saf_hist_');
      addTearDown(() => tempDir.delete(recursive: true));

      fs.putFile('$safRoot/march_invoice.pdf', utf8.encode('invoice-bytes'));
      fs.putFile('$safRoot/march_invoice_copy.pdf', utf8.encode('invoice-bytes'));
      fs.putFile(
        '$safRoot/old_notes.txt',
        utf8.encode('old'),
        modifiedAt: DateTime.utc(2025, 1, 15),
      );

      final config = RuleConfig.defaults().copyWith(coldArchiveDays: 90);
      final planner = Planner(fs: fs, config: config);
      final plan = await planner.buildPlan(
        safRoot,
        now: DateTime.utc(2026, 12, 19),
      );

      expect(plan.moveCount, 2);
      expect(plan.archiveCount, 1);
      expect(plan.duplicateCount, 1);

      final history = HistoryStore(dataDirectory: tempDir.path, fs: fs);
      final executor = Executor(fs: fs, historyStore: history);
      final batch = await executor.execute(plan);

      expect(batch.successCount, 3);
      expect(batch.failureCount, 0);
      expect(await fs.exists('$safRoot/Finance/march_invoice.pdf'), isTrue);
      expect(await fs.exists('$safRoot/Duplicates/march_invoice_copy.pdf'), isTrue);
      expect(await fs.exists('$safRoot/Archive/2025-01/old_notes.txt'), isTrue);
      expect(
        batch.createdDirectories,
        containsAll([
          '$safRoot/Finance',
          '$safRoot/Duplicates',
          '$safRoot/Archive',
          '$safRoot/Archive/2025-01',
        ]),
      );

      final undoLog = await history.undoLast();
      expect(undoLog, isNotNull);
      expect(undoLog!.successCount, 3);
      expect(await fs.exists('$safRoot/march_invoice.pdf'), isTrue);
      expect(await fs.exists('$safRoot/march_invoice_copy.pdf'), isTrue);
      expect(await fs.exists('$safRoot/old_notes.txt'), isTrue);
      expect(await fs.exists('$safRoot/Finance'), isFalse);
      expect(await fs.exists('$safRoot/Archive'), isFalse);
    });
  });
}
