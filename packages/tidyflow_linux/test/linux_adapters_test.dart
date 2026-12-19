import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tidyflow_linux/tidyflow_linux.dart';

void main() {
  group('XdgPaths', () {
    test('uses XDG_CONFIG_HOME and XDG_DATA_HOME when set', () {
      final paths = XdgPaths(environment: {
        'HOME': '/home/alice',
        'XDG_CONFIG_HOME': '/custom/config',
        'XDG_DATA_HOME': '/custom/data',
      });

      expect(paths.rulesFilePath, '/custom/config/tidyflow/rules.yaml');
      expect(paths.dataDir, '/custom/data/tidyflow');
      expect(paths.historyDir, '/custom/data/tidyflow/history');
      expect(paths.aiCacheFilePath, '/custom/data/tidyflow/ai_cache.json');
    });

    test('falls back to ~/.config and ~/.local/share', () {
      final paths = XdgPaths(environment: {'HOME': '/home/alice'});

      expect(paths.rulesFilePath, '/home/alice/.config/tidyflow/rules.yaml');
      expect(paths.dataDir, '/home/alice/.local/share/tidyflow');
    });
  });

  group('LinuxFileSystemAdapter', () {
    late Directory sandbox;

    setUp(() async {
      sandbox = Directory(
        '/tmp/tidyflow_sandbox/linux_test_${DateTime.now().microsecondsSinceEpoch}',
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
      await availableNotifier.notify('TidyFlow', 'Moved 3 files');
      expect(calls.length, 2);
      expect(calls.last, contains('notify-send'));

      final missingCalls = <String>[];
      final missingNotifier = LinuxNotifier(
        processRunner: (exec, args) async {
          missingCalls.add(exec);
          return ProcessResult(1, 1, '', '');
        },
      );
      await missingNotifier.notify('TidyFlow', 'Moved 3 files');
      expect(missingCalls, ['which']);
    });
  });
}
