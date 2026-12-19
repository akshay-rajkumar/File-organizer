import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tidyflow_core/tidyflow_core.dart';

import 'test_helpers.dart';

void main() {
  group('RuleEngine 3-tier pipeline', () {
    test('Tier 1 keyword rule takes precedence over Tier 2 extension rule', () async {
      final engine = RuleEngine();
      final config = RuleConfig.defaults();
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/acme_invoice_2026.pdf',
        name: 'acme_invoice_2026.pdf',
        extension: 'pdf',
        sizeBytes: 1024,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final result = await engine.classify(entry, config);
      expect(result.category, 'Finance');
      expect(result.usedAi, isFalse);
    });

    test('Tier 2 matches extension when no keyword rule matches', () async {
      final engine = RuleEngine();
      final config = RuleConfig.defaults();
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/holiday_photo.png',
        name: 'holiday_photo.png',
        extension: 'png',
        sizeBytes: 2048,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final result = await engine.classify(entry, config);
      expect(result.category, 'Images');
      expect(result.usedAi, isFalse);
    });

    test('falls back to Others for unknown extension when AI is disabled', () async {
      final engine = RuleEngine();
      final config = RuleConfig.defaults();
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/data.xyz',
        name: 'data.xyz',
        extension: 'xyz',
        sizeBytes: 512,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final result = await engine.classify(entry, config, useAi: true);
      expect(result.category, 'Others');
      expect(result.usedAi, isFalse);
    });

    test('Tier 3 AI classifies vaguely named document, sanitizes output, and caches', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile(
        '/tmp/tidyflow_sandbox/scan_001.pdf',
        utf8.encode('Electricity Bill Invoice Total \$42.00'),
        textSnippet: 'Electricity Bill Invoice Total \$42.00',
      );

      final tempDir = await Directory.systemTemp.createTemp('tidyflow_ai_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      var httpCallCount = 0;
      final client = MockClient((request) async {
        httpCallCount++;
        return http.Response(
          jsonEncode({
            'response': jsonEncode({
              'category': '../../Finance',
              'suggestedFilename': '../evil/path/electric_bill_2026.exe',
              'confidence': 0.91,
            }),
          }),
          200,
        );
      });

      final classifier = AiClassifier(
        fs: fs,
        httpClient: client,
        cacheFilePath: '${tempDir.path}/ai_cache.json',
      );
      final engine = RuleEngine(aiClassifier: classifier);
      final config = RuleConfig.defaults(
        aiConfig: const AiConfig(
          enabled: true,
          allowAutoRename: true,
          timeoutMs: 2000,
        ),
      );

      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/scan_001.pdf',
        name: 'scan_001.pdf',
        extension: 'pdf',
        sizeBytes: 38,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final result1 = await engine.classify(entry, config, useAi: true);
      expect(result1.usedAi, isTrue);
      expect(result1.category, 'Finance');
      // Preserves original .pdf extension and strips path traversal
      expect(result1.targetFilename, 'electric_bill_2026.pdf');
      expect(httpCallCount, 1);

      // Second call uses local cache without hitting Ollama again
      final result2 = await engine.classify(entry, config, useAi: true);
      expect(result2.usedAi, isTrue);
      expect(httpCallCount, 1);
    });

    test('Tier 3 AI timeout falls back cleanly to extension category or Others', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile('/tmp/tidyflow_sandbox/untitled.txt', utf8.encode('notes'));

      final client = MockClient((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response('{}', 200);
      });

      final classifier = AiClassifier(fs: fs, httpClient: client);
      final engine = RuleEngine(aiClassifier: classifier);
      final config = RuleConfig.defaults(
        aiConfig: const AiConfig(enabled: true, timeoutMs: 20),
      );

      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/untitled.txt',
        name: 'untitled.txt',
        extension: 'txt',
        sizeBytes: 5,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final result = await engine.classify(entry, config, useAi: true);
      expect(result.usedAi, isFalse);
      expect(result.category, 'Documents');
    });

    test('Tier 3 does NOT trigger for clearly named documents', () async {
      final fs = InMemoryFileSystemAdapter();
      var called = false;
      final client = MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      });

      final engine = RuleEngine(
        aiClassifier: AiClassifier(fs: fs, httpClient: client),
      );
      final config = RuleConfig.defaults(
        aiConfig: const AiConfig(enabled: true),
      );
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/quarterly_architecture_notes.pdf',
        name: 'quarterly_architecture_notes.pdf',
        extension: 'pdf',
        sizeBytes: 500,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final result = await engine.classify(entry, config, useAi: true);
      expect(called, isFalse);
      expect(result.category, 'Documents');
    });

    test('Tier 3 malformed Ollama JSON falls back cleanly without crashing', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile('/tmp/tidyflow_sandbox/document(1).pdf', utf8.encode('binary'));

      final client = MockClient((_) async {
        return http.Response('{"response": "not-valid-json{{{"}', 200);
      });

      final engine = RuleEngine(
        aiClassifier: AiClassifier(fs: fs, httpClient: client),
      );
      final config = RuleConfig.defaults(
        aiConfig: const AiConfig(enabled: true),
      );
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/document(1).pdf',
        name: 'document(1).pdf',
        extension: 'pdf',
        sizeBytes: 6,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final result = await engine.classify(entry, config, useAi: true);
      expect(result.usedAi, isFalse);
      expect(result.category, 'Documents');
    });
  });
}
