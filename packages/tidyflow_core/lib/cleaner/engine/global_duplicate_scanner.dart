import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../models/cleanable_item.dart';
import '../models/duplicate_group.dart';
import 'cleaner_guard.dart';

class GlobalDuplicateScanner {
  GlobalDuplicateScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const int _partialWindowBytes = 4096; // 4 KB head + 4 KB tail
  static const int _streamChunkSize = 64 * 1024; // 64 KB full SHA-256 chunks

  Future<List<DuplicateGroup>> scan(
    String rootPath, {
    List<String>? explicitRoots,
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) async {
    final roots = explicitRoots ?? CleanerGuard.resolveUserVisibleRoots(rootPath);
    final bySize = <int, List<CleanableItem>>{};
    final seenPaths = <String>{};
    var scannedCount = 0;

    void collectDir(Directory dir, {bool allowRootFiles = true}) {
      if (isCancelled?.call() == true) return;
      if (CleanerGuard.isProtectedPath(dir.path)) return;

      final dirName = p.basename(dir.path);
      if (dirName.startsWith('.')) return;

      List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } on FileSystemException {
        return;
      }

      for (final entity in children) {
        if (isCancelled?.call() == true) return;
        if (CleanerGuard.isProtectedPath(entity.path)) continue;

        FileStat stat;
        try {
          stat = entity.statSync();
        } on FileSystemException {
          continue;
        }

        if (stat.type == FileSystemEntityType.link) continue;
        if (stat.type == FileSystemEntityType.directory) {
          collectDir(Directory(entity.path), allowRootFiles: true);
          continue;
        }
        if (stat.type != FileSystemEntityType.file) continue;
        if (!allowRootFiles) continue;

        final name = p.basename(entity.path);
        if (name.startsWith('.')) continue;

        final modifiedUtc = stat.modified.toUtc();
        if (stat.size <= 0 || guard.isTooRecent(modifiedUtc)) continue;

        final normPath = p.posix.normalize(entity.path.replaceAll('\\', '/'));
        if (!seenPaths.add(normPath)) continue;

        scannedCount++;
        if (scannedCount % 50 == 0) {
          onProgress?.call('Finding duplicate sizes', scannedCount);
        }

        bySize.putIfAbsent(stat.size, () => []).add(
              CleanableItem(
                path: entity.path,
                name: name,
                sizeBytes: stat.size,
                modifiedAt: modifiedUtc,
                category: CleanCategory.duplicates,
                reason: 'In ${p.basename(p.dirname(entity.path))}',
              ),
            );
      }
    }

    for (final r in roots) {
      if (isCancelled?.call() == true) return const [];
      final dir = Directory(r);
      if (dir.existsSync()) {
        collectDir(dir);
      }
    }

    // Stage 1: discard unique sizes.
    final sizeCollisions =
        bySize.values.where((group) => group.length >= 2).toList();
    if (sizeCollisions.isEmpty) return const [];

    // Stage 2a: fast partial hash (first 4 KB + last 4 KB + length).
    final byPartial = <String, List<CleanableItem>>{};
    var hashedCount = 0;
    for (final group in sizeCollisions) {
      for (final item in group) {
        if (isCancelled?.call() == true) return const [];
        final partialSig = await _computePartialSignature(item.path, item.sizeBytes);
        if (partialSig == null) continue;
        hashedCount++;
        if (hashedCount % 25 == 0) {
          onProgress?.call('Comparing headers', hashedCount);
        }
        byPartial.putIfAbsent(partialSig, () => []).add(item);
      }
    }

    // Stage 2b: full streamed SHA-256 (64 KB chunks) only on partial collisions.
    final byFullHash = <String, List<CleanableItem>>{};
    for (final partialGroup in byPartial.values) {
      if (partialGroup.length < 2) continue;
      for (final item in partialGroup) {
        if (isCancelled?.call() == true) return const [];
        final fullDigest = await _computeFullSha256(item.path);
        if (fullDigest == null) continue;
        byFullHash.putIfAbsent(fullDigest, () => []).add(
              CleanableItem(
                path: item.path,
                name: item.name,
                sizeBytes: item.sizeBytes,
                modifiedAt: item.modifiedAt,
                category: CleanCategory.duplicates,
                reason: item.reason,
                groupId: fullDigest,
              ),
            );
      }
    }

    final duplicateGroups = <DuplicateGroup>[];
    for (final entry in byFullHash.entries) {
      if (entry.value.length < 2) continue;
      final sorted = List<CleanableItem>.from(entry.value)
        ..sort((a, b) {
          final timeCmp = a.modifiedAt.compareTo(b.modifiedAt);
          if (timeCmp != 0) return timeCmp;
          return a.path.compareTo(b.path);
        });
      duplicateGroups.add(
        DuplicateGroup(
          sha256: entry.key,
          fileSizeBytes: sorted.first.sizeBytes,
          files: List<CleanableItem>.unmodifiable(sorted),
        ),
      );
    }

    duplicateGroups.sort(
      (a, b) => b.reclaimableBytes.compareTo(a.reclaimableBytes),
    );
    onProgress?.call('Hashing duplicates', hashedCount);
    return List<DuplicateGroup>.unmodifiable(duplicateGroups);
  }

  static Future<String?> _computePartialSignature(
    String path,
    int fileSize,
  ) async {
    try {
      final file = File(path);
      final raf = await file.open();
      try {
        final headLen = fileSize < _partialWindowBytes ? fileSize : _partialWindowBytes;
        final head = await raf.read(headLen);

        final tailOffset =
            fileSize > _partialWindowBytes ? fileSize - _partialWindowBytes : 0;
        await raf.setPosition(tailOffset);
        final tailLen = fileSize < _partialWindowBytes ? fileSize : _partialWindowBytes;
        final tail = await raf.read(tailLen);

        final combined = <int>[
          ...head,
          ...tail,
          ...fileSize.toString().codeUnits,
        ];
        return sha256.convert(combined).toString();
      } finally {
        await raf.close();
      }
    } on FileSystemException {
      return null;
    }
  }

  static Future<String?> _computeFullSha256(String path) async {
    try {
      final file = File(path);
      final raf = await file.open();
      try {
        final output = _DigestAccumulator();
        final input = sha256.startChunkedConversion(output);
        while (true) {
          final chunk = await raf.read(_streamChunkSize);
          if (chunk.isEmpty) break;
          input.add(chunk);
        }
        input.close();
        return output.digest?.toString();
      } finally {
        await raf.close();
      }
    } on FileSystemException {
      return null;
    }
  }
}

class _DigestAccumulator implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) {
    digest = data;
  }

  @override
  void close() {}
}
