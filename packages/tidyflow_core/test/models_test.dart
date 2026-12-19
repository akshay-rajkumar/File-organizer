import 'dart:convert';

import 'package:test/test.dart';
import 'package:tidyflow_core/tidyflow_core.dart';

void main() {
  group('Models JSON & YAML serialization', () {
    test('FileEntry round-trips through JSON', () {
      final entry = FileEntry(
        path: '/tmp/tidyflow_sandbox/report.pdf',
        name: 'report.pdf',
        extension: 'pdf',
        sizeBytes: 2048,
        modifiedAt: DateTime.utc(2026, 12, 1, 10, 30),
        isSymlink: false,
        isHidden: false,
      );

      final decoded = FileEntry.fromJson(
        jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>,
      );
      expect(decoded, equals(entry));
    });

    test('RuleConfig parses YAML and round-trips JSON', () {
      const yaml = '''
min_file_age_seconds: 10
ignore_hidden_files: true
ignore_symlinks: false
cold_archive_days: 90
ignored_extensions:
  - crdownload
  - part
extension_categories:
  Documents:
    - pdf
    - txt
keyword_rules:
  - pattern: "(invoice|receipt)"
    target_category: "Finance"
    priority: 100
ai_config:
  enabled: true
  provider: "gemini"
  endpoint: "https://generativelanguage.googleapis.com/v1beta/openai"
  model: "gemini-3.5-flash-lite"
  allow_auto_rename: true
  send_file_snippets_to_cloud: false
  timeout_ms: 5000
''';
      final config = RuleConfig.fromYaml(yaml);
      expect(config.minFileAgeSeconds, 10);
      expect(config.ignoreHiddenFiles, isTrue);
      expect(config.ignoreSymlinks, isFalse);
      expect(config.coldArchiveDays, 90);
      expect(config.ignoredExtensions, ['crdownload', 'part']);
      expect(config.extensionCategories['Documents'], ['pdf', 'txt']);
      expect(config.keywordRules.single.targetCategory, 'Finance');
      expect(config.keywordRules.single.priority, 100);
      expect(config.aiConfig.enabled, isTrue);
      expect(config.aiConfig.provider, AiProvider.gemini);
      expect(config.aiConfig.model, 'gemini-3.5-flash-lite');
      expect(config.aiConfig.allowAutoRename, isTrue);
      expect(config.aiConfig.sendFileSnippetsToCloud, isFalse);
      expect(config.aiConfig.timeoutMs, 5000);

      final fromRoundTripYaml = RuleConfig.fromYaml(config.toYamlString());
      expect(fromRoundTripYaml.coldArchiveDays, 90);
      expect(fromRoundTripYaml.aiConfig, config.aiConfig);
    });

    test('RuleConfig never stores or exports API keys in JSON or YAML', () {
      const secretToken = 'sk-test-super-secret-token-999';
      final config = RuleConfig.fromJson({
        'extensionCategories': {'Documents': ['pdf']},
        'keywordRules': const [],
        'aiConfig': {
          'enabled': true,
          'provider': 'openai',
          'apiKey': secretToken,
          'api_key': secretToken,
        },
      });

      final jsonStr = jsonEncode(config.toJson());
      final yamlStr = config.toYamlString();
      expect(jsonStr, isNot(contains(secretToken)));
      expect(jsonStr, isNot(contains('apiKey')));
      expect(yamlStr, isNot(contains(secretToken)));
      expect(yamlStr, isNot(contains('api_key')));
      expect(config.aiConfig.provider, AiProvider.openai);
      expect(config.aiConfig.endpoint, AiProvider.openai.defaultEndpoint);
      expect(config.aiConfig.model, AiProvider.openai.defaultModel);
    });

    test('ExecutionPlan computes summary counts accurately', () {
      final plan = ExecutionPlan(
        planId: 'plan-1',
        targetDirectory: '/tmp/tidyflow_sandbox',
        createdAt: DateTime.utc(2026, 12, 1),
        operations: const [
          MoveOperation(
            sourcePath: '/a/1.pdf',
            destinationPath: '/a/Documents/1.pdf',
            category: 'Documents',
            action: OperationAction.move,
            reason: 'ext',
          ),
          MoveOperation(
            sourcePath: '/a/2.pdf',
            destinationPath: '/a/Archive/2025-01/2.pdf',
            category: 'Archive/2025-01',
            action: OperationAction.archive,
            reason: 'old',
          ),
          MoveOperation(
            sourcePath: '/a/3.pdf',
            destinationPath: '/a/Duplicates/3.pdf',
            category: 'Duplicates',
            action: OperationAction.moveDuplicate,
            reason: 'dup',
            fileHash: 'abc',
          ),
          MoveOperation(
            sourcePath: '/a/.env',
            destinationPath: '/a/.env',
            category: 'Skipped',
            action: OperationAction.skip,
            reason: 'hidden',
          ),
        ],
      );

      expect(plan.moveCount, 2);
      expect(plan.archiveCount, 1);
      expect(plan.duplicateCount, 1);
      expect(plan.skipCount, 1);
      expect(plan.actionableOperations.length, 3);

      final decoded = ExecutionPlan.fromJson(plan.toJson());
      expect(decoded.planId, 'plan-1');
      expect(decoded.operations.length, 4);
    });

    test('BatchLog and AiSuggestion round-trip JSON', () {
      final log = BatchLog(
        batchId: 'b-1',
        executedAt: DateTime.utc(2026, 12, 1),
        targetDirectory: '/tmp/tidyflow_sandbox',
        moves: const [
          ExecutedMove(
            sourcePath: '/a/1.txt',
            destinationPath: '/a/Documents/1.txt',
            succeeded: true,
          ),
          ExecutedMove(
            sourcePath: '/a/2.txt',
            destinationPath: '/a/Documents/2.txt',
            succeeded: false,
            errorMessage: 'locked',
          ),
        ],
        createdDirectories: const ['/a/Documents'],
      );
      final decodedLog = BatchLog.fromJson(log.toJson());
      expect(decodedLog.successCount, 1);
      expect(decodedLog.failureCount, 1);
      expect(decodedLog.createdDirectories, ['/a/Documents']);

      const suggestion = AiSuggestion(
        category: 'Finance',
        suggestedFilename: 'invoice_acme.pdf',
        confidence: 0.92,
      );
      expect(AiSuggestion.fromJson(suggestion.toJson()), suggestion);
    });
  });
}
