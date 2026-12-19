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

  group('Cloud OpenAI-compatible AI providers (BYOK)', () {
    test('Gemini/OpenAI/Groq OpenAI-compatible response parses fenced JSON and strips snippets by default', () async {
      for (final provider in [
        AiProvider.gemini,
        AiProvider.openai,
        AiProvider.groq,
      ]) {
        final fs = InMemoryFileSystemAdapter();
        const privateText = 'CONFIDENTIAL_SALARY_DETAILS_99999';
        fs.putFile(
          '/tmp/tidyflow_sandbox/scan_002.pdf',
          utf8.encode(privateText),
          textSnippet: privateText,
        );

        final secretStore = InMemorySecretStore();
        await secretStore.writeApiKey(provider, 'test-key-${provider.name}');

        late Map<String, String> capturedHeaders;
        late Map<String, dynamic> capturedBody;
        late Uri capturedUri;

        final client = MockClient((request) async {
          capturedUri = request.url;
          capturedHeaders = request.headers;
          capturedBody =
              jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content':
                        '```json\n{"category": "../Taxes", "suggested_name": "annual_tax_return.exe", "confidence": 0.94}\n```',
                  },
                },
              ],
            }),
            200,
          );
        });

        final classifier = AiClassifier(
          fs: fs,
          secretStore: secretStore,
          httpClient: client,
        );
        final engine = RuleEngine(aiClassifier: classifier);
        final config = RuleConfig.defaults(
          aiConfig: AiConfig(
            enabled: true,
            provider: provider,
            allowAutoRename: true,
            sendFileSnippetsToCloud: false,
          ),
        );

        final entry = FileEntry(
          path: '/tmp/tidyflow_sandbox/scan_002.pdf',
          name: 'scan_002.pdf',
          extension: 'pdf',
          sizeBytes: 31,
          modifiedAt: DateTime.utc(2026, 12, 1),
          isSymlink: false,
          isHidden: false,
        );

        final result = await engine.classify(entry, config, useAi: true);
        expect(result.usedAi, isTrue);
        expect(result.category, 'Taxes');
        expect(result.targetFilename, 'annual_tax_return.pdf');
        expect(capturedUri.toString(), '${provider.defaultEndpoint}/chat/completions');
        expect(
          capturedHeaders['Authorization'],
          'Bearer test-key-${provider.name}',
        );
        expect(capturedBody['model'], provider.defaultModel);
        expect(capturedBody['temperature'], 0.1);
        expect(capturedBody['response_format'], {'type': 'json_object'});

        // Privacy guarantee: snippet was NOT sent when sendFileSnippetsToCloud is false
        final promptJson = jsonEncode(capturedBody['messages']);
        expect(promptJson, isNot(contains(privateText)));
        expect(promptJson, isNot(contains('ContentSnippet')));
      }
    });

    test('sendFileSnippetsToCloud: true includes text snippet in cloud payload', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile(
        '/tmp/tidyflow_sandbox/document(1).txt',
        utf8.encode('Quarterly Budget Report'),
        textSnippet: 'Quarterly Budget Report',
      );
      final secretStore = InMemorySecretStore();
      await secretStore.writeApiKey(AiProvider.openai, 'sk-openai-key');

      late String capturedPayload;
      final client = MockClient((request) async {
        capturedPayload = request.body;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': '{"category": "Finance", "suggested_name": null, "confidence": 0.88}',
                },
              },
            ],
          }),
          200,
        );
      });

      final classifier = AiClassifier(
        fs: fs,
        secretStore: secretStore,
        httpClient: client,
      );
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/document(1).txt',
        name: 'document(1).txt',
        extension: 'txt',
        sizeBytes: 23,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final suggestion = await classifier.classify(
        entry,
        const AiConfig(
          enabled: true,
          provider: AiProvider.openai,
          sendFileSnippetsToCloud: true,
        ),
        allowedCategories: const ['Documents', 'Finance', 'Others'],
      );
      expect(suggestion?.category, 'Finance');
      expect(capturedPayload, contains('Quarterly Budget Report'));
    });

    test('handles missing key, HTTP 401 invalidKey, HTTP 429 rateLimited, and timeouts cleanly', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile('/tmp/tidyflow_sandbox/scan_003.pdf', utf8.encode('hello'));
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/scan_003.pdf',
        name: 'scan_003.pdf',
        extension: 'pdf',
        sizeBytes: 5,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      // 1. Missing API key
      final emptySecrets = InMemorySecretStore();
      final missingClassifier = AiClassifier(
        fs: fs,
        secretStore: emptySecrets,
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      final missingHealth = await missingClassifier.testConnection(
        const AiConfig(enabled: true, provider: AiProvider.gemini),
      );
      expect(missingHealth.state, AiConnectionState.missingKey);

      final engineMissing = RuleEngine(aiClassifier: missingClassifier);
      final fallbackMissing = await engineMissing.classify(
        entry,
        RuleConfig.defaults(
          aiConfig: const AiConfig(enabled: true, provider: AiProvider.gemini),
        ),
        useAi: true,
      );
      expect(fallbackMissing.usedAi, isFalse);
      expect(fallbackMissing.category, 'Documents');

      // 2. HTTP 401 -> invalidKey + fallback
      final secrets = InMemorySecretStore();
      const rawSecret = 'bad-secret-value';
      await secrets.writeApiKey(AiProvider.groq, rawSecret);

      final invalidClassifier = AiClassifier(
        fs: fs,
        secretStore: secrets,
        httpClient: MockClient((_) async => http.Response('Unauthorized', 401)),
      );
      final invalidHealth = await invalidClassifier.testConnection(
        const AiConfig(enabled: true, provider: AiProvider.groq),
      );
      expect(invalidHealth.state, AiConnectionState.invalidKey);
      expect(invalidHealth.message, contains('401'));
      expect(invalidHealth.message, isNot(contains(rawSecret)));

      final fallback401 = await RuleEngine(aiClassifier: invalidClassifier).classify(
        entry,
        RuleConfig.defaults(
          aiConfig: const AiConfig(enabled: true, provider: AiProvider.groq),
        ),
        useAi: true,
      );
      expect(fallback401.usedAi, isFalse);
      expect(fallback401.category, 'Documents');

      // 3. HTTP 429 -> rateLimited + fallback
      final rateLimitClassifier = AiClassifier(
        fs: fs,
        secretStore: secrets,
        httpClient: MockClient((_) async => http.Response('Rate limited', 429)),
      );
      final rateHealth = await rateLimitClassifier.testConnection(
        const AiConfig(enabled: true, provider: AiProvider.groq),
      );
      expect(rateHealth.state, AiConnectionState.rateLimited);
      expect(rateHealth.message, contains('429'));

      final fallback429 = await RuleEngine(aiClassifier: rateLimitClassifier).classify(
        entry,
        RuleConfig.defaults(
          aiConfig: const AiConfig(enabled: true, provider: AiProvider.groq),
        ),
        useAi: true,
      );
      expect(fallback429.usedAi, isFalse);
      expect(fallback429.category, 'Documents');

      // 4. Timeout -> offline + fallback
      final timeoutClassifier = AiClassifier(
        fs: fs,
        secretStore: secrets,
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 800));
          return http.Response('{}', 200);
        }),
      );
      final timeoutHealth = await timeoutClassifier.testConnection(
        const AiConfig(enabled: true, provider: AiProvider.groq, timeoutMs: 500),
      );
      expect(timeoutHealth.state, AiConnectionState.offline);
    });

    test('cache key includes provider and model so switching providers does not reuse stale entries', () async {
      final fs = InMemoryFileSystemAdapter();
      fs.putFile('/tmp/tidyflow_sandbox/untitled.pdf', utf8.encode('data'));
      final tempDir = await Directory.systemTemp.createTemp('tidyflow_cloud_cache_');
      addTearDown(() => tempDir.delete(recursive: true));

      final secretStore = InMemorySecretStore();
      await secretStore.writeApiKey(AiProvider.gemini, 'gem-key');
      await secretStore.writeApiKey(AiProvider.groq, 'groq-key');

      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final model = body['model'] as String;
        final cat = model.contains('gemini') ? 'Design' : 'Research';
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': '{"category": "$cat", "suggested_name": null, "confidence": 0.9}',
                },
              },
            ],
          }),
          200,
        );
      });

      final classifier = AiClassifier(
        fs: fs,
        secretStore: secretStore,
        httpClient: client,
        cacheFilePath: '${tempDir.path}/ai_cache.json',
      );
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/untitled.pdf',
        name: 'untitled.pdf',
        extension: 'pdf',
        sizeBytes: 4,
        modifiedAt: DateTime.utc(2026, 12, 1),
        isSymlink: false,
        isHidden: false,
      );

      final res1 = await classifier.classify(
        entry,
        const AiConfig(enabled: true, provider: AiProvider.gemini),
        allowedCategories: const ['Design', 'Research'],
      );
      final res2 = await classifier.classify(
        entry,
        const AiConfig(enabled: true, provider: AiProvider.groq),
        allowedCategories: const ['Design', 'Research'],
      );
      // Re-running gemini hits cache
      final res3 = await classifier.classify(
        entry,
        const AiConfig(enabled: true, provider: AiProvider.gemini),
        allowedCategories: const ['Design', 'Research'],
      );

      expect(res1?.category, 'Design');
      expect(res2?.category, 'Research');
      expect(res3?.category, 'Design');
      expect(calls, 2);
    });
  });
}
