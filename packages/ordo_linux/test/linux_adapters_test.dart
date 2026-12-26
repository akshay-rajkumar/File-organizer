import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ordo_core/ordo_core.dart';
import 'package:ordo_linux/ordo_linux.dart';

void main() {
  group('XdgPaths', () {
    test('uses XDG_CONFIG_HOME and XDG_DATA_HOME when set', () {
      final paths = XdgPaths(environment: {
        'HOME': '/home/alice',
        'XDG_CONFIG_HOME': '/custom/config',
        'XDG_DATA_HOME': '/custom/data',
      });

      expect(paths.rulesFilePath, '/custom/config/ordo/rules.yaml');
      expect(paths.dataDir, '/custom/data/ordo');
      expect(paths.historyDir, '/custom/data/ordo/history');
      expect(paths.aiCacheFilePath, '/custom/data/ordo/ai_cache.json');
    });

    test('falls back to ~/.config and ~/.local/share', () {
      final paths = XdgPaths(environment: {'HOME': '/home/alice'});

      expect(paths.rulesFilePath, '/home/alice/.config/ordo/rules.yaml');
      expect(paths.dataDir, '/home/alice/.local/share/ordo');
    });
  });

  group('LinuxFileSystemAdapter', () {
    late Directory sandbox;

    setUp(() async {
      sandbox = Directory(
        '/tmp/ordo_sandbox/linux_test_${DateTime.now().microsecondsSinceEpoch}',
      );
      await sandbox.create(recursive: true);
    });

    tearDown(() async {
      if (await sandbox.exists()) {
        await sandbox.delete(recursive: true);
      }
    });

    test('lists top-level files, hidden files, and symlinks while ignoring subdirs', () async {
      await File(p.join(sandbox.path, 'doc.pdf')).writeAsString('pdf-data');
      await File(p.join(sandbox.path, '.hidden')).writeAsString('secret');
      await Directory(p.join(sandbox.path, 'Subfolder')).create();
      await Link(p.join(sandbox.path, 'link.txt'))
          .create(p.join(sandbox.path, 'doc.pdf'));

      final adapter = LinuxFileSystemAdapter();
      final entries = await adapter.listTopLevelFiles(sandbox.path);
      final byName = {for (final e in entries) e.name: e};

      expect(byName.keys, containsAll(['doc.pdf', '.hidden', 'link.txt']));
      expect(byName.containsKey('Subfolder'), isFalse);
      expect(byName['doc.pdf']!.extension, 'pdf');
      expect(byName['doc.pdf']!.isHidden, isFalse);
      expect(byName['.hidden']!.isHidden, isTrue);
      expect(byName['.hidden']!.extension, '');
      expect(byName['link.txt']!.isSymlink, isTrue);
    });

    test('falls back to copy-verify-delete on EXDEV (errno 18)', () async {
      final src = File(p.join(sandbox.path, 'big.txt'));
      await src.writeAsString('cross-device-payload-1234567890');
      final destPath = p.join(sandbox.path, 'Documents', 'big.txt');

      final adapter = LinuxFileSystemAdapter(
        renameFileFn: (_, __) async {
          throw const FileSystemException(
            'Invalid cross-device link',
            '',
            OSError('Invalid cross-device link', 18),
          );
        },
      );

      await adapter.moveFile(src.path, destPath);
      expect(await src.exists(), isFalse);
      expect(await File(destPath).readAsString(), 'cross-device-payload-1234567890');
    });

    test('extractTextSnippet reads UTF-8 plain text truncated to maxChars', () async {
      final file = File(p.join(sandbox.path, 'note.txt'));
      await file.writeAsString('Hello world! ' * 100);

      final adapter = LinuxFileSystemAdapter();
      final snippet = await adapter.extractTextSnippet(file.path, maxChars: 25);
      expect(snippet, isNotNull);
      expect(snippet!.length, 25);
    });

    test('extractTextSnippet handles missing pdftotext gracefully', () async {
      final pdf = File(p.join(sandbox.path, 'scan.pdf'));
      await pdf.writeAsString('%PDF-1.4 fake');

      final adapter = LinuxFileSystemAdapter(
        processRunner: (exec, args) async {
          return ProcessResult(1, 1, '', 'not found');
        },
      );
      expect(await adapter.extractTextSnippet(pdf.path), isNull);
    });
  });

  group('LinuxNotifier', () {
    test('calls notify-send when available and silently no-ops when missing', () async {
      final calls = <String>[];
      final availableNotifier = LinuxNotifier(
        processRunner: (exec, args) async {
          calls.add('$exec ${args.join(' ')}');
          return ProcessResult(1, 0, '/usr/bin/notify-send', '');
        },
      );
      await availableNotifier.notify('Ordo', 'Moved 3 files');
      expect(calls.length, 2);
      expect(calls.last, contains('notify-send'));

      final missingCalls = <String>[];
      final missingNotifier = LinuxNotifier(
        processRunner: (exec, args) async {
          missingCalls.add(exec);
          return ProcessResult(1, 1, '', '');
        },
      );
      await missingNotifier.notify('Ordo', 'Moved 3 files');
      expect(missingCalls, ['which']);
    });
  });

  group('LinuxStorageTools & LinuxCleanerScanner', () {
    test('parses df -B1 storage stats and rejects invalid output safely', () async {
      final tools = LinuxStorageTools(
        processRunner: (exec, args) async {
          expect(exec, 'df');
          expect(args.take(2), ['-B1', '--output=size,used,avail']);
          return ProcessResult(
            0,
            0,
            '     1B-blocks         Used       Avail\n  100000000000  42000000000 58000000000\n',
            '',
          );
        },
      );
      final stats = await tools.getStorageStats('/tmp');
      expect(stats, isNotNull);
      expect(stats!.totalBytes, 100000000000);
      expect(stats.usedBytes, 42000000000);
      expect(stats.availableBytes, 58000000000);

      expect(LinuxStorageTools.parseDfOutput('invalid'), isNull);
    });

    test('revealInFileManager invokes detached xdg-open on parent directory', () async {
      final dir = Directory('/tmp/ordo_sandbox/reveal_${DateTime.now().microsecondsSinceEpoch}');
      await dir.create(recursive: true);
      final file = File('${dir.path}/sample.pdf');
      await file.writeAsString('hi');
      addTearDown(() => dir.delete(recursive: true));

      String? launchedExec;
      List<String>? launchedArgs;
      final tools = LinuxStorageTools(
        detachedStarter: (exec, args, {mode = ProcessStartMode.detached}) async {
          launchedExec = exec;
          launchedArgs = args;
          return Process.start('true', const []);
        },
      );

      final ok = await tools.revealInFileManager(file.path);
      expect(ok, isTrue);
      expect(launchedExec, 'xdg-open');
      expect(launchedArgs, [dir.path]);
    });

    test('LinuxCleanerScanner scans isolated home safely with Keep-Oldest duplicates', () async {
      final home = Directory('/tmp/ordo_sandbox/linux_scan_${DateTime.now().microsecondsSinceEpoch}');
      await home.create(recursive: true);
      addTearDown(() => home.delete(recursive: true));

      final downloads = Directory('${home.path}/Downloads')..createSync(recursive: true);
      final docs = Directory('${home.path}/Documents')..createSync(recursive: true);
      Directory('${home.path}/Downloads/SubEmpty').createSync(recursive: true);
      Directory('${home.path}/Desktop').createSync(recursive: true);

      final oldTime = DateTime.utc(2026, 12, 10, 12);
      final olderCopy = File('${downloads.path}/manual.pdf')
        ..writeAsBytesSync(List<int>.filled(4096, 3))
        ..setLastModifiedSync(oldTime);
      final newerCopy = File('${docs.path}/manual_copy.pdf')
        ..writeAsBytesSync(List<int>.filled(4096, 3))
        ..setLastModifiedSync(oldTime.add(const Duration(hours: 2)));
      File('${downloads.path}/package.deb')
        ..writeAsBytesSync(List<int>.filled(512, 9))
        ..setLastModifiedSync(oldTime);
      File('${downloads.path}/old_log.tmp')
        ..writeAsBytesSync(List<int>.filled(256, 1))
        ..setLastModifiedSync(oldTime);
      File('${docs.path}/big_archive.iso')
        ..writeAsBytesSync(List<int>.filled(2 * 1024 * 1024, 2))
        ..setLastModifiedSync(oldTime);
      final recentFile = File('${downloads.path}/active.tmp')
        ..writeAsBytesSync(List<int>.filled(256, 4));
      expect(recentFile.existsSync(), isTrue);

      final sshDir = Directory('${home.path}/.ssh')..createSync();
      File('${sshDir.path}/id_ed25519')
        ..writeAsStringSync('secret')
        ..setLastModifiedSync(oldTime);

      final trashDir = Directory('${home.path}/.local/share/Trash/files')..createSync(recursive: true);
      File('${trashDir.path}/deleted.txt')
        ..writeAsStringSync('old trash')
        ..setLastModifiedSync(oldTime);

      final result = await LinuxCleanerScanner().scan(
        homeDir: home.path,
        largeFileThresholdBytes: 1024 * 1024,
      );

      expect(result.junkItems.map((e) => e.name), ['old_log.tmp']);
      expect(result.installerItems.map((e) => e.name), ['package.deb']);
      expect(result.emptyFolders.map((e) => e.name), ['SubEmpty']); // Desktop preserved
      expect(result.duplicateGroups, hasLength(1));
      expect(result.duplicateGroups.single.files.first.path, olderCopy.path);
      expect(result.duplicateGroups.single.files.last.path, newerCopy.path);
      expect(result.largeFiles.map((e) => e.name), ['big_archive.iso']);
      expect(result.cacheBuckets[LinuxCacheAndTrashScanner.bucketTrash]?.single.name, 'deleted.txt');
    });
  });
}
