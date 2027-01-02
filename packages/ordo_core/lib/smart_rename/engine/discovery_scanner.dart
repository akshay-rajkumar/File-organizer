import 'dart:io';

import 'package:path/path.dart' as p;

import '../config/smart_rename_rules.dart';
import '../models/smart_rename_models.dart';

class SmartRenameDiscoveryScanner {
  SmartRenameDiscoveryScanner({
    SmartRenameRuleCatalog? catalog,
  }) : _catalog = catalog ?? SmartRenameRuleCatalog.defaults();

  final SmartRenameRuleCatalog _catalog;

  static final List<String> _protectedSegments = [
    '/android/data',
    '/android/obb',
    '/android/sandbox',
    '/.git',
    '/.ssh',
    '/.gnupg',
    '/.config',
  ];

  /// Scans a directory non-recursively (or shallow 1-level) for files with
  /// generic, vague, or auto-generated filenames worth suggesting Smart Rename.
  Future<DiscoveryScanResult> scanDirectory(
    String directoryPath, {
    Set<String> dismissedSignatures = const {},
    int maxFiles = 200,
    int minFileAgeSeconds = 10,
  }) async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) {
      return DiscoveryScanResult(
        scannedDirectory: directoryPath,
        candidates: const [],
        scannedFileCount: 0,
        scannedAt: DateTime.now().toUtc(),
      );
    }

    final lowerDir = directoryPath.toLowerCase();
    for (final protectedSeg in _protectedSegments) {
      if (lowerDir.contains(protectedSeg)) {
        return DiscoveryScanResult(
          scannedDirectory: directoryPath,
          candidates: const [],
          scannedFileCount: 0,
          scannedAt: DateTime.now().toUtc(),
        );
      }
    }

    final now = DateTime.now().toUtc();
    final candidates = <DiscoveryCandidate>[];
    var scannedCount = 0;

    await for (final entity in dir.list(recursive: false, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;

      final ext = p.extension(name).toLowerCase();
      if (!SmartRenameRuleCatalog.isSupportedExtension(ext)) continue;

      scannedCount++;
      if (scannedCount > maxFiles) break;

      final stat = await entity.stat();
      if (stat.size <= 0) continue;
      if (now.difference(stat.modified.toUtc()).inSeconds < minFileAgeSeconds) {
        continue;
      }

      final baseName = p.basenameWithoutExtension(name);
      final weakness = evaluateWeakFilename(baseName);
      if (weakness == null) continue;

      final candidate = DiscoveryCandidate(
        path: entity.path,
        fileName: name,
        extension: ext,
        sizeBytes: stat.size,
        modifiedAt: stat.modified,
        reason: weakness.reason,
        isHighPriority: weakness.isHighPriority,
      );

      if (dismissedSignatures.contains(candidate.cacheSignature)) {
        continue;
      }
      candidates.add(candidate);
    }

    candidates.sort((a, b) {
      if (a.isHighPriority != b.isHighPriority) {
        return a.isHighPriority ? -1 : 1;
      }
      return b.modifiedAt.compareTo(a.modifiedAt);
    });

    return DiscoveryScanResult(
      scannedDirectory: directoryPath,
      candidates: candidates,
      scannedFileCount: scannedCount,
      scannedAt: now,
    );
  }

  ({String reason, bool isHighPriority})? evaluateWeakFilename(
    String baseName,
  ) {
    final trimmed = baseName.trim();
    if (trimmed.isEmpty) {
      return (reason: 'Empty filename', isHighPriority: true);
    }

    for (final pattern in _catalog.weakFilenamePatterns) {
      if (pattern.hasMatch(trimmed)) {
        final isScreenshot =
            RegExp(r'screenshot|img|pxl|scan|doc|whatsapp', caseSensitive: false)
                .hasMatch(trimmed);
        return (
          reason: isScreenshot
              ? 'Generic camera/screenshot/scan name'
              : 'Random or unsearchable filename',
          isHighPriority: isScreenshot,
        );
      }
    }

    // Short meaningless base names like "a", "f1", "12"
    if (trimmed.length <= 3) {
      return (reason: 'Very short non-descriptive name', isHighPriority: false);
    }

    // Check if filename already looks nicely structured (e.g. Acme_Invoice_2026-03-14)
    final meaningfulWords = RegExp(r'[A-Za-z]{3,}')
        .allMatches(trimmed)
        .map((m) => m.group(0)!.toLowerCase())
        .where((w) => !{'img', 'doc', 'pdf', 'jpg', 'png', 'new', 'copy'}.contains(w))
        .length;
    if (meaningfulWords >= 2) {
      return null;
    }

    // Mostly numbers + timestamps
    final digitCount = RegExp(r'\d').allMatches(trimmed).length;
    if (digitCount >= (trimmed.length * 0.6)) {
      return (reason: 'Timestamp-only or numeric filename', isHighPriority: true);
    }

    return null;
  }
}
