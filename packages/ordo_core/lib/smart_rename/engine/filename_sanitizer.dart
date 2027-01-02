import '../models/smart_rename_models.dart';

class FilenameSanitizer {
  const FilenameSanitizer();

  static final RegExp _invalidChars = RegExp(r'[\\/:*?"<>|\x00-\x1F\x7F]+');
  static final RegExp _redundantVersionSuffix =
      RegExp(r'\(\s*\d+\s*\)$|\s+copy(?:\s+\d+)?$', caseSensitive: false);
  static final Set<String> _fillerWords = {
    'img',
    'dsc',
    'pxl',
    'mvimg',
    'vid',
    'scr',
    'screenshot',
    'screen',
    'scan',
    'scanned',
    'camscanner',
    'adobe',
    'document',
    'doc',
    'file',
    'untitled',
    'new',
    'copy',
    'final',
    'draft',
    'edited',
    'whatsapp',
    'image',
    'photo',
    'picture',
    'wa',
  };

  static const Set<String> _protectedTechTokens = {
    'c++',
    'c#',
    'f#',
    '.net',
  };

  static const Set<String> _preservedUppercaseAcronyms = {
    'C++',
    'C#',
    'F#',
    'SQL',
    'DBMS',
    'HTML',
    'CSS',
    'API',
    'REST',
    'NPTEL',
    'CTF',
    'AI',
    'ML',
    'OS',
    'UI',
    'UX',
    'PDF',
    'HTTP',
    'HTTPS',
    'JSON',
    'XML',
    'CSV',
    'SDK',
    'JDK',
    'CPU',
    'GPU',
    'RAM',
    'OOP',
    'DSA',
    'CN',
    'TOC',
    'CGPA',
    'UPI',
    'PNR',
    'IT',
    'CS',
  };

  /// Normalizes a raw extension like `"pdf"` or `".PDF"` to lowercase `".pdf"`.
  static String normalizeExtension(String extension) {
    final trimmed = extension.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.startsWith('.')
        ? trimmed.toLowerCase()
        : '.${trimmed.toLowerCase()}';
  }

  static String formatDate(DateTime date, DateFormatPreference format) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return switch (format) {
      DateFormatPreference.isoYyyyMmDd => '$y-$m-$d',
      DateFormatPreference.yyyyMm => '$y-$m',
      DateFormatPreference.ddMmYyyy => '$d-$m-$y',
      DateFormatPreference.none => '',
    };
  }

  /// Cleans arbitrary heading/filename tokens into safe OS filename tokens.
  List<String> tokenizeAndClean(
    String raw, {
    bool stripFillers = true,
  }) {
    if (raw.trim().isEmpty) return const [];
    var text = raw.replaceAll(_redundantVersionSuffix, ' ');
    text = text.replaceAll(_invalidChars, ' ');
    text = text.replaceAll(RegExp(r'[_\-]+'), ' ');
    // Strip leading/trailing punctuation from tokens while preserving Unicode letters/digits.
    final rawParts = text.split(RegExp(r'\s+'));
    final tokens = <String>[];
    for (final part in rawParts) {
      final unwrapped = part.replaceAll(
        RegExp(r'''^[\(\[\{"',;:]+|[\)\]\}"',;:]+$'''),
        '',
      );
      final unwrappedLower = unwrapped.toLowerCase();
      String cleaned;
      if (_protectedTechTokens.contains(unwrappedLower)) {
        cleaned = switch (unwrappedLower) {
          'c++' => 'C++',
          'c#' => 'C#',
          'f#' => 'F#',
          '.net' => 'DotNet',
          _ => unwrapped,
        };
      } else {
        cleaned = part.replaceAll(
          RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true),
          '',
        );
      }
      if (cleaned.isEmpty) continue;
      final lower = cleaned.toLowerCase();
      if (stripFillers && _fillerWords.contains(lower)) continue;
      if (tokens.isNotEmpty && tokens.last.toLowerCase() == lower) continue;
      tokens.add(cleaned);
    }
    return tokens;
  }

  String formatTokens(
    List<String> tokens, {
    required SeparatorStyle separator,
    required CapitalizationStyle capitalization,
    required int maxLength,
    String fallback = 'Renamed_File',
  }) {
    final sep = separator.char;
    final cleanTokens = tokens
        .map((t) => t.replaceAll(_invalidChars, '').trim())
        .where((t) => t.isNotEmpty)
        .toList();

    if (cleanTokens.isEmpty) {
      return _enforceLength(fallback, maxLength, sep);
    }

    final formatted = <String>[];
    for (var i = 0; i < cleanTokens.length; i++) {
      final token = cleanTokens[i];
      // Preserve date-like tokens verbatim (e.g. 2026-03-14 or 2026-03).
      if (RegExp(r'^\d{2,4}(?:-\d{2}){1,2}$').hasMatch(token)) {
        formatted.add(token);
        continue;
      }
      formatted.add(_applyCase(token, capitalization, isFirst: i == 0));
    }

    final joined = formatted.join(sep);
    final sanitized = joined
        .replaceAll(_invalidChars, '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();

    if (sanitized.isEmpty) {
      return _enforceLength(fallback, maxLength, sep);
    }
    return _enforceLength(sanitized, maxLength, sep);
  }

  String buildFullFileName({
    required String baseName,
    required String originalExtension,
    int maxBaseLength = 48,
    SeparatorStyle separator = SeparatorStyle.underscore,
  }) {
    final ext = normalizeExtension(originalExtension);
    var cleanBase = baseName
        .replaceAll(_invalidChars, ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    // Prevent accidental double extension if the caller typed the extension in baseName.
    if (ext.isNotEmpty && cleanBase.toLowerCase().endsWith(ext)) {
      cleanBase = cleanBase.substring(0, cleanBase.length - ext.length).trim();
    }
    cleanBase = _trimEdges(cleanBase);
    if (cleanBase.isEmpty) {
      cleanBase = 'Renamed_File';
    }
    cleanBase = _enforceLength(cleanBase, maxBaseLength, separator.char);
    return '$cleanBase$ext';
  }

  String _applyCase(
    String token,
    CapitalizationStyle style, {
    required bool isFirst,
  }) {
    if (style == CapitalizationStyle.lowerCase) {
      return token.toLowerCase();
    }
    final upper = token.toUpperCase();
    if (_preservedUppercaseAcronyms.contains(upper)) {
      return style == CapitalizationStyle.upperCase ? upper : upper;
    }
    if (style == CapitalizationStyle.titleCase) {
      // Keep short well-known acronyms (DBMS, PDF, API) and mixed-case brands (IndiGo, PayPal).
      if (token.length <= 5 &&
          token == upper &&
          RegExp(r'^[A-Z0-9]+$').hasMatch(token)) {
        return token;
      }
      final hasMixedCase = RegExp(r'[A-Z]').hasMatch(token.substring(1)) &&
          RegExp(r'[a-z]').hasMatch(token);
      if (hasMixedCase) {
        return token[0].toUpperCase() + token.substring(1);
      }
    }
    return switch (style) {
      CapitalizationStyle.lowerCase => token.toLowerCase(),
      CapitalizationStyle.upperCase => upper,
      CapitalizationStyle.sentenceCase => isFirst
          ? _capitalizeFirst(token)
          : token.toLowerCase(),
      CapitalizationStyle.titleCase => _capitalizeFirst(token),
    };
  }

  String _capitalizeFirst(String token) {
    if (token.isEmpty) return token;
    final lower = token.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }

  String _trimEdges(String input) {
    return input.replaceAll(RegExp(r'^[\s_\-\.]+|[\s_\-\.]+$'), '');
  }

  String _enforceLength(String base, int maxLength, String sep) {
    final safeMax = maxLength.clamp(12, 120);
    if (base.length <= safeMax) return _trimEdges(base);

    // Cut cleanly at separator boundary when possible.
    final slice = base.substring(0, safeMax);
    final lastSep = sep.isNotEmpty ? slice.lastIndexOf(sep) : slice.lastIndexOf(' ');
    if (lastSep >= (safeMax * 0.55).floor()) {
      final candidate = _trimEdges(slice.substring(0, lastSep));
      if (candidate.isNotEmpty) return candidate;
    }
    final trimmed = _trimEdges(slice);
    return trimmed.isEmpty ? 'File' : trimmed;
  }
}

class RenameConflictResolver {
  const RenameConflictResolver({
    FilenameSanitizer? sanitizer,
  }) : _sanitizer = sanitizer ?? const FilenameSanitizer();

  final FilenameSanitizer _sanitizer;

  /// Resolves filename collisions case-insensitively against sibling files on
  /// disk AND previously allocated targets in the same batch.
  String resolveUniqueFileName({
    required String desiredBaseName,
    required String originalExtension,
    required String currentFileName,
    required Set<String> existingSiblingNames,
    required Set<String> plannedBatchNames,
    int maxBaseLength = 48,
    SeparatorStyle separator = SeparatorStyle.underscore,
  }) {
    final ext = FilenameSanitizer.normalizeExtension(originalExtension);
    final existingLower =
        existingSiblingNames.map((e) => e.toLowerCase()).toSet();
    final plannedLower = plannedBatchNames.map((e) => e.toLowerCase()).toSet();
    final currentLower = currentFileName.toLowerCase();

    bool isTaken(String candidateFullName) {
      final lower = candidateFullName.toLowerCase();
      if (plannedLower.contains(lower)) return true;
      if (lower == currentLower) return false;
      return existingLower.contains(lower);
    }

    final initialFull = _sanitizer.buildFullFileName(
      baseName: desiredBaseName,
      originalExtension: ext,
      maxBaseLength: maxBaseLength,
      separator: separator,
    );
    if (!isTaken(initialFull)) {
      plannedBatchNames.add(initialFull);
      return initialFull;
    }

    final initialBase = ext.isNotEmpty && initialFull.toLowerCase().endsWith(ext)
        ? initialFull.substring(0, initialFull.length - ext.length)
        : initialFull;

    for (var counter = 2; counter <= 9999; counter++) {
      final suffix = '${separator.char}$counter';
      final roomForBase = (maxBaseLength - suffix.length).clamp(8, 120);
      final trimmedBase = _sanitizer.buildFullFileName(
        baseName: initialBase,
        originalExtension: '',
        maxBaseLength: roomForBase,
        separator: separator,
      );
      final candidate = '$trimmedBase$suffix$ext';
      if (!isTaken(candidate)) {
        plannedBatchNames.add(candidate);
        return candidate;
      }
    }

    final fallback = '${initialBase}_${DateTime.now().millisecondsSinceEpoch}$ext';
    plannedBatchNames.add(fallback);
    return fallback;
  }
}
