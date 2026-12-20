import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:tidyflow_core/tidyflow_core.dart';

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

  @override
  Future<void> moveFile(String sourcePath, String destinationPath) async {
    if (isRestrictedSystemPath(sourcePath) || isRestrictedSystemPath(destinationPath)) {
      throw FileSystemException('Restricted Android path cannot be moved', sourcePath);
    }
    if (shouldSkipEntryName(p.basename(sourcePath))) {
      throw FileSystemException('Skipped protected or temporary file', sourcePath);
    }
    await Isolate.run(() => _moveFileIsolate(sourcePath, destinationPath));
  }

  static void _moveFileIsolate(String sourcePath, String destinationPath) {
    final src = File(sourcePath);
    final dst = File(destinationPath);
    dst.parent.createSync(recursive: true);

    try {
      src.renameSync(destinationPath);
    } on FileSystemException catch (e) {
      // Fall back to verified copy + delete on cross-mount/FUSE EXDEV (18) or
      // OEM scoped-bridge permission quirks.
      if (e.osError?.errorCode == 18 || e.osError?.errorCode == 1) {
        final expectedLen = src.lengthSync();
        src.copySync(destinationPath);
        final copiedLen = dst.lengthSync();
        if (copiedLen != expectedLen) {
          if (dst.existsSync()) {
            dst.deleteSync();
          }
          throw FileSystemException(
            'Copy verification failed ($copiedLen != $expectedLen bytes)',
            destinationPath,
          );
        }
        src.deleteSync();
      } else {
        rethrow;
      }
    }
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
