import '../models/smart_rename_models.dart';
import 'sensitive_data_redactor.dart';

class ReconciledEvidence {
  const ReconciledEvidence({
    required this.sanitizedText,
    required this.cleanLines,
    required this.titleLines,
    required this.headings,
    required this.headerFooterLines,
    required this.layoutBlocks,
    required this.redactedTags,
    required this.isLowTextDensity,
  });

  final String sanitizedText;
  final List<String> cleanLines;
  final List<String> titleLines;
  final List<String> headings;
  final List<String> headerFooterLines;
  final List<LayoutBlock> layoutBlocks;
  final List<String> redactedTags;
  final bool isLowTextDensity;
}

/// Stage 3 evidence reconciliation: filters OS/app UI chrome, deduplicates
/// cross-page headers/footers, strips noisy OCR artifacts, and unifies primary
/// text, secondary crop text, layout blocks, and PDF/file metadata.
class EvidenceReconciler {
  const EvidenceReconciler({
    SensitiveDataRedactor? redactor,
  }) : _redactor = redactor ?? const SensitiveDataRedactor();

  final SensitiveDataRedactor _redactor;

  static const Set<String> _uiChromeWords = {
    'home',
    'back',
    'close',
    'cancel',
    'ok',
    'done',
    'next',
    'skip',
    'share',
    'save',
    'delete',
    'edit',
    'info',
    'details',
    'search',
    'menu',
    'more',
    'options',
    'favourite',
    'favorite',
    'gallery',
    'downloads',
    'download',
    'recent',
    'chrome',
    'safari',
    'firefox',
    'battery',
    'charging',
    'settings',
    'rename',
    'device',
    'devices',
    'bookmark',
    'tab',
    'tabs',
    'like',
    'comment',
    'follow',
    'lens',
    'translate',
    'crop',
    'rotate',
    'wifi',
    'volte',
    'lte',
    '5g',
    '4g',
    '3g',
    'am',
    'pm',
    'start',
    'steps',
  };

  static final List<RegExp> _uiChromePatterns = [
    RegExp(r'^\d{1,2}:\d{2}(?:\s*[AP]M)?$', caseSensitive: false),
    RegExp(
      r'^(?:lte|5g|4g\+?|3g|2g|volte|vo\s*wifi|wi-?fi|no service|searching|sos only|airtel|jio|vi|bsnl|t-mobile|verizon|at&t)\b[\s\d\w%]*$',
      caseSensitive: false,
    ),
    RegExp(r'^\d{1,3}%$'),
    RegExp(
      r'^(?:home|back|close|cancel|ok|done|next|skip|share|save|delete|edit|info|details|search|menu|more options|favourite|favorite|add to album|move to|copy to|open with|set as|lens|translate|crop|rotate|all photos|screenshots|downloads|recent|chrome|safari|firefox|battery|charging|settings|rename)$',
      caseSensitive: false,
    ),
    RegExp(r'^page\s+\d+(?:\s+of\s+\d+)?$', caseSensitive: false),
    RegExp(r'^(?:https?://)?(?:www\.)?[a-z0-9\-]+\.[a-z]{2,}(?:/\S*)?$',
        caseSensitive: false),
    RegExp(r'^\d{1,2}\s*/\s*\d{1,2}(?:\s*/\s*\d{2,4})?$'),
  ];

  static final List<RegExp> _watermarkNoise = [
    RegExp(
      r'^(?:confidential|draft|sample|watermark|do not distribute|copy only|for reference only)$',
      caseSensitive: false,
    ),
  ];

  ReconciledEvidence reconcile(ExtractedContent content) {
    final redactionTags = <String>{};
    final cleanLines = <String>[];
    final seenNormalized = <String>{};

    String sanitizeLine(String raw) {
      final red = _redactor.redact(raw);
      redactionTags.addAll(red.redactedTags);
      return red.sanitizedText.replaceAll(RegExp(r'\s+'), ' ').trim();
    }

    void addLine(String raw) {
      final line = sanitizeLine(raw);
      if (line.isEmpty || _isUiNoise(line)) return;
      final norm = line.toLowerCase();
      if (seenNormalized.add(norm)) {
        cleanLines.add(line);
      }
    }

    final rawLines = content.rawText.split(RegExp(r'[\r\n]+'));
    for (final line in rawLines) {
      addLine(line);
    }

    // Reconcile Stage 2 secondary OCR blocks (header/footer/retry crops).
    final headerFooterLines = <String>[];
    for (final sec in content.secondaryTextBlocks) {
      for (final line in sec.split(RegExp(r'[\r\n]+'))) {
        final cleaned = sanitizeLine(line);
        if (cleaned.isEmpty || _isUiNoise(cleaned)) continue;
        if (!headerFooterLines.contains(cleaned)) {
          headerFooterLines.add(cleaned);
        }
        addLine(cleaned);
      }
    }

    // Include ocrBlocks if primary rawText was sparse.
    for (final blk in content.ocrBlocks) {
      addLine(blk);
    }

    // Sanitize layout blocks while preserving geometry.
    final cleanBlocks = <LayoutBlock>[];
    for (final blk in content.layoutBlocks) {
      final cleaned = sanitizeLine(blk.text);
      if (cleaned.isEmpty || _isUiNoise(cleaned)) continue;
      if (blk.isHeaderRegion || blk.isFooterRegion) {
        if (!headerFooterLines.contains(cleaned)) {
          headerFooterLines.add(cleaned);
        }
      }
      cleanBlocks.add(
        LayoutBlock(
          text: cleaned,
          pageIndex: blk.pageIndex,
          left: blk.left,
          top: blk.top,
          right: blk.right,
          bottom: blk.bottom,
          height: blk.height,
          isHeaderRegion: blk.isHeaderRegion,
          isFooterRegion: blk.isFooterRegion,
        ),
      );
      addLine(cleaned);
    }

    final cleanTitles = <String>[];
    final metaTitle = content.metadataFields['title'];
    if (metaTitle != null && metaTitle.trim().isNotEmpty) {
      final cleaned = sanitizeLine(metaTitle);
      if (cleaned.isNotEmpty &&
          !_isUiNoise(cleaned) &&
          !_isWatermark(cleaned) &&
          !_looksGenericMetaTitle(cleaned)) {
        cleanTitles.add(cleaned);
      }
    }
    for (final t in content.titleLines) {
      final cleaned = sanitizeLine(t);
      if (cleaned.isNotEmpty &&
          !_isUiNoise(cleaned) &&
          !_isWatermark(cleaned) &&
          !cleanTitles.contains(cleaned)) {
        cleanTitles.add(cleaned);
      }
    }
    if (cleanTitles.isEmpty && cleanLines.isNotEmpty) {
      cleanTitles.addAll(
        cleanLines.where((l) => !_isWatermark(l)).take(3),
      );
    }

    final cleanHeadings = <String>[];
    for (final h in content.headings) {
      final cleaned = sanitizeLine(h);
      if (cleaned.isNotEmpty &&
          !_isUiNoise(cleaned) &&
          !_isWatermark(cleaned) &&
          !cleanHeadings.contains(cleaned)) {
        cleanHeadings.add(cleaned);
      }
    }
    // Promote larger height / top-band layout blocks into headings cleanly.
    if (cleanBlocks.isNotEmpty) {
      final avgHeight =
          cleanBlocks.map((b) => b.height).reduce((a, b) => a + b) /
              cleanBlocks.length;
      for (final b in cleanBlocks) {
        if (b.pageIndex == 0 &&
            (b.height >= avgHeight * 1.25 || b.isHeaderRegion) &&
            b.text.length >= 4 &&
            b.text.length <= 80 &&
            !_isWatermark(b.text) &&
            !cleanHeadings.contains(b.text)) {
          cleanHeadings.add(b.text);
        }
      }
    }
    if (cleanHeadings.isEmpty && cleanLines.isNotEmpty) {
      for (final line in cleanLines.take(10)) {
        if (line.length >= 4 && line.length <= 80 && !_isWatermark(line)) {
          cleanHeadings.add(line);
        }
      }
    }

    final totalWordCount = cleanLines
        .expand((l) => l.split(RegExp(r'\s+')))
        .where((w) => RegExp(r'[A-Za-z0-9]').hasMatch(w))
        .length;

    return ReconciledEvidence(
      sanitizedText: cleanLines.join('\n'),
      cleanLines: cleanLines,
      titleLines: cleanTitles,
      headings: cleanHeadings,
      headerFooterLines: headerFooterLines,
      layoutBlocks: cleanBlocks,
      redactedTags: redactionTags.toList()..sort(),
      isLowTextDensity: totalWordCount < 4,
    );
  }

  bool isNoiseLine(String line) => _isUiNoise(line);

  bool _isUiNoise(String line) {
    final trimmed = line.trim();
    if (trimmed.length < 2) return true;
    for (final re in _uiChromePatterns) {
      if (re.hasMatch(trimmed)) return true;
    }
    final letterOrDigitCount =
        RegExp(r'[\p{L}\p{N}]', unicode: true).allMatches(trimmed).length;
    if (letterOrDigitCount < 2) return true;
    if (trimmed.length > 6 && letterOrDigitCount / trimmed.length < 0.40) {
      return true;
    }
    // Filter multi-button Android/browser/gallery bars (e.g. "Gallery Edit Share Favorite Delete Info").
    final words = trimmed
        .toLowerCase()
        .split(RegExp(r'[\s/\-|]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isNotEmpty && words.length <= 9) {
      var chromeHits = 0;
      for (final w in words) {
        final clean = w.replaceAll(RegExp(r'[^\w]'), '');
        if (clean.isEmpty ||
            _uiChromeWords.contains(clean) ||
            RegExp(r'^\d{1,2}(?::\d{2})?%?$').hasMatch(w)) {
          chromeHits++;
        }
      }
      if (chromeHits / words.length >= 0.75) {
        return true;
      }
    }
    return false;
  }

  bool _isWatermark(String line) {
    final t = line.trim();
    return _watermarkNoise.any((re) => re.hasMatch(t));
  }

  bool _looksGenericMetaTitle(String line) {
    final lower = line.toLowerCase();
    return lower == 'document' ||
        lower == 'untitled' ||
        lower.startsWith('microsoft word -') ||
        lower.endsWith('.pdf') ||
        lower.endsWith('.docx');
  }
}
