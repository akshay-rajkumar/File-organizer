import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tidyflow_core/tidyflow_core.dart';
import 'package:watcher/watcher.dart';

void main() {
  group('FolderWatcher', () {
    test('debounces ADD event, checks size stability, organizes file, and ignores subdirectories', () async {
      final sandboxRoot = Directory('/tmp/tidyflow_sandbox/watcher_test_${DateTime.now().microsecondsSinceEpoch}');
      await sandboxRoot.create(recursive: true);
      final dataDir = Directory('${sandboxRoot.path}_data');
      await dataDir.create(recursive: true);

      addTearDown(() async {
        if (await sandboxRoot.exists()) await sandboxRoot.delete(recursive: true);
        if (await dataDir.exists()) await dataDir.delete(recursive: true);
      });

      final fs = _LocalSimpleFs();
      final config = RuleConfig.defaults().copyWith(minFileAgeSeconds: 0);
      final planner = Planner(fs: fs, config: config);
      final history = HistoryStore(dataDirectory: dataDir.path, fs: fs);
      final executor = Executor(fs: fs, historyStore: history);

      final eventsController = StreamController<WatchEvent>.broadcast();
      final fakeWatcher = _FakeDirectoryWatcher(
        sandboxRoot.path,
        eventsController.stream,
      );

      final watcher = FolderWatcher(
        targetDirectory: sandboxRoot.path,
        planner: planner,
        executor: executor,
        debounceDuration: const Duration(milliseconds: 60),
        stabilityCheckInterval: const Duration(milliseconds: 60),
        watcherFactory: (_) => fakeWatcher,
      );

      await watcher.start();
      addTearDown(() => watcher.dispose());

      final batchFuture = watcher.batches.first;

      final filePath = p.join(sandboxRoot.path, 'notes.txt');
      await File(filePath).writeAsString('hello tidyflow');

      // Emit subdirectory event (must be ignored)
      eventsController.add(
        WatchEvent(ChangeType.ADD, p.join(sandboxRoot.path, 'Subdir', 'ignored.txt')),
      );
      // Emit rapid ADD + MODIFY for top-level file
      eventsController.add(WatchEvent(ChangeType.ADD, filePath));
      eventsController.add(WatchEvent(ChangeType.MODIFY, filePath));

      final batch = await batchFuture.timeout(const Duration(seconds: 3));
      expect(batch.successCount, 1);
      expect(
        await File(p.join(sandboxRoot.path, 'Documents', 'notes.txt')).exists(),
        isTrue,
      );
      expect(await File(filePath).exists(), isFalse);
      await eventsController.close();
    });
  });
}

class _FakeDirectoryWatcher implements DirectoryWatcher {
  _FakeDirectoryWatcher(this.directory, this.events);

  @override
  final String directory;

  @override
  String get path => directory;

  @override
  final Stream<WatchEvent> events;

  @override
  bool get isReady => true;

  @override
  Future<void> get ready => Future.value();
}

class _LocalSimpleFs implements FileSystemAdapter {
  @override
  Future<void> deleteEmptyDirectory(String path) async {
    final dir = Directory(path);
    if (await dir.exists() && await dir.list().isEmpty) {
      await dir.delete();
    }
  }

  @override
  Future<void> ensureDirectory(String path) async {
    await Directory(path).create(recursive: true);
  }

  @override
  Future<bool> exists(String path) => FileSystemEntity.type(path)
      .then((t) => t != FileSystemEntityType.notFound);

  @override
  Future<String?> extractTextSnippet(String path, {int maxChars = 800}) async =>
      null;

  @override
  Future<bool> isDirectoryEmpty(String path) =>
      Directory(path).list().isEmpty;

  @override
  Future<List<FileEntry>> listTopLevelFiles(String directoryPath) async {
    final list = <FileEntry>[];
    await for (final entity in Directory(directoryPath).list(followLinks: false)) {
      if (entity is! File) continue;
      final stat = await entity.stat();
      final name = p.basename(entity.path);
      final dotIdx = name.lastIndexOf('.');
      final ext = (dotIdx > 0 && dotIdx < name.length - 1)
          ? name.substring(dotIdx + 1).toLowerCase()
          : '';
      list.add(
        FileEntry(
          path: entity.path,
          name: name,
          extension: ext,
          sizeBytes: stat.size,
          modifiedAt: stat.modified.toUtc(),
          isSymlink: false,
          isHidden: name.startsWith('.'),
        ),
      );
    }
    return list;
  }

  @override
  Future<void> moveFile(String sourcePath, String destinationPath) async {
    await ensureDirectory(p.dirname(destinationPath));
    await File(sourcePath).rename(destinationPath);
  }

  @override
  Future<Stream<List<int>>> openRead(String path) async =>
      File(path).openRead();
}
