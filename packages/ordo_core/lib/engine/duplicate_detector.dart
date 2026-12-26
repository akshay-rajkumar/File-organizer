import 'package:crypto/crypto.dart';

import '../models/file_entry.dart';
import '../models/move_operation.dart';
import '../ports/file_system_adapter.dart';
import '../utils/virtual_path.dart';
import 'ai_classifier.dart';

class CandidateMove {
  const CandidateMove({
    required this.entry,
    required this.targetCategory,
    required this.targetFilename,
    required this.action,
    required this.reason,
    this.usedAi = false,
  });

  final FileEntry entry;
  final String targetCategory;
  final String targetFilename;
  final OperationAction action;
  final String reason;
  final bool usedAi;
}

class DuplicateDetector {
  DuplicateDetector(this.fs, {this.caseInsensitivePaths = false});

  final FileSystemAdapter fs;
  final bool caseInsensitivePaths;

  Future<String> computeSha256(String path) async {
    final currentFs = fs;
    if (currentFs is NativeHashFileSystemAdapter) {
      final nativeDigest = await currentFs.computeSha256(path);
      if (nativeDigest != null && nativeDigest.isNotEmpty) {
        return nativeDigest.toLowerCase();
      }
    }
    final stream = await fs.openRead(path);
    final digest = await sha256.bind(stream).first;
    return digest.toString();
  }

  /// Resolves exact duplicates and filename collisions for a batch of
  /// [candidates] destined for subdirectories under [targetDir].
  ///
  /// - Groups candidate and existing category files by [FileEntry.sizeBytes] so
  ///   SHA-256 is computed only when sizes match or on filename collision.
  /// - Exact content duplicates already present in the destination category
  ///   (on disk or earlier in the same batch) are routed to
  ///   `<targetDir>/Duplicates/<resolvedName>` with [OperationAction.moveDuplicate].
  /// - Name collisions with different content are renamed cleanly as
  ///   `name (1).ext`, `name (2).ext`, etc.
  Future<List<MoveOperation>> resolveBatch({
    required String targetDir,
    required List<CandidateMove> candidates,
  }) async {
    if (candidates.isEmpty) return const [];

    final byCategoryDir = <String, List<CandidateMove>>{};
    for (final candidate in candidates) {
      final categoryDir = VirtualPath.join(targetDir, candidate.targetCategory);
      byCategoryDir.putIfAbsent(categoryDir, () => []).add(candidate);
    }

    final existingCache = <String, List<FileEntry>>{};
    Future<List<FileEntry>> listExisting(String dir) async {
      if (existingCache.containsKey(dir)) return existingCache[dir]!;
      final entries =
          await fs.exists(dir) ? await fs.listTopLevelFiles(dir) : <FileEntry>[];
      existingCache[dir] = entries;
      return entries;
    }

    final duplicatesDir = VirtualPath.join(targetDir, 'Duplicates');
    final existingDuplicates = await listExisting(duplicatesDir);
    final occupiedPaths = <String>{
      for (final dup in existingDuplicates) dup.path,
    };
    final occupiedLower = <String>{
      for (final dup in existingDuplicates) dup.path.toLowerCase(),
    };
    bool isOccupied(String path) =>
        occupiedPaths.contains(path) ||
        (caseInsensitivePaths && occupiedLower.contains(path.toLowerCase()));
    void markOccupied(String path) {
      occupiedPaths.add(path);
      occupiedLower.add(path.toLowerCase());
    }

    // Pre-populate occupied paths and size/hash tracking per category directory.
    final existingByCategory = <String, List<FileEntry>>{};
    final sizeGroupsByCategory = <String, Map<int, List<String>>>{};
    for (final entry in byCategoryDir.entries) {
      final categoryDir = entry.key;
      final existing = await listExisting(categoryDir);
      existingByCategory[categoryDir] = existing;
      for (final file in existing) {
        markOccupied(file.path);
      }

      final sizeMap = <int, List<String>>{};
      for (final file in existing) {
        sizeMap.putIfAbsent(file.sizeBytes, () => []).add(file.path);
      }
      for (final candidate in entry.value) {
        sizeMap
            .putIfAbsent(candidate.entry.sizeBytes, () => [])
            .add(candidate.entry.path);
      }
      sizeGroupsByCategory[categoryDir] = sizeMap;
    }

    final hashCache = <String, String>{};
    Future<String> hashOf(String path) async {
      if (hashCache.containsKey(path)) return hashCache[path]!;
      final digest = await computeSha256(path);
      hashCache[path] = digest;
      return digest;
    }

    // Known hashes already placed in each category dir (lazy-populated).
    final knownCategoryHashes = <String, Set<String>>{};
    final hashedExistingSizes = <String, Set<int>>{};

    final results = <MoveOperation>[];

    for (final candidate in candidates) {
      final safeFilename = AiClassifier.sanitizeStorageFilename(
        candidate.targetFilename,
      );
      final categoryDir = VirtualPath.join(targetDir, candidate.targetCategory);
      final sizeGroup = sizeGroupsByCategory[categoryDir]!;
      final existingInCategory = existingByCategory[categoryDir]!;
      final desiredPath = VirtualPath.join(categoryDir, safeFilename);

      final hasSizePeers = (sizeGroup[candidate.entry.sizeBytes]?.length ?? 0) > 1;
      final hasNameCollision = isOccupied(desiredPath);

      String? candidateHash;
      if (hasSizePeers || hasNameCollision) {
        candidateHash = await hashOf(candidate.entry.path);

        final hashedSizes = hashedExistingSizes.putIfAbsent(categoryDir, () => {});
        final categoryHashes =
            knownCategoryHashes.putIfAbsent(categoryDir, () => {});

        if (!hashedSizes.contains(candidate.entry.sizeBytes)) {
          hashedSizes.add(candidate.entry.sizeBytes);
          for (final existing in existingInCategory) {
            if (existing.sizeBytes == candidate.entry.sizeBytes) {
              categoryHashes.add(await hashOf(existing.path));
            }
          }
        }

        // Also ensure colliding file's hash is checked even if sizes differed
        // (defensive; different sizes can't share SHA-256, so only same-size matters).
        if (categoryHashes.contains(candidateHash)) {
          final dupDest = _resolveCollisionPath(
            duplicatesDir,
            safeFilename,
            isOccupied,
          );
          markOccupied(dupDest);
          results.add(
            MoveOperation(
              sourcePath: candidate.entry.path,
              destinationPath: dupDest,
              category: 'Duplicates',
              action: OperationAction.moveDuplicate,
              reason:
                  'Exact SHA-256 duplicate in ${candidate.targetCategory} (${candidate.reason})',
              fileHash: candidateHash,
              usedAi: candidate.usedAi,
            ),
          );
          continue;
        }

        categoryHashes.add(candidateHash);
      }

      final resolvedDest = hasNameCollision
          ? _resolveCollisionPath(
              categoryDir,
              safeFilename,
              isOccupied,
            )
          : desiredPath;

      markOccupied(resolvedDest);
      final renamedForCollision = resolvedDest != desiredPath;
      final reason = renamedForCollision
          ? '${candidate.reason} (renamed to avoid filename collision)'
          : candidate.reason;

      results.add(
        MoveOperation(
          sourcePath: candidate.entry.path,
          destinationPath: resolvedDest,
          category: candidate.targetCategory,
          action: candidate.action,
          reason: reason,
          fileHash: candidateHash,
          usedAi: candidate.usedAi,
        ),
      );
    }

    return results;
  }

  static String _resolveCollisionPath(
    String directory,
    String filename,
    bool Function(String candidate) isOccupied,
  ) {
    final initial = VirtualPath.join(directory, filename);
    if (!isOccupied(initial)) {
      return initial;
    }

    final dotIndex = filename.lastIndexOf('.');
    final hasExtension = dotIndex > 0;
    final stem = hasExtension ? filename.substring(0, dotIndex) : filename;
    final ext = hasExtension ? filename.substring(dotIndex) : '';

    var counter = 1;
    while (true) {
      final candidate = VirtualPath.join(directory, '$stem ($counter)$ext');
      if (!isOccupied(candidate)) {
        return candidate;
      }
      counter++;
    }
  }
}
