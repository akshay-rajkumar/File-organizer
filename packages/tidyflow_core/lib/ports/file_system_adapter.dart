import '../models/file_entry.dart';

abstract class FileSystemAdapter {
  Future<List<FileEntry>> listTopLevelFiles(String directoryPath);
  Future<bool> exists(String path);
  Future<void> ensureDirectory(String path);
  Future<void> moveFile(String sourcePath, String destinationPath);
  Future<Stream<List<int>>> openRead(String path);
  Future<bool> isDirectoryEmpty(String path);
  Future<void> deleteEmptyDirectory(String path);
  Future<String?> extractTextSnippet(String path, {int maxChars = 800});
}

/// Optional interface allowing adapters (such as Android SAF via Kotlin) to
/// compute SHA-256 digests natively without streaming large payloads over IPC.
abstract class NativeHashFileSystemAdapter implements FileSystemAdapter {
  Future<String?> computeSha256(String path);
}

/// Convenience base class implementing [NativeHashFileSystemAdapter] with a
/// default `null` fallback so [DuplicateDetector] streams via [openRead].
abstract class BaseFileSystemAdapter implements NativeHashFileSystemAdapter {
  @override
  Future<String?> computeSha256(String path) async => null;
}
