import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tidyflow_core/tidyflow_core.dart';

typedef RenameFileFn = Future<File> Function(String sourcePath, String destinationPath);
typedef ProcessRunnerFn = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

class LinuxFileSystemAdapter implements FileSystemAdapter {
  LinuxFileSystemAdapter({
    RenameFileFn? renameFileFn,
    ProcessRunnerFn? processRunner,
  })  : _renameFileFn = renameFileFn ?? _defaultRename,
        _runProcess = processRunner ?? Process.run;

  static const int _exdevErrno = 18;

  static const Set<String> _plainTextExtensions = {
    'txt',
    'md',
    'markdown',
    'csv',
    'tsv',
    'json',
    'yaml',
    'yml',
    'xml',
    'html',
    'htm',
    'log',
    'ini',
    'conf',
    'cfg',
    'toml',
    'dart',
    'py',
    'js',
    'ts',
    'java',
    'c',
    'cpp',
    'h',
    'rs',
    'go',
    'sh',
    'sql',
    'rtf',
  };

  final RenameFileFn _renameFileFn;
  final ProcessRunnerFn _runProcess;
  bool? _hasPdfToText;

  static Future<File> _defaultRename(String sourcePath, String destinationPath) {
    return File(sourcePath).rename(destinationPath);
  }

  @override
  Future<List<FileEntry>> listTopLevelFiles(String directoryPath) async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) {
      return const [];
    }

    final entries = <FileEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is Directory) continue;

      final isSymlink = entity is Link;
      if (entity is! File && !isSymlink) continue;

      final name = p.basename(entity.path);
      final isHidden = name.startsWith('.');
      final extension = _extractExtension(name);

      int sizeBytes = 0;
      DateTime modifiedAt = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      try {
        final stat = await entity.stat();
        if (stat.type == FileSystemEntityType.directory) {
          continue;
        }
        sizeBytes = stat.size;
        modifiedAt = stat.modified.toUtc();
      } catch (_) {
        // Broken symlink or unreadable stat; keep safe defaults for SafetyGuard.
      }

      entries.add(
        FileEntry(
          path: entity.path,
          name: name,
          extension: extension,
          sizeBytes: sizeBytes,
          modifiedAt: modifiedAt,
          isSymlink: isSymlink,
          isHidden: isHidden,
        ),
      );
    }

    return entries;
  }

  static String _extractExtension(String filename) {
    final dotIndex = filename.lastIndexOf('.');
    // Dotfiles without another extension (e.g., ".bashrc") have no extension.
    if (dotIndex <= 0 || dotIndex == filename.length - 1) {
      return '';
    }
    return filename.substring(dotIndex + 1).toLowerCase();
  }

  @override
  Future<bool> exists(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    return type != FileSystemEntityType.notFound;
  }

  @override
  Future<void> ensureDirectory(String path) async {
    await Directory(path).create(recursive: true);
  }

  @override
  Future<void> moveFile(String sourcePath, String destinationPath) async {
    if (p.normalize(sourcePath) == p.normalize(destinationPath)) {
      return;
    }

    await ensureDirectory(p.dirname(destinationPath));

    try {
      await _renameFileFn(sourcePath, destinationPath);
    } on FileSystemException catch (e) {
      if (e.osError?.errorCode == _exdevErrno) {
        await _copyVerifyDelete(sourcePath, destinationPath);
        return;
      }
      rethrow;
    }
  }

  Future<void> _copyVerifyDelete(
    String sourcePath,
    String destinationPath,
  ) async {
    final srcFile = File(sourcePath);
    final srcLength = await srcFile.length();
    final copied = await srcFile.copy(destinationPath);
    final destLength = await copied.length();

    if (destLength != srcLength) {
      if (await copied.exists()) {
        await copied.delete();
      }
      throw FileSystemException(
        'Cross-device copy verification failed: expected $srcLength bytes, got $destLength bytes',
        destinationPath,
      );
    }

    await srcFile.delete();
  }

  @override
  Future<Stream<List<int>>> openRead(String path) async {
    return File(path).openRead();
  }

  @override
  Future<bool> isDirectoryEmpty(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) return false;
    return await dir.list(followLinks: false).isEmpty;
  }

  @override
  Future<void> deleteEmptyDirectory(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) return;
    if (await isDirectoryEmpty(path)) {
      await dir.delete(recursive: false);
    }
  }

  @override
  Future<String?> extractTextSnippet(String path, {int maxChars = 800}) async {
    final ext = _extractExtension(p.basename(path));
    if (_plainTextExtensions.contains(ext)) {
      return _extractPlainText(path, maxChars: maxChars);
    }
    if (ext == 'pdf') {
      return _extractPdfText(path, maxChars: maxChars);
    }
    return null;
  }

  Future<String?> _extractPlainText(String path, {required int maxChars}) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final maxBytes = maxChars * 4;
      final bytes = <int>[];
      await for (final chunk in file.openRead(0, maxBytes)) {
        bytes.addAll(chunk);
        if (bytes.length >= maxBytes) break;
      }
      if (bytes.isEmpty) return '';
      final text = utf8.decode(bytes, allowMalformed: true);
      return text.length > maxChars ? text.substring(0, maxChars) : text;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _extractPdfText(String path, {required int maxChars}) async {
    try {
      if (!await _isPdfToTextAvailable()) {
        return null;
      }
      final result = await _runProcess(
        'pdftotext',
        ['-l', '1', path, '-'],
      ).timeout(const Duration(seconds: 2));

      if (result.exitCode != 0) return null;
      final output = result.stdout?.toString() ?? '';
      final trimmed = output.trim();
      if (trimmed.isEmpty) return null;
      return trimmed.length > maxChars ? trimmed.substring(0, maxChars) : trimmed;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _isPdfToTextAvailable() async {
    if (_hasPdfToText != null) return _hasPdfToText!;
    try {
      final result = await _runProcess('which', const ['pdftotext']);
      _hasPdfToText = result.exitCode == 0;
    } catch (_) {
      _hasPdfToText = false;
    }
    return _hasPdfToText!;
  }
}
