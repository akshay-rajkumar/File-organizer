import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../bin/tidyflow.dart';

void main() {
  group('tidyflow CLI', () {
    late Directory sandbox;
    late Directory dataDir;

    setUp(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      sandbox = Directory('/tmp/tidyflow_sandbox/cli_test_$suffix');
      dataDir = Directory('/tmp/tidyflow_sandbox/cli_data_$suffix');
      await sandbox.create(recursive: true);
      await dataDir.create(recursive: true);
    });

    tearDown(() async {
      if (await sandbox.exists()) await sandbox.delete(recursive: true);
      if (await dataDir.exists()) await dataDir.delete(recursive: true);
    });

    test('plan, run --yes, history, and undo work end-to-end in sandbox', () async {
      final invoice = File(p.join(sandbox.path, 'march_invoice.pdf'));
      final photo = File(p.join(sandbox.path, 'vacation.png'));
      final tempFile = File(p.join(sandbox.path, 'video.crdownload'));
      await invoice.writeAsString('invoice content');
      await photo.writeAsString('png bytes');
      await tempFile.writeAsString('downloading');

      // Backdate modified time past default 5s safety age
      final oldTime = DateTime.now().subtract(const Duration(minutes: 5));
      await invoice.setLastModified(oldTime);
      await photo.setLastModified(oldTime);
      await tempFile.setLastModified(oldTime);

      // 1. Dry-run plan --json
      final planOut = StringBuffer();
      final planErr = StringBuffer();
      final runner = buildCliRunner(out: planOut, err: planErr);
      final planExit = await runner.run([
        'plan',
        '--dir',
        sandbox.path,
        '--data-dir',
        dataDir.path,
        '--json',
      ]);
      expect(planExit, 0);
      final planJson = jsonDecode(planOut.toString()) as Map<String, dynamic>;
      expect((planJson['operations'] as List).length, 3);
      expect(await invoice.exists(), isTrue);

      // 2. Run --yes --no-notify
      final runOut = StringBuffer();
      final runRunner = buildCliRunner(out: runOut, err: StringBuffer());
      final runExit = await runRunner.run([
        'run',
        '--dir',
        sandbox.path,
        '--data-dir',
        dataDir.path,
        '--yes',
        '--no-notify',
      ]);
      expect(runExit, 0);
      expect(await File(p.join(sandbox.path, 'Finance', 'march_invoice.pdf')).exists(), isTrue);
      expect(await File(p.join(sandbox.path, 'Images', 'vacation.png')).exists(), isTrue);
      expect(await tempFile.exists(), isTrue);

      // 3. History
      final histOut = StringBuffer();
      final histRunner = buildCliRunner(out: histOut, err: StringBuffer());
      final histExit = await histRunner.run([
        'history',
        '--data-dir',
        dataDir.path,
        '--json',
      ]);
      expect(histExit, 0);
      final histList = jsonDecode(histOut.toString()) as List;
      expect(histList.length, 1);

      // 4. Undo
      final undoOut = StringBuffer();
      final undoRunner = buildCliRunner(out: undoOut, err: StringBuffer());
      final undoExit = await undoRunner.run([
        'undo',
        '--data-dir',
        dataDir.path,
      ]);
      expect(undoExit, 0);
      expect(await invoice.exists(), isTrue);
      expect(await photo.exists(), isTrue);
      expect(await Directory(p.join(sandbox.path, 'Finance')).exists(), isFalse);
      expect(await Directory(p.join(sandbox.path, 'Images')).exists(), isFalse);
    });
  });
}
