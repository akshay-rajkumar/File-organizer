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
