import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_core/ordo_core.dart';
import 'package:uuid/uuid.dart';

class DirectorySummary {
  const DirectorySummary({
    required this.fileCount,
    required this.totalBytes,
  });

  final int fileCount;
  final int totalBytes;

  String get formattedSize {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    if (totalBytes < 1024 * 1024 * 1024) {
      return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class BrowserFolderEntry {
  const BrowserFolderEntry({
    required this.name,
    required this.path,
    required this.fileCount,
  });

  final String name;
  final String path;
  final int fileCount;
}

/// High-performance `dart:io` [FileSystemAdapter] for Android shared storage
/// backed by `MANAGE_EXTERNAL_STORAGE`. All heavy directory walks, SHA-256
/// hashing, and file moves run inside `Isolate.run` so the Flutter UI thread
/// never drops a frame.
class AndroidDirectFsAdapter extends BaseFileSystemAdapter {
  static const Set<String> _activeTempExtensions = {
    'crdownload',
    'part',
    'tmp',
  };

  static const Set<String> _textSnippetExtensions = {
    'txt',
    'md',
    'csv',
    'json',
    'xml',
    'yaml',
    'yml',
    'log',
    'dart',
    'py',
    'java',
    'cpp',
    'c',
    'h',
    'js',
    'ts',
  };

  /// Strictly blocks scoped Android app private/OBB directories from ever
  /// being scanned or modified.
  static bool isRestrictedSystemPath(String rawPath) {
    final normalized = p.posix.normalize(rawPath.replaceAll('\\', '/'));
    return normalized == '/storage/emulated/0/Android/data' ||
        normalized.contains('/Android/data/') ||
        normalized.endsWith('/Android/data') ||
        normalized == '/storage/emulated/0/Android/obb' ||
        normalized.contains('/Android/obb/') ||
        normalized.endsWith('/Android/obb');
  }

  /// Skips hidden dotfiles (including `.nomedia` and `.trashed-*`) and
  /// active browser partial downloads (`.crdownload`, `.part`, `.tmp`).
  static bool shouldSkipEntryName(String name) {
    if (name.isEmpty) return true;
    if (name.startsWith('.')) return true;
    final lower = name.toLowerCase();
    for (final ext in _activeTempExtensions) {
      if (lower.endsWith('.$ext')) return true;
    }
    return false;
  }

  @override
  Future<List<FileEntry>> listTopLevelFiles(String directoryPath) async {
    if (isRestrictedSystemPath(directoryPath)) {
      return const [];
    }
    return Isolate.run(() => _scanTopLevelIsolate(directoryPath));
  }

  static List<FileEntry> _scanTopLevelIsolate(String directoryPath) {
    final dir = Directory(directoryPath);
    if (!dir.existsSync()) return const [];

    final entries = <FileEntry>[];
    late final List<FileSystemEntity> children;
    try {
      children = dir.listSync(followLinks: false);
    } on FileSystemException {
      return const [];
    }

    for (final entity in children) {
      final path = entity.path;
      if (isRestrictedSystemPath(path)) continue;

      final name = p.basename(path);
      if (shouldSkipEntryName(name)) continue;

      FileStat stat;
      try {
        stat = entity.statSync();
      } on FileSystemException {
        continue;
      }

      if (stat.type == FileSystemEntityType.directory) continue;
      final isSymlink = stat.type == FileSystemEntityType.link;
      if (stat.type != FileSystemEntityType.file && !isSymlink) continue;

      final dot = name.lastIndexOf('.');
      final ext = (dot > 0 && dot < name.length - 1)
          ? name.substring(dot + 1).toLowerCase()
          : '';

      entries.add(
        FileEntry(
          path: path,
          name: name,
          extension: ext,
          sizeBytes: stat.size,
          modifiedAt: stat.modified.toUtc(),
          isSymlink: isSymlink,
          isHidden: name.startsWith('.'),
        ),
      );
    }
    return entries;
  }

  Future<DirectorySummary> computeDirectorySummary(String directoryPath) async {
    if (isRestrictedSystemPath(directoryPath)) {
      return const DirectorySummary(fileCount: 0, totalBytes: 0);
    }
    return Isolate.run(() {
      final files = _scanTopLevelIsolate(directoryPath);
      var total = 0;
      for (final file in files) {
        total += file.sizeBytes;
      }
      return DirectorySummary(fileCount: files.length, totalBytes: total);
    });
  }

  Future<List<BrowserFolderEntry>> listSubdirectories(String directoryPath) async {
    if (isRestrictedSystemPath(directoryPath)) {
      return const [];
    }
    return Isolate.run(() => _listSubdirectoriesIsolate(directoryPath));
  }

  static List<BrowserFolderEntry> _listSubdirectoriesIsolate(String directoryPath) {
    final dir = Directory(directoryPath);
    if (!dir.existsSync()) return const [];

    late final List<FileSystemEntity> children;
    try {
      children = dir.listSync(followLinks: false);
    } on FileSystemException {
      return const [];
    }

    final folders = <BrowserFolderEntry>[];
    for (final entity in children) {
      if (entity is! Directory) continue;
      if (isRestrictedSystemPath(entity.path)) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;

      var count = 0;
      try {
        for (final sub in entity.listSync(followLinks: false)) {
          if (sub is File && !shouldSkipEntryName(p.basename(sub.path))) {
            count++;
          }
        }
      } on FileSystemException {
        count = 0;
      }

      folders.add(
        BrowserFolderEntry(
          name: name,
          path: entity.path,
          fileCount: count,
        ),
      );
    }

    folders.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return folders;
  }

  @override
  Future<bool> exists(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    return type != FileSystemEntityType.notFound;
  }

  @override
  Future<void> ensureDirectory(String path) async {
    if (isRestrictedSystemPath(path)) {
      throw FileSystemException('Restricted Android directory cannot be modified', path);
    }
    await Directory(path).create(recursive: true);
  }

  static const int _fullHashVerifyLimitBytes = 50 * 1024 * 1024; // 50 MB
  static const int _blockSampleBytes = 64 * 1024; // 64 KB head/tail blocks

  /// Case-insensitive same-path comparison for Android FUSE / FAT32 storage.
  static bool isCaseInsensitiveSamePath(String pathA, String pathB) {
    final normA = p.posix.normalize(pathA.replaceAll('\\', '/'));
    final normB = p.posix.normalize(pathB.replaceAll('\\', '/'));
    if (normA.toLowerCase() == normB.toLowerCase()) return true;
    try {
      final resolvedA = p.posix.normalize(
        File(pathA).resolveSymbolicLinksSync().replaceAll('\\', '/'),
      );
      final resolvedB = p.posix.normalize(
        File(pathB).resolveSymbolicLinksSync().replaceAll('\\', '/'),
      );
      return resolvedA.toLowerCase() == resolvedB.toLowerCase();
    } on FileSystemException {
      return false;
    }
  }

  /// Resolves a collision-safe destination path under [directory] using
  /// case-insensitive directory checks so existing files are never overwritten.
  static String resolveSafeDestinationPath(
    String directoryPath,
    String rawFilename,
  ) {
    final sanitizedName = AiClassifier.sanitizeStorageFilename(rawFilename);
    final dir = Directory(directoryPath);
    final existingLower = <String>{};
    if (dir.existsSync()) {
      try {
        for (final entity in dir.listSync(followLinks: false)) {
          existingLower.add(p.basename(entity.path).toLowerCase());
        }
      } on FileSystemException {
        // Fallback below if directory listing is unavailable.
      }
    }

    var candidateName = sanitizedName;
    if (existingLower.contains(candidateName.toLowerCase()) ||
        FileSystemEntity.typeSync(
              p.join(directoryPath, candidateName),
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound) {
      final dotIndex = sanitizedName.lastIndexOf('.');
      final hasExt = dotIndex > 0 && dotIndex < sanitizedName.length - 1;
      final stem = hasExt ? sanitizedName.substring(0, dotIndex) : sanitizedName;
      final ext = hasExt ? sanitizedName.substring(dotIndex) : '';
      var counter = 1;
      while (counter < 10000) {
        final next = '$stem ($counter)$ext';
        final full = p.join(directoryPath, next);
        if (!existingLower.contains(next.toLowerCase()) &&
            FileSystemEntity.typeSync(full, followLinks: false) ==
                FileSystemEntityType.notFound) {
          candidateName = next;
          break;
        }
        counter++;
      }
    }
    return p.join(directoryPath, candidateName);
  }

  @override
  Future<void> moveFile(String sourcePath, String destinationPath) async {
    if (isRestrictedSystemPath(sourcePath) ||
        isRestrictedSystemPath(destinationPath)) {
      throw FileSystemException(
        'Restricted Android path cannot be moved',
        sourcePath,
      );
    }
    if (shouldSkipEntryName(p.basename(sourcePath))) {
      throw FileSystemException(
        'Skipped protected or temporary file',
        sourcePath,
      );
    }
    if (isCaseInsensitiveSamePath(sourcePath, destinationPath)) {
      // Android FUSE is case-insensitive: moving onto the same path must no-op,
      // never copy+delete or truncate.
      return;
    }
    await Isolate.run(() => atomicMoveFile(sourcePath, destinationPath));
  }

  /// Corruption-proof transactional file move runnable inside a background isolate
  /// or directly in tests with optional copy-fallback testing hooks.
  @visibleForTesting
  static Future<String> atomicMoveFile(
    String sourcePath,
    String destinationPath, {
    bool forceCopyFallback = false,
    @visibleForTesting
    void Function(String tempPath, IOSink sink)? faultInjectBeforeClose,
  }) async {
    if (isCaseInsensitiveSamePath(sourcePath, destinationPath)) {
      return destinationPath;
    }

    final src = File(sourcePath);
    final srcType = FileSystemEntity.typeSync(sourcePath, followLinks: false);
    if (srcType == FileSystemEntityType.notFound) {
      throw FileSystemException('Source file no longer exists', sourcePath);
    }
    if (srcType == FileSystemEntityType.link || srcType != FileSystemEntityType.file) {
      throw FileSystemException('Refused moving non-regular or symlink entry', sourcePath);
    }

    final stat1 = src.statSync();
    final expectedBytes = stat1.size;
    if (src.lengthSync() != expectedBytes) {
      throw FileSystemException(
        'Source file is actively changing and was skipped',
        sourcePath,
      );
    }

    final rawDestDir = p.dirname(destinationPath);
    final dstParent = Directory(rawDestDir);
    if (!dstParent.existsSync()) {
      dstParent.createSync(recursive: true);
    }

    final safeDestPath = resolveSafeDestinationPath(
      rawDestDir,
      p.basename(destinationPath),
    );
    if (isCaseInsensitiveSamePath(sourcePath, safeDestPath)) {
      return safeDestPath;
    }

    final dstFile = File(safeDestPath);

    // Step A: Fast atomic rename when on same mount and FUSE accepts rename.
    if (!forceCopyFallback) {
      try {
        src.renameSync(safeDestPath);
        if (dstFile.existsSync() && dstFile.lengthSync() == expectedBytes) {
          return safeDestPath;
        }
        throw FileSystemException(
          'Post-rename verification failed at destination',
          safeDestPath,
        );
      } on FileSystemException {
        // Proceed to verified atomic temp-file copy fallback below.
        if (src.existsSync() && dstFile.existsSync() && dstFile.lengthSync() != expectedBytes) {
          try {
            dstFile.deleteSync();
          } catch (_) {}
        }
      }
    }

    // Step B: Verified atomic copy fallback via hidden temp sibling file.
    final safeName = AiClassifier.sanitizeStorageFilename(p.basename(safeDestPath));
    final tempPath = p.join(
      rawDestDir,
      '.ordo_tmp_${const Uuid().v4().replaceAll('-', '').substring(0, 12)}_$safeName',
    );
    final tempFile = File(tempPath);

    try {
      IOSink? sink;
      try {
        sink = tempFile.openWrite(mode: FileMode.writeOnly);
        await sink.addStream(src.openRead());
        faultInjectBeforeClose?.call(tempPath, sink);
        await sink.flush();
      } finally {
        await sink?.close();
      }

      if (!tempFile.existsSync() || tempFile.lengthSync() != expectedBytes) {
        throw FileSystemException(
          'Copied temp file size mismatch (${tempFile.existsSync() ? tempFile.lengthSync() : -1} != $expectedBytes bytes)',
          tempPath,
        );
      }

      // Verify full content integrity BEFORE deleting source.
      if (expectedBytes <= _fullHashVerifyLimitBytes) {
        final srcHash = (await sha256.bind(src.openRead()).first).toString();
        final tmpHash = (await sha256.bind(tempFile.openRead()).first).toString();
        if (srcHash != tmpHash) {
          throw FileSystemException(
            'Copied temp file SHA-256 verification failed',
            tempPath,
          );
        }
      } else {
        final headTailMatch = await _verifyHeadAndTailMatch(
          src,
          tempFile,
          expectedBytes,
        );
        if (!headTailMatch) {
          throw FileSystemException(
            'Copied large file header/footer verification failed',
            tempPath,
          );
        }
      }

      // Rename verified temp file to final destination, then verify again.
      tempFile.renameSync(safeDestPath);
      if (!dstFile.existsSync() || dstFile.lengthSync() != expectedBytes) {
        throw FileSystemException(
          'Final atomic rename verification failed at destination',
          safeDestPath,
        );
      }

      // Delete original ONLY after destination passed full verification.
      src.deleteSync();
      return safeDestPath;
    } catch (_) {
      if (tempFile.existsSync()) {
        try {
          tempFile.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  static Future<bool> _verifyHeadAndTailMatch(
    File src,
    File tmp,
    int totalBytes,
  ) async {
    final blockLen = totalBytes < _blockSampleBytes ? totalBytes : _blockSampleBytes;
    final srcRaf = src.openSync(mode: FileMode.read);
    final tmpRaf = tmp.openSync(mode: FileMode.read);
    try {
      final srcHead = srcRaf.readSync(blockLen);
      final tmpHead = tmpRaf.readSync(blockLen);
      if (!_bytesEqual(srcHead, tmpHead)) return false;

      if (totalBytes > blockLen) {
        final tailOffset = totalBytes - blockLen;
        srcRaf.setPositionSync(tailOffset);
        tmpRaf.setPositionSync(tailOffset);
        final srcTail = srcRaf.readSync(blockLen);
        final tmpTail = tmpRaf.readSync(blockLen);
        if (!_bytesEqual(srcTail, tmpTail)) return false;
      }
      return true;
    } finally {
      srcRaf.closeSync();
      tmpRaf.closeSync();
    }
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Future<String?> computeSha256(String path) async {
    return Isolate.run(() async {
      final digest = await sha256.bind(File(path).openRead()).first;
      return digest.toString();
    });
  }

  @override
  Future<Stream<List<int>>> openRead(String path) async {
    return File(path).openRead();
  }

  @override
  Future<bool> isDirectoryEmpty(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) return true;
    await for (final _ in dir.list(followLinks: false)) {
      return false;
    }
    return true;
  }

  @override
  Future<void> deleteEmptyDirectory(String path) async {
    if (isRestrictedSystemPath(path)) return;
    final dir = Directory(path);
    if (!await dir.exists()) return;
    if (await isDirectoryEmpty(path)) {
      await dir.delete();
    }
  }

  @override
  Future<String?> extractTextSnippet(String path, {int maxChars = 800}) async {
    final name = p.basename(path);
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return null;
    final ext = name.substring(dot + 1).toLowerCase();
    if (!_textSnippetExtensions.contains(ext)) return null;

    return Isolate.run(() {
      try {
        final file = File(path);
        if (!file.existsSync()) return null;
        final raf = file.openSync();
        try {
          final bytes = raf.readSync(maxChars.clamp(1, 16384));
          return utf8.decode(bytes, allowMalformed: true);
        } finally {
          raf.closeSync();
        }
      } catch (_) {
        return null;
      }
    });
  }
}
