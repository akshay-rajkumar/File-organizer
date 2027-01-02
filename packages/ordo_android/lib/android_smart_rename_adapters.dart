import 'package:ordo_core/ordo_core.dart';

import 'android_storage_bridge.dart';

/// Bridges PDF & Image extraction (.pdf, .jpg, .jpeg, .png, .webp) to native
/// Android `OcrOperations` (bundled offline ML Kit + Exif + PdfRenderer).
class AndroidNativeContentExtractor implements ContentExtractorPort {
  AndroidNativeContentExtractor(this._bridge);

  final AndroidStorageBridge _bridge;

  static const Set<String> _nativeExtensions = {
    '.pdf',
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  };

  @override
  bool supportsExtension(String extension) {
    final ext = extension.startsWith('.')
        ? extension.toLowerCase()
        : '.${extension.toLowerCase()}';
    return _nativeExtensions.contains(ext);
  }

  @override
  Future<ExtractedContent> extract({
    required String sourcePath,
    String? sourceUri,
    String? mimeType,
    int maxChars = 16000,
    int maxPages = 3,
  }) {
    return _bridge.extractFileContent(
      sourcePath: sourcePath,
      sourceUri: sourceUri,
      mimeType: mimeType,
      maxChars: maxChars,
      maxPages: maxPages,
    );
  }
}

/// Bridges safe, non-overwriting, same-directory file renames through Android
/// `SafeRenameOperations` (direct `Os.rename` / SAF `DocumentsContract` /
/// `MediaStore` + `createWriteRequest` user consent flow).
class AndroidSafeRenameAdapter implements SafeRenamePort {
  AndroidSafeRenameAdapter(this._bridge);

  final AndroidStorageBridge _bridge;

  @override
  Future<bool> canRenameDirectly(String sourcePath, {String? sourceUri}) {
    return _bridge.canRenameDirectly(sourcePath, sourceUri: sourceUri);
  }

  @override
  Future<SafeRenameOutcome> renameFile(SafeRenameRequest request) {
    return _bridge.safeRenameFile(request);
  }
}
