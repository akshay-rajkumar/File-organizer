import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/ai_health_status.dart';
import '../models/ai_suggestion.dart';
import '../models/file_entry.dart';
import '../models/rule_config.dart';
import '../ports/file_system_adapter.dart';
import '../ports/secret_store_port.dart';

class AiClassifier {
  AiClassifier({
    required this.fs,
    this.secretStore,
    http.Client? httpClient,
    this.cacheFilePath,
  }) : _httpClient = httpClient ?? http.Client();

  final FileSystemAdapter fs;
  final SecretStorePort? secretStore;
  final http.Client _httpClient;
  final String? cacheFilePath;

  Map<String, dynamic>? _memoryCache;
  AiHealthStatus? _lastHealthStatus;

  /// Latest health/error state observed during [testConnection] or [classify].
  AiHealthStatus? get lastHealthStatus => _lastHealthStatus;

  Future<String?> _resolveApiKey(
    AiConfig config, {
    String? overrideApiKey,
  }) async {
    if (!config.provider.requiresApiKey) return null;
    final override = overrideApiKey?.trim();
    if (override != null && override.isNotEmpty) {
      return override;
    }
    try {
      final stored = await secretStore?.readApiKey(config.provider);
      final trimmed = stored?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } on SecretStoreException catch (e) {
      _lastHealthStatus = AiHealthStatus(
        state: AiConnectionState.missingKey,
        message: e.message,
      );
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<AiHealthStatus> testConnection(
    AiConfig config, {
    String? apiKey,
  }) async {
    final timeout = Duration(milliseconds: config.timeoutMs.clamp(1, 60000));

    if (config.provider == AiProvider.ollama) {
      final uri = _buildEndpointUri(config.endpoint, '/api/tags');
      if (uri == null) {
        return _recordHealth(
          const AiHealthStatus(
            state: AiConnectionState.offline,
            message: 'Invalid Ollama endpoint URL',
          ),
        );
      }

      final sw = Stopwatch()..start();
      try {
        final response = await _httpClient.get(uri).timeout(timeout);
        sw.stop();
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return _recordHealth(
            AiHealthStatus(
              state: AiConnectionState.connected,
              message: 'Connected · ${sw.elapsedMilliseconds} ms',
              latencyMs: sw.elapsedMilliseconds,
              statusCode: response.statusCode,
            ),
          );
        }
        return _recordHealth(
          AiHealthStatus(
            state: AiConnectionState.offline,
            message: 'Ollama HTTP ${response.statusCode}',
            statusCode: response.statusCode,
          ),
        );
      } on TimeoutException {
        return _recordHealth(
          AiHealthStatus(
            state: AiConnectionState.offline,
            message: 'Ollama timed out (${config.timeoutMs} ms)',
          ),
        );
      } on SocketException {
        return _recordHealth(
          AiHealthStatus(
            state: AiConnectionState.offline,
            message: 'Ollama offline at ${config.endpoint}',
          ),
        );
      } on http.ClientException {
        return _recordHealth(
          AiHealthStatus(
            state: AiConnectionState.offline,
            message: 'Ollama unreachable',
          ),
        );
      } catch (_) {
        return _recordHealth(
          const AiHealthStatus(
            state: AiConnectionState.offline,
            message: 'Ollama connection failed',
          ),
        );
      }
    }

    // Cloud OpenAI-compatible providers (Gemini, OpenAI, Groq, OpenRouter, Custom)
    String? resolvedKey;
    try {
      final override = apiKey?.trim();
      if (override != null && override.isNotEmpty) {
        resolvedKey = override;
      } else {
        resolvedKey = (await secretStore?.readApiKey(config.provider))?.trim();
      }
    } on SecretStoreException catch (e) {
      return _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.missingKey,
          message: e.message,
        ),
      );
    }

    if (resolvedKey == null || resolvedKey.isEmpty) {
      return _recordHealth(
        const AiHealthStatus(
          state: AiConnectionState.missingKey,
          message: 'API key missing',
        ),
      );
    }

    final modelsUri = _buildEndpointUri(config.endpoint, '/models');
    if (modelsUri == null) {
      return _recordHealth(
        const AiHealthStatus(
          state: AiConnectionState.offline,
          message: 'Invalid endpoint URL',
        ),
      );
    }

    final headers = <String, String>{
      'Authorization': 'Bearer $resolvedKey',
      'Content-Type': 'application/json',
    };

    final sw = Stopwatch()..start();
    try {
      var response =
          await _httpClient.get(modelsUri, headers: headers).timeout(timeout);
      if (response.statusCode == 404 || response.statusCode == 405) {
        final chatUri =
            _buildEndpointUri(config.endpoint, '/chat/completions');
        if (chatUri != null) {
          response = await _httpClient
              .post(
                chatUri,
                headers: headers,
                body: jsonEncode({
                  'model': config.model,
                  'temperature': 0.0,
                  'max_tokens': 1,
                  'messages': const [
                    {'role': 'user', 'content': 'ping'},
                  ],
                }),
              )
              .timeout(timeout);
        }
      }
      sw.stop();
      return _recordHealth(_mapCloudStatus(response.statusCode, sw.elapsedMilliseconds, config.provider));
    } on TimeoutException {
      return _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.offline,
          message: 'Connection timed out (${config.timeoutMs} ms)',
        ),
      );
    } on SocketException {
      return _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.offline,
          message: '${config.provider.shortLabel} endpoint unreachable',
        ),
      );
    } on http.ClientException {
      return _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.offline,
          message: '${config.provider.shortLabel} request failed',
        ),
      );
    } catch (_) {
      return _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.offline,
          message: '${config.provider.shortLabel} connection error',
        ),
      );
    }
  }

  AiHealthStatus _mapCloudStatus(
    int statusCode,
    int latencyMs,
    AiProvider provider,
  ) {
    if (statusCode >= 200 && statusCode < 300) {
      return AiHealthStatus(
        state: AiConnectionState.connected,
        message: 'Connected · $latencyMs ms',
        latencyMs: latencyMs,
        statusCode: statusCode,
      );
    }
    if (statusCode == 401 || statusCode == 403) {
      return AiHealthStatus(
        state: AiConnectionState.invalidKey,
        message: 'Invalid API key ($statusCode)',
        statusCode: statusCode,
      );
    }
    if (statusCode == 429) {
      return const AiHealthStatus(
        state: AiConnectionState.rateLimited,
        message: 'Rate limited (429)',
        statusCode: 429,
      );
    }
    return AiHealthStatus(
      state: AiConnectionState.offline,
      message: '${provider.shortLabel} HTTP $statusCode',
      statusCode: statusCode,
    );
  }

  AiHealthStatus _recordHealth(AiHealthStatus status) {
    _lastHealthStatus = status;
    return status;
  }

  Future<AiSuggestion?> classify(
    FileEntry entry,
    AiConfig config, {
    required List<String> allowedCategories,
    String? apiKey,
  }) async {
    if (!config.enabled) return null;

    final shouldIncludeSnippet =
        config.provider == AiProvider.ollama || config.sendFileSnippetsToCloud;
    final snippet = shouldIncludeSnippet
        ? await fs.extractTextSnippet(entry.path, maxChars: 800)
        : null;

    final cacheKey = _buildCacheKey(
      entry: entry,
      snippet: snippet ?? '',
      provider: config.provider,
      model: config.model,
    );

    final cached = await _readFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final systemPrompt =
        'You are a file organizer. Choose the best concise folder category '
        'from: ${allowedCategories.join(', ')}, or propose a single clean PascalCase '
        'folder name if none fits. Optionally suggest a clean descriptive filename '
        'keeping the original extension. Respond strictly as JSON with keys: '
        '"category" (string), "suggested_name" (string or null), "confidence" (number 0..1).';

    final userPrompt = StringBuffer()
      ..writeln('Filename: ${entry.name}')
      ..writeln('Extension: ${entry.extension}')
      ..writeln('SizeBytes: ${entry.sizeBytes}');
    if (shouldIncludeSnippet &&
        snippet != null &&
        snippet.trim().isNotEmpty) {
      userPrompt.writeln('ContentSnippet:\n$snippet');
    }

    try {
      final timeout = Duration(milliseconds: config.timeoutMs.clamp(1, 60000));
      final http.Response response;
      final sw = Stopwatch()..start();

      if (config.provider == AiProvider.ollama) {
        final uri = _buildEndpointUri(config.endpoint, '/api/generate');
        if (uri == null) return null;
        response = await _httpClient
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'model': config.model,
                'system': systemPrompt,
                'prompt': userPrompt.toString(),
                'stream': false,
                'format': 'json',
              }),
            )
            .timeout(timeout);
      } else {
        final resolvedKey =
            await _resolveApiKey(config, overrideApiKey: apiKey);
        if (resolvedKey == null || resolvedKey.isEmpty) {
          _recordHealth(
            const AiHealthStatus(
              state: AiConnectionState.missingKey,
              message: 'API key missing',
            ),
          );
          return null;
        }
        final uri = _buildEndpointUri(config.endpoint, '/chat/completions');
        if (uri == null) return null;
        response = await _httpClient
            .post(
              uri,
              headers: {
                'Authorization': 'Bearer $resolvedKey',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'model': config.model,
                'temperature': 0.1,
                'response_format': const {'type': 'json_object'},
                'messages': [
                  {'role': 'system', 'content': systemPrompt},
                  {'role': 'user', 'content': userPrompt.toString()},
                ],
              }),
            )
            .timeout(timeout);
      }
      sw.stop();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (config.provider != AiProvider.ollama) {
          _recordHealth(
            _mapCloudStatus(
              response.statusCode,
              sw.elapsedMilliseconds,
              config.provider,
            ),
          );
        } else {
          _recordHealth(
            AiHealthStatus(
              state: AiConnectionState.offline,
              message: 'Ollama HTTP ${response.statusCode}',
              statusCode: response.statusCode,
            ),
          );
        }
        return null;
      }

      final payload = _extractJsonPayload(
        response.body,
        provider: config.provider,
      );
      if (payload == null) return null;

      _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.connected,
          message: 'Connected · ${sw.elapsedMilliseconds} ms',
          latencyMs: sw.elapsedMilliseconds,
          statusCode: response.statusCode,
        ),
      );

      final sanitizedCategory = sanitizeCategory(
        payload['category']?.toString() ?? '',
      );
      final rawSuggested = payload['suggested_name'] ?? payload['suggestedFilename'];
      final sanitizedFilename = sanitizeFilename(
        rawSuggested?.toString(),
        originalName: entry.name,
        originalExtension: entry.extension,
      );
      final confidence = ((payload['confidence'] as num?) ?? 0.5)
          .toDouble()
          .clamp(0.0, 1.0);

      final suggestion = AiSuggestion(
        category: sanitizedCategory,
        suggestedFilename: sanitizedFilename,
        confidence: confidence,
      );

      await _writeToCache(cacheKey, suggestion);
      return suggestion;
    } on TimeoutException {
      _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.offline,
          message: 'Timed out (${config.timeoutMs} ms)',
        ),
      );
      return null;
    } on SocketException {
      _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.offline,
          message: '${config.provider.shortLabel} unreachable',
        ),
      );
      return null;
    } on http.ClientException {
      _recordHealth(
        AiHealthStatus(
          state: AiConnectionState.offline,
          message: '${config.provider.shortLabel} request error',
        ),
      );
      return null;
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _extractJsonPayload(
    String rawBody, {
    required AiProvider provider,
  }) {
    final decoded = jsonDecode(rawBody);
    if (decoded is! Map<String, dynamic>) return null;

    if (provider == AiProvider.ollama) {
      final rawInner = decoded['response'];
      if (rawInner is String) {
        return _decodePossiblyFencedJson(rawInner);
      }
      if (rawInner is Map<String, dynamic>) {
        return rawInner;
      }
      if (decoded.containsKey('category')) {
        return decoded;
      }
      return null;
    }

    // OpenAI-compatible response shape:
    // {"choices": [{"message": {"content": "{\"category\": ...}"}}]}
    final choices = decoded['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map) {
        final message = first['message'];
        if (message is Map) {
          final content = message['content'];
          if (content is String) {
            return _decodePossiblyFencedJson(content);
          }
          if (content is Map<String, dynamic>) {
            return content;
          }
          if (content is Map) {
            return Map<String, dynamic>.from(content);
          }
        }
      }
    }

    if (decoded.containsKey('category')) {
      return decoded;
    }
    return null;
  }

  static Map<String, dynamic>? _decodePossiblyFencedJson(String raw) {
    final text = stripMarkdownCodeFences(raw);
    if (text.isEmpty) return null;

    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } on FormatException {
      // Attempt extracting outermost JSON object if extra prose surrounded it.
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start >= 0 && end > start) {
        final slice = text.substring(start, end + 1);
        final decoded = jsonDecode(slice);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
      rethrow;
    }
  }

  /// Strips ```json ... ``` or ``` ... ``` markdown wrappers around JSON.
  static String stripMarkdownCodeFences(String raw) {
    var text = raw.trim();
    final fenceMatch = RegExp(
      r'^```(?:json)?\s*\r?\n?([\s\S]*?)\r?\n?```$',
      caseSensitive: false,
    ).firstMatch(text);
    if (fenceMatch != null) {
      text = fenceMatch.group(1)?.trim() ?? '';
    } else if (text.startsWith('```')) {
      text = text
          .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }
    return text;
  }

  static Uri? _buildEndpointUri(String endpoint, String suffix) {
    final trimmed = endpoint.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return null;
    final cleanSuffix = suffix.startsWith('/') ? suffix : '/$suffix';
    if (trimmed.endsWith(cleanSuffix)) {
      return Uri.tryParse(trimmed);
    }
    return Uri.tryParse('$trimmed$cleanSuffix');
  }

  static String _buildCacheKey({
    required FileEntry entry,
    required String snippet,
    required AiProvider provider,
    required String model,
  }) {
    final raw =
        '${provider.name}|$model|${entry.name}|${entry.sizeBytes}|$snippet';
    return sha256.convert(utf8.encode(raw)).toString();
  }

  /// Strips path traversal sequences, separators, control characters, and
  /// caps length so AI output can never escape the target directory.
  static String sanitizeCategory(String raw) {
    var cleaned = raw
        .replaceAll('\x00', '')
        .replaceAll('..', '')
        .replaceAll('/', ' ')
        .replaceAll('\\', ' ')
        .replaceAll(RegExp(r'[\r\n\t<>:"|?*]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.startsWith('.')) {
      cleaned = cleaned.replaceFirst(RegExp(r'^\.+'), '').trim();
    }
    if (cleaned.length > 40) {
      cleaned = cleaned.substring(0, 40).trim();
    }
    return cleaned.isEmpty ? 'Others' : cleaned;
  }

  /// Sanitizes a regular or AI-suggested filename for FAT32 / Android FUSE /
  /// POSIX storage by stripping control chars (`0x00–0x1F`, `0x7F`), path
  /// separators, traversal sequences, illegal chars (`<>:"|?*`), and trailing
  /// dots/spaces while preserving the extension cleanly.
  static String sanitizeStorageFilename(String raw) {
    var cleaned = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '').trim();
    if (cleaned.isEmpty) return 'renamed_file';

    final segments = cleaned
        .split(RegExp(r'[/\\]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s != '.' && s != '..')
        .toList();
    cleaned = segments.isEmpty ? 'renamed_file' : segments.last;

    cleaned = cleaned
        .replaceAll('..', '')
        .replaceAll(RegExp(r'[<>:"|?*]'), '_')
        .replaceFirst(RegExp(r'^\.+'), '')
        .replaceAll(RegExp(r'[\s.]+$'), '')
        .trim();

    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return 'renamed_file';
    }

    final dotIndex = cleaned.lastIndexOf('.');
    if (dotIndex > 0 && dotIndex < cleaned.length - 1) {
      final stem = cleaned
          .substring(0, dotIndex)
          .replaceAll(RegExp(r'[\s.]+$'), '')
          .trim();
      final ext = cleaned
          .substring(dotIndex + 1)
          .replaceAll(RegExp(r'[\s.]+$'), '')
          .trim();
      if (stem.isNotEmpty && ext.isNotEmpty) {
        return '$stem.$ext';
      }
      if (stem.isNotEmpty) return stem;
    }
    return cleaned;
  }

  /// Sanitizes an AI-suggested filename, preserves [originalExtension], strips
  /// traversal chars, and enforces max length of 80 characters.
  static String? sanitizeFilename(
    String? raw, {
    required String originalName,
    required String originalExtension,
  }) {
    if (raw == null) return null;
    var cleaned = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '').trim();
    if (cleaned.isEmpty) return null;

    // If the model included directory segments, take only the final non-empty segment.
    final segments = cleaned
        .split(RegExp(r'[/\\]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s != '.' && s != '..')
        .toList();
    if (segments.isEmpty) return null;
    cleaned = segments.last;

    cleaned = cleaned
        .replaceAll('..', '')
        .replaceAll(RegExp(r'[<>:"|?*]'), '')
        .replaceAll(RegExp(r'[\s.]+$'), '')
        .trim();

    // Prevent hidden filenames.
    cleaned = cleaned.replaceFirst(RegExp(r'^\.+'), '').trim();
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return null;
    }

    final extWithDot =
        originalExtension.isNotEmpty ? '.${originalExtension.toLowerCase()}' : '';

    var stem = p.basenameWithoutExtension(cleaned)
        .replaceAll(RegExp(r'[\s.]+$'), '')
        .trim();
    if (stem.isEmpty) {
      stem = p.basenameWithoutExtension(originalName)
          .replaceAll(RegExp(r'[\s.]+$'), '')
          .trim();
    }

    final maxStemLength = (80 - extWithDot.length).clamp(1, 80);
    if (stem.length > maxStemLength) {
      stem = stem.substring(0, maxStemLength).trim();
    }
    if (stem.isEmpty) return null;

    final result = '$stem$extWithDot';
    return result.length > 80 ? result.substring(0, 80) : result;
  }

  Future<AiSuggestion?> _readFromCache(String key) async {
    final cache = await _loadCache();
    final entry = cache[key];
    if (entry is Map<String, dynamic>) {
      return AiSuggestion.fromJson(entry);
    }
    if (entry is Map) {
      return AiSuggestion.fromJson(Map<String, dynamic>.from(entry));
    }
    return null;
  }

  Future<void> _writeToCache(String key, AiSuggestion suggestion) async {
    final cache = await _loadCache();
    cache[key] = suggestion.toJson();
    final path = cacheFilePath;
    if (path == null) return;
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsString(const JsonEncoder.withIndent('  ').convert(cache));
    } catch (_) {
      // Cache persistence is best-effort.
    }
  }

  Future<Map<String, dynamic>> _loadCache() async {
    if (_memoryCache != null) return _memoryCache!;
    final path = cacheFilePath;
    if (path == null) {
      _memoryCache = <String, dynamic>{};
      return _memoryCache!;
    }
    try {
      final file = File(path);
      if (!await file.exists()) {
        _memoryCache = <String, dynamic>{};
        return _memoryCache!;
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _memoryCache = Map<String, dynamic>.from(decoded);
      } else {
        _memoryCache = <String, dynamic>{};
      }
    } catch (_) {
      _memoryCache = <String, dynamic>{};
    }
    return _memoryCache!;
  }
}
