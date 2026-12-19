import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tidyflow_cli/env_secret_store.dart';
import 'package:tidyflow_core/tidyflow_core.dart';

import '../bin/tidyflow.dart';

void main() {
  group('tidyflow CLI', () {
    late Directory sandbox;
    late Directory dataDir;
    late Directory configDir;

    setUp(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      sandbox = Directory('/tmp/tidyflow_sandbox/cli_test_$suffix');
      dataDir = Directory('/tmp/tidyflow_sandbox/cli_data_$suffix');
      configDir = Directory('/tmp/tidyflow_sandbox/cli_cfg_$suffix');
      await sandbox.create(recursive: true);
      await dataDir.create(recursive: true);
      await configDir.create(recursive: true);
    });

    tearDown(() async {
      if (await sandbox.exists()) await sandbox.delete(recursive: true);
      if (await dataDir.exists()) await dataDir.delete(recursive: true);
      if (await configDir.exists()) await configDir.delete(recursive: true);
    });

    test('init, scan --dry-run, scan, undo --list, and undo work end-to-end', () async {
      final rulesPath = p.join(configDir.path, 'rules.yaml');
      final initOut = StringBuffer();
      final initExit = await buildCliRunner(out: initOut, err: StringBuffer())
          .run(['init', '--config', rulesPath]);
      expect(initExit, 0);
      expect(await File(rulesPath).exists(), isTrue);

      final invoice = File(p.join(sandbox.path, 'march_invoice.pdf'));
      final photo = File(p.join(sandbox.path, 'vacation.png'));
      final tempFile = File(p.join(sandbox.path, 'video.crdownload'));
      await invoice.writeAsString('invoice content');
      await photo.writeAsString('png bytes');
      await tempFile.writeAsString('downloading');

      final oldTime = DateTime.now().subtract(const Duration(minutes: 5));
      await invoice.setLastModified(oldTime);
      await photo.setLastModified(oldTime);
      await tempFile.setLastModified(oldTime);

      // 1. scan --dry-run prints formatted table and does not move files
      final dryOut = StringBuffer();
      final dryExit = await buildCliRunner(out: dryOut, err: StringBuffer()).run([
        'scan',
        sandbox.path,
        '--dry-run',
        '--config',
        rulesPath,
        '--data-dir',
        dataDir.path,
      ]);
      expect(dryExit, 0);
      expect(dryOut.toString(), contains('File'));
      expect(dryOut.toString(), contains('Action'));
      expect(dryOut.toString(), contains('Destination'));
      expect(dryOut.toString(), contains('Reason'));
      expect(await invoice.exists(), isTrue);

      // 2. scan (execute) moves files and records batch
      final scanOut = StringBuffer();
      final scanExit = await buildCliRunner(out: scanOut, err: StringBuffer()).run([
        'scan',
        sandbox.path,
        '--config',
        rulesPath,
        '--data-dir',
        dataDir.path,
        '--no-notify',
      ]);
      expect(scanExit, 0);
      expect(scanOut.toString(), contains('Batch ID (for undo):'));
      expect(await File(p.join(sandbox.path, 'Finance', 'march_invoice.pdf')).exists(), isTrue);
      expect(await File(p.join(sandbox.path, 'Images', 'vacation.png')).exists(), isTrue);
      expect(await tempFile.exists(), isTrue);

      // 3. undo --list
      final listOut = StringBuffer();
      final listExit = await buildCliRunner(out: listOut, err: StringBuffer()).run([
        'undo',
        '--list',
        '--data-dir',
        dataDir.path,
        '--json',
      ]);
      expect(listExit, 0);
      final histList = jsonDecode(listOut.toString()) as List;
      expect(histList.length, 1);

      // 4. undo restores exact initial state
      final undoOut = StringBuffer();
      final undoExit = await buildCliRunner(out: undoOut, err: StringBuffer()).run([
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

    test('watch subcommand is completely removed', () {
      final runner = buildCliRunner(out: StringBuffer(), err: StringBuffer());
      expect(runner.commands.containsKey('watch'), isFalse);
      expect(runner.commands.keys, containsAll(['init', 'scan', 'undo']));
    });

    test('EnvSecretStore reads TIDYFLOW_API_KEY and provider-specific env vars', () async {
      final specificOnly = EnvSecretStore(environment: {
        'GEMINI_API_KEY': 'gem-secret',
        'OPENAI_API_KEY': 'openai-secret',
        'GROQ_API_KEY': 'groq-secret',
      });
      expect(await specificOnly.readApiKey(AiProvider.ollama), isNull);
      expect(await specificOnly.readApiKey(AiProvider.gemini), 'gem-secret');
      expect(await specificOnly.readApiKey(AiProvider.openai), 'openai-secret');
      expect(await specificOnly.readApiKey(AiProvider.groq), 'groq-secret');

      final genericOverride = EnvSecretStore(environment: {
        'TIDYFLOW_API_KEY': 'override-secret',
        'GEMINI_API_KEY': 'gem-secret',
      });
      expect(
        await genericOverride.readApiKey(AiProvider.gemini),
        'override-secret',
      );
      expect(
        await genericOverride.readApiKey(AiProvider.custom),
        'override-secret',
      );
    });

    test('scan accepts --provider option cleanly in dry-run mode', () async {
      final sample = File(p.join(sandbox.path, 'notes.txt'));
      await sample.writeAsString('hello');
      await sample.setLastModified(
        DateTime.now().subtract(const Duration(minutes: 5)),
      );

      final out = StringBuffer();
      final exitCode = await buildCliRunner(out: out, err: StringBuffer()).run([
        'scan',
        sandbox.path,
        '--dry-run',
        '--ai',
        '--provider',
        'gemini',
        '--data-dir',
        dataDir.path,
      ]);
      expect(exitCode, 0);
      expect(out.toString(), contains('notes.txt'));
    });
  });
}
