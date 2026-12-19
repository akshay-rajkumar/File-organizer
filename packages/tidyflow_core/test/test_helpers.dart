import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:tidyflow_core/tidyflow_core.dart';

class InMemoryFileSystemAdapter implements FileSystemAdapter {
  final Map<String, _MemoryFile> _files = {};
  final Set<String> _dirs = {'/'};
  final Set<String> failMoveForPaths = {};
  final List<String> openReadCalls = [];

  FileEntry putFile(
    String path,
    List<int> bytes, {
    DateTime? modifiedAt,
    bool isSymlink = false,
    String? textSnippet,
  }) {
    final norm = p.normalize(path);
    _ensureParentDirs(norm);
    final name = p.basename(norm);
    final dotIdx = name.lastIndexOf('.');
    final ext = (dotIdx > 0 && dotIdx < name.length - 1)
        ? name.substring(dotIdx + 1).toLowerCase()
        : '';
    final mod = (modifiedAt ?? DateTime.utc(2026, 12, 1)).toUtc();
    _files[norm] = _MemoryFile(
      bytes: Uint8List.fromList(bytes),
      modifiedAt: mod,
      isSymlink: isSymlink,
      textSnippet: textSnippet,
    );
    return FileEntry(
      path: norm,
      name: name,
      extension: ext,
      sizeBytes: bytes.length,
      modifiedAt: mod,
      isSymlink: isSymlink,
      isHidden: name.startsWith('.'),
    );
  }

  void _ensureParentDirs(String filePath) {
    var dir = p.dirname(filePath);
    while (dir.isNotEmpty && dir != '/' && dir != '.') {
      _dirs.add(p.normalize(dir));
      final parent = p.dirname(dir);
      if (parent == dir) break;
      dir = parent;
    }
    _dirs.add('/');
  }

  @override
  Future<void> deleteEmptyDirectory(String path) async {
    final norm = p.normalize(path);
    if (await isDirectoryEmpty(norm)) {
      _dirs.remove(norm);
    }
  }

  @override
  Future<void> ensureDirectory(String path) async {
    final norm = p.normalize(path);
    _ensureParentDirs(p.join(norm, 'placeholder'));
    _dirs.add(norm);
  }

  @override
  Future<bool> exists(String path) async {
    final norm = p.normalize(path);
    return _files.containsKey(norm) || _dirs.contains(norm);
  }

  @override
  Future<String?> extractTextSnippet(String path, {int maxChars = 800}) async {
    final norm = p.normalize(path);
    final file = _files[norm];
    if (file == null) return null;
    if (file.textSnippet != null) {
      return file.textSnippet!.length > maxChars
          ? file.textSnippet!.substring(0, maxChars)
          : file.textSnippet;
    }
    final text = utf8.decode(file.bytes, allowMalformed: true);
    return text.length > maxChars ? text.substring(0, maxChars) : text;
  }

  @override
  Future<bool> isDirectoryEmpty(String path) async {
    final norm = p.normalize(path);
    if (!_dirs.contains(norm)) return false;
    for (final filePath in _files.keys) {
      if (p.dirname(filePath) == norm) return false;
    }
    for (final dir in _dirs) {
      if (dir != norm && p.dirname(dir) == norm) return false;
    }
    return true;
  }

  @override
  Future<List<FileEntry>> listTopLevelFiles(String directoryPath) async {
    final norm = p.normalize(directoryPath);
    final result = <FileEntry>[];
    for (final entry in _files.entries) {
      if (p.dirname(entry.key) == norm) {
        final name = p.basename(entry.key);
        final dotIdx = name.lastIndexOf('.');
        final ext = (dotIdx > 0 && dotIdx < name.length - 1)
            ? name.substring(dotIdx + 1).toLowerCase()
            : '';
        result.add(
          FileEntry(
            path: entry.key,
            name: name,
            extension: ext,
            sizeBytes: entry.value.bytes.length,
            modifiedAt: entry.value.modifiedAt,
            isSymlink: entry.value.isSymlink,
            isHidden: name.startsWith('.'),
          ),
        );
      }
    }
    return result;
  }

  @override
  Future<void> moveFile(String sourcePath, String destinationPath) async {
    final src = p.normalize(sourcePath);
    final dst = p.normalize(destinationPath);
    if (failMoveForPaths.contains(src)) {
      throw StateError('Simulated locked file error for $src');
    }
    final file = _files.remove(src);
    if (file == null) {
      throw StateError('Source not found: $src');
    }
    _ensureParentDirs(dst);
    _files[dst] = file;
  }

  @override
  Future<Stream<List<int>>> openRead(String path) async {
    final norm = p.normalize(path);
    openReadCalls.add(norm);
    final file = _files[norm];
    if (file == null) {
      throw StateError('File not found: $norm');
    }
    return Stream<List<int>>.value(file.bytes);
  }
}

class _MemoryFile {
  _MemoryFile({
    required this.bytes,
    required this.modifiedAt,
    required this.isSymlink,
    this.textSnippet,
  });

  final Uint8List bytes;
  final DateTime modifiedAt;
  final bool isSymlink;
  final String? textSnippet;
}
