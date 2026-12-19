import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/ai_suggestion.dart';
import '../models/file_entry.dart';
import '../models/rule_config.dart';
import '../ports/file_system_adapter.dart';

class AiClassifier {
  AiClassifier({
    required this.fs,
    http.Client? httpClient,
    this.cacheFilePath,
  }) : _httpClient = httpClient ?? http.Client();

  final FileSystemAdapter fs;
  final http.Client _httpClient;
  final String? cacheFilePath;

  Map<String, dynamic>? _memoryCache;

  Future<AiSuggestion?> classify(
    FileEntry entry,
    AiConfig config, {
    required List<String> allowedCategories,
  }) async {
    if (!config.enabled) return null;

    final snippet = await fs.extractTextSnippet(entry.path, maxChars: 800);
    final cacheKey = _buildCacheKey(entry, snippet ?? '', config.model);

    final cached = await _readFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final uri = _buildGenerateUri(config.endpoint);
    if (uri == null) return null;

    final systemPrompt =
        'You are a local file organizer. Choose the best concise folder category '
        'from: ${allowedCategories.join(', ')}, or propose a single clean PascalCase '
        'folder name if none fits. Optionally suggest a clean descriptive filename '
        'keeping the original extension. Respond strictly as JSON with keys: '
        '"category" (string), "suggestedFilename" (string or null), "confidence" (number 0..1).';

    final userPrompt = StringBuffer()
      ..writeln('Filename: ${entry.name}')
      ..writeln('Extension: ${entry.extension}')
      ..writeln('SizeBytes: ${entry.sizeBytes}');
    if (snippet != null && snippet.trim().isNotEmpty) {
      userPrompt.writeln('ContentSnippet:\n$snippet');
    }

    try {
      final response = await _httpClient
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
          .timeout(Duration(milliseconds: config.timeoutMs));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;

      Map<String, dynamic> payload;
      final rawInner = decoded['response'];
      if (rawInner is String) {
        final innerDecoded = jsonDecode(rawInner);
        if (innerDecoded is! Map<String, dynamic>) return null;
        payload = innerDecoded;
      } else if (rawInner is Map<String, dynamic>) {
        payload = rawInner;
      } else if (decoded.containsKey('category')) {
        payload = decoded;
      } else {
        return null;
      }

      final sanitizedCategory = sanitizeCategory(
        payload['category']?.toString() ?? '',
      );
      final sanitizedFilename = sanitizeFilename(
        payload['suggestedFilename']?.toString(),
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
      return null;
    } on SocketException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Uri? _buildGenerateUri(String endpoint) {
    final trimmed = endpoint.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return null;
    return Uri.tryParse('$trimmed/api/generate');
  }

  static String _buildCacheKey(
    FileEntry entry,
    String snippet,
    String model,
  ) {
    final raw = '$model|${entry.name}|${entry.sizeBytes}|$snippet';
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

  /// Sanitizes an AI-suggested filename, preserves [originalExtension], strips
  /// traversal chars, and enforces max length of 80 characters.
  static String? sanitizeFilename(
    String? raw, {
    required String originalName,
    required String originalExtension,
  }) {
    if (raw == null) return null;
    var cleaned = raw.replaceAll('\x00', '').trim();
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
        .replaceAll(RegExp(r'[\r\n\t<>:"|?*]'), '')
        .trim();

    // Prevent hidden filenames.
    cleaned = cleaned.replaceFirst(RegExp(r'^\.+'), '').trim();
    if (cleaned.isEmpty) return null;

    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return null;
    }

    final extWithDot =
        originalExtension.isNotEmpty ? '.${originalExtension.toLowerCase()}' : '';

    var stem = p.basenameWithoutExtension(cleaned).trim();
    if (stem.isEmpty) {
      stem = p.basenameWithoutExtension(originalName);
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
