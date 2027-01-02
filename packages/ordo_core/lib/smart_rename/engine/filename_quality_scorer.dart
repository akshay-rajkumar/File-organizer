import '../config/smart_rename_rules.dart';
import '../models/smart_rename_models.dart';
import 'filename_sanitizer.dart';

/// Evaluates whether a proposed filename genuinely improves upon an existing
/// filename without overwriting already-clear names with vague fallbacks.
class FilenameQualityScorer {
  const FilenameQualityScorer({
    FilenameSanitizer? sanitizer,
  }) : _sanitizer = sanitizer ?? const FilenameSanitizer();

  final FilenameSanitizer _sanitizer;

  static const Set<String> _genericTokens = {
    'file',
    'doc',
    'document',
    'scan',
    'scanned',
    'screenshot',
    'image',
    'photo',
    'picture',
    'whatsapp',
    'wa',
    'img',
    'dsc',
    'pxl',
    'mvimg',
    'scr',
    'vid',
    'jd',
    'tt',
    'ps',
    'renamed',
    'untitled',
    'new',
    'copy',
    'download',
    'export',
    'output',
    'page',
    'item',
    'order',
    'inv',
    'stmt',
    'bill',
    'receipt',
    'rec',
    'trx',
    'txn',
    'app',
    'form',
    'sched',
    'assign',
    'bk',
  };

  /// Returns a `[0.0, 1.0]` quality score for a base filename (without extension).
  double scoreBaseName(String baseName, {SmartRenameRuleCatalog? catalog}) {
    final trimmed = baseName.trim();
    if (trimmed.isEmpty) return 0.0;

    final activeCatalog = catalog ?? SmartRenameRuleCatalog.defaults();
    for (final weak in activeCatalog.weakFilenamePatterns) {
      if (weak.hasMatch(trimmed)) {
        return 0.12;
      }
    }

    // Opaque uppercase codes like NOC26CS150S684702029 or IMG2026...
    if (RegExp(r'^[A-Z]{2,5}\d{2}[A-Z0-9]{6,}$').hasMatch(trimmed)) {
      return 0.10;
    }

    final rawTokens = _sanitizer.tokenizeAndClean(trimmed, stripFillers: false);
    if (rawTokens.isEmpty) return 0.10;

    var informativeTokens = 0;
    var genericCount = 0;
    var numericOnlyTokens = 0;

    for (final tok in rawTokens) {
      final lower = tok.toLowerCase();
      if (_genericTokens.contains(lower)) {
        genericCount++;
      } else if (RegExp(r'^\d+(?:-\d+)*$').hasMatch(tok)) {
        numericOnlyTokens++;
      } else if (tok.length >= 2) {
        informativeTokens++;
      }
    }

    if (informativeTokens == 0) {
      return genericCount > 0 ? 0.18 : 0.12;
    }

    var score = 0.25 + (informativeTokens * 0.20).clamp(0.0, 0.60);
    if (numericOnlyTokens > 0 && informativeTokens >= 1) {
      score += 0.06;
    }
    if (genericCount > informativeTokens) {
      score -= 0.18;
    }
    if (trimmed.length >= 12 && trimmed.length <= 64 && informativeTokens >= 2) {
      score += 0.10;
    }
    return score.clamp(0.0, 1.0);
  }

  /// Returns true when the existing filename is already informative enough that
  /// keeping it is strictly safer and cleaner than replacing it with [candidateBase].
  bool shouldPreserveOriginal({
    required String originalBase,
    required String candidateBase,
    required ConfidenceLevel confidence,
    SmartRenameRuleCatalog? catalog,
  }) {
    final origScore = scoreBaseName(originalBase, catalog: catalog);
    final candScore = scoreBaseName(candidateBase, catalog: catalog);

    if (origScore < 0.35) {
      // Weak camera/screenshot/code name: only keep if confidence is Low ("Unsure").
      return confidence == ConfidenceLevel.low;
    }
    if (confidence == ConfidenceLevel.low) {
      return true;
    }
    // Original is already high quality (e.g., Operating_Systems_Unit_3_Notes).
    if (origScore >= 0.78 && candScore <= origScore + 0.08) {
      return true;
    }
    // Candidate is too generic/low-info compared to a decent original.
    if (origScore >= 0.55 && candScore < origScore - 0.10) {
      return true;
    }
    return false;
  }
}
