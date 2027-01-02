import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/smart_rename_models.dart';

/// Port implemented by platform adapters (e.g. Android ML Kit OCR + PdfRenderer,
/// desktop PDFium/OCR, or pure-Dart text readers) to extract bounded content.
abstract class ContentExtractorPort {
  bool supportsExtension(String extension);

  Future<ExtractedContent> extract({
    required String sourcePath,
    String? sourceUri,
    String? mimeType,
    int maxChars = 16000,
    int maxPages = 3,
  });
}

/// Port implemented by platform adapters to perform safe, non-overwriting,
/// same-directory renames (MediaStore DISPLAY_NAME, SAF DocumentsContract, or
/// direct POSIX rename) without copy-and-delete fallbacks.
abstract class SafeRenamePort {
  Future<bool> canRenameDirectly(String sourcePath, {String? sourceUri});

  Future<SafeRenameOutcome> renameFile(SafeRenameRequest request);
}

/// Bounded pure-Dart extractor for plain-text formats (.txt, .md, .csv, .json,
/// .log, .yaml, .yml, .xml). Safely tolerates corrupt UTF-8 and large files.
class TextFileContentExtractor implements ContentExtractorPort {
  const TextFileContentExtractor({
    this.maxBytes = 128 * 1024,
  });

  final int maxBytes;

  static const Set<String> _textExtensions = {
    '.txt',
    '.md',
    '.csv',
    '.json',
    '.log',
    '.yaml',
    '.yml',
    '.xml',
  };

  @override
  bool supportsExtension(String extension) {
    final ext = extension.startsWith('.')
        ? extension.toLowerCase()
        : '.${extension.toLowerCase()}';
    return _textExtensions.contains(ext);
  }

  @override
  Future<ExtractedContent> extract({
    required String sourcePath,
    String? sourceUri,
    String? mimeType,
    int maxChars = 16000,
    int maxPages = 3,
  }) async {
    final file = File(sourcePath);
    final fileName = p.basename(sourcePath);
    final ext = p.extension(sourcePath).toLowerCase();

    if (!await file.exists()) {
      return ExtractedContent(
        sourcePath: sourcePath,
        fileName: fileName,
        extension: ext,
        fileSizeBytes: 0,
        modifiedAt: DateTime.now(),
        extractionSource: ExtractionSource.unsupported,
        isUnsupported: true,
        warningMessage: 'File no longer exists.',
      );
    }

    final stat = await file.stat();
    if (!supportsExtension(ext)) {
      return ExtractedContent(
        sourcePath: sourcePath,
        fileName: fileName,
        extension: ext,
        fileSizeBytes: stat.size,
        modifiedAt: stat.modified,
        extractionSource: ExtractionSource.unsupported,
        isUnsupported: true,
        warningMessage: 'Unsupported text format.',
      );
    }

    if (stat.size == 0) {
      return ExtractedContent(
        sourcePath: sourcePath,
        fileName: fileName,
        extension: ext,
        fileSizeBytes: 0,
        modifiedAt: stat.modified,
        extractionSource: ExtractionSource.plainText,
        rawText: '',
        warningMessage: 'File is empty.',
      );
    }

    final bytesBuilder = <int>[];
    final cap = maxBytes;
    var truncated = false;
    final stream = file.openRead(0, cap + 1);
    await for (final chunk in stream) {
      if (bytesBuilder.length + chunk.length > cap) {
        final remaining = cap - bytesBuilder.length;
        if (remaining > 0) {
          bytesBuilder.addAll(chunk.take(remaining));
        }
        truncated = true;
        break;
      }
      bytesBuilder.addAll(chunk);
    }

    // Detect NUL bytes in binary files mislabeled as .txt.
    final nulCount = bytesBuilder.where((b) => b == 0).length;
    if (bytesBuilder.isNotEmpty && nulCount / bytesBuilder.length > 0.1) {
      return ExtractedContent(
        sourcePath: sourcePath,
        fileName: fileName,
        extension: ext,
        fileSizeBytes: stat.size,
        modifiedAt: stat.modified,
        extractionSource: ExtractionSource.filenameOnly,
        rawText: '',
        warningMessage: 'Binary data inside text file; falling back safely.',
      );
    }

    var text = utf8.decode(bytesBuilder, allowMalformed: true);
    if (text.length > maxChars) {
      text = text.substring(0, maxChars);
      truncated = true;
    }

    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    return ExtractedContent(
      sourcePath: sourcePath,
      fileName: fileName,
      extension: ext,
      mimeType: mimeType,
      fileSizeBytes: stat.size,
      modifiedAt: stat.modified,
      extractionSource: ExtractionSource.plainText,
      rawText: text,
      titleLines: lines.take(2).toList(),
      headings: lines.take(6).toList(),
      isTruncated: truncated || stat.size > cap,
    );
  }
}

/// Orchestrates built-in text extraction plus optional platform-specific
/// extractors (PDF text/OCR + image OCR).
class ContentExtractionService {
  ContentExtractionService({
    List<ContentExtractorPort>? extractors,
  }) : _extractors = extractors ?? [const TextFileContentExtractor()];

  final List<ContentExtractorPort> _extractors;

  bool supportsExtension(String extension) {
    return _extractors.any((e) => e.supportsExtension(extension));
  }

  Future<ExtractedContent> extract({
    required String sourcePath,
    String? sourceUri,
    String? mimeType,
    int maxChars = 16000,
    int maxPages = 3,
  }) async {
    final ext = p.extension(sourcePath).toLowerCase();
    final fileName = p.basename(sourcePath);

    for (final extractor in _extractors) {
      if (extractor.supportsExtension(ext)) {
        return extractor.extract(
          sourcePath: sourcePath,
          sourceUri: sourceUri,
          mimeType: mimeType,
          maxChars: maxChars,
          maxPages: maxPages,
        );
      }
    }

    final file = File(sourcePath);
    final exists = await file.exists();
    final stat = exists ? await file.stat() : null;
    return ExtractedContent(
      sourcePath: sourcePath,
      fileName: fileName,
      extension: ext,
      mimeType: mimeType,
      fileSizeBytes: stat?.size ?? 0,
      modifiedAt: stat?.modified ?? DateTime.now(),
      extractionSource: ExtractionSource.unsupported,
      isUnsupported: true,
      warningMessage: ext.isEmpty
          ? 'Files without an extension are currently unsupported.'
          : 'Format $ext is not supported for content rename yet.',
    );
  }
}

/// Pure-Dart same-directory POSIX safe rename adapter (for tests, Linux, and
/// direct filesystem paths where native storage mediation is unnecessary).
/// Never moves across folders, never changes extensions, and never overwrites.
class DirectFileSafeRenameAdapter implements SafeRenamePort {
  const DirectFileSafeRenameAdapter();

  @override
  Future<bool> canRenameDirectly(String sourcePath, {String? sourceUri}) async {
    if (sourceUri != null && sourceUri.startsWith('content://')) {
      return false;
    }
    return File(sourcePath).exists();
  }

  @override
  Future<SafeRenameOutcome> renameFile(SafeRenameRequest request) async {
    final oldName = p.basename(request.sourcePath);
    final newName = request.newFileName.trim();

    if (newName.isEmpty ||
        newName.contains('/') ||
        newName.contains('\\') ||
        newName.contains('..')) {
      return SafeRenameOutcome(
        success: false,
        sourcePath: request.sourcePath,
        oldFileName: oldName,
        newFileName: newName,
        errorCode: 'INVALID_NAME',
        errorMessage: 'Target filename contains invalid path characters.',
      );
    }

    final oldExt = p.extension(oldName).toLowerCase();
    final newExt = p.extension(newName).toLowerCase();
    if (oldExt != newExt) {
      return SafeRenameOutcome(
        success: false,
        sourcePath: request.sourcePath,
        oldFileName: oldName,
        newFileName: newName,
        errorCode: 'EXTENSION_MISMATCH',
        errorMessage: 'Rename cannot alter the original file extension.',
      );
    }

    final sourceFile = File(request.sourcePath);
    if (!await sourceFile.exists()) {
      return SafeRenameOutcome(
        success: false,
        sourcePath: request.sourcePath,
        oldFileName: oldName,
        newFileName: newName,
        errorCode: 'NOT_FOUND',
        errorMessage: 'Source file no longer exists.',
      );
    }

    final parentDir = p.dirname(request.sourcePath);
    final targetPath = p.join(parentDir, newName);

    if (request.sourcePath == targetPath) {
      final stat = await sourceFile.stat();
      return SafeRenameOutcome(
        success: true,
        sourcePath: request.sourcePath,
        newPath: targetPath,
        oldFileName: oldName,
        newFileName: newName,
        mechanism: 'noop',
        fileSizeBytes: stat.size,
      );
    }

    // Revalidate case-insensitive conflict right before execution.
    final parent = Directory(parentDir);
    if (await parent.exists()) {
      await for (final entity in parent.list(followLinks: false)) {
        final siblingName = p.basename(entity.path);
        if (siblingName.toLowerCase() == newName.toLowerCase() &&
            siblingName.toLowerCase() != oldName.toLowerCase()) {
          return SafeRenameOutcome(
            success: false,
            sourcePath: request.sourcePath,
            oldFileName: oldName,
            newFileName: newName,
            errorCode: 'TARGET_EXISTS',
            errorMessage: 'A file named "$siblingName" already exists.',
          );
        }
      }
    }

    if (await File(targetPath).exists() &&
        oldName.toLowerCase() != newName.toLowerCase()) {
      return SafeRenameOutcome(
        success: false,
        sourcePath: request.sourcePath,
        oldFileName: oldName,
        newFileName: newName,
        errorCode: 'TARGET_EXISTS',
        errorMessage: 'Target filename already exists.',
      );
    }

    try {
      final renamed = await sourceFile.rename(targetPath);
      final verified = await renamed.exists();
      if (!verified) {
        return SafeRenameOutcome(
          success: false,
          sourcePath: request.sourcePath,
          oldFileName: oldName,
          newFileName: newName,
          errorCode: 'VERIFY_FAILED',
          errorMessage: 'Renamed file could not be verified on disk.',
        );
      }
      final stat = await renamed.stat();
      return SafeRenameOutcome(
        success: true,
        sourcePath: request.sourcePath,
        newPath: renamed.path,
        oldFileName: oldName,
        newFileName: p.basename(renamed.path),
        mechanism: 'direct_fs',
        fileSizeBytes: stat.size,
      );
    } on FileSystemException catch (e) {
      return SafeRenameOutcome(
        success: false,
        sourcePath: request.sourcePath,
        oldFileName: oldName,
        newFileName: newName,
        errorCode: 'FS_ERROR',
        errorMessage: e.message,
      );
    }
  }
}
