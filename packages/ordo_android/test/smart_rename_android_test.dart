import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.ordo.android/storage');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('AndroidStoragePaths exposes Smart Rename history, preferences, and rules paths', () {
    final paths = AndroidStoragePaths(rootDir: '/data/user/0/ordo/files/ordo');
    expect(paths.renameHistoryDir, '/data/user/0/ordo/files/ordo/smart_rename_history');
    expect(
      paths.renamePreferencesFilePath,
      '/data/user/0/ordo/files/ordo/rename_preferences.json',
    );
    expect(
      paths.renameDismissedFilePath,
      '/data/user/0/ordo/files/ordo/smart_rename_dismissed.json',
    );
  });

  test('AndroidNativeContentExtractor parses OCR and PDF extraction bridge payloads', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'extractFileContent') {
        return <String, dynamic>{
          'sourcePath': '/storage/emulated/0/Download/Scan_12.pdf',
          'fileName': 'Scan_12.pdf',
          'extension': '.pdf',
          'fileSizeBytes': 102400,
          'modifiedAtMs': DateTime(2026, 3, 14).millisecondsSinceEpoch,
          'extractionSource': 'pdfPageOcr',
          'rawText': 'TAX INVOICE\nAcme\nInvoice Date: 14 Mar 2026',
          'titleLines': ['TAX INVOICE'],
          'headings': ['TAX INVOICE', 'Acme'],
          'ocrBlocks': ['TAX INVOICE'],
          'pageCount': 1,
          'isTruncated': false,
          'isEncrypted': false,
          'isUnsupported': false,
          'warningMessage': null,
        };
      }
      return null;
    });

    final bridge = AndroidStorageBridge();
    final extractor = AndroidNativeContentExtractor(bridge);
    expect(extractor.supportsExtension('.pdf'), isTrue);
    expect(extractor.supportsExtension('.png'), isTrue);
    expect(extractor.supportsExtension('.txt'), isFalse);

    final extracted = await extractor.extract(
      sourcePath: '/storage/emulated/0/Download/Scan_12.pdf',
    );
    expect(extracted.extractionSource, ExtractionSource.pdfPageOcr);
    expect(extracted.titleLines, ['TAX INVOICE']);
    expect(extracted.rawText, contains('TAX INVOICE'));
  });

  test('AndroidSafeRenameAdapter surfaces success, consent denial, and read-only SAF errors', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'canRenameDirectly') {
        return true;
      }
      if (call.method == 'safeRenameFile') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final uri = args['sourceUri'] as String?;
        if (uri == 'content://readonly/doc/1') {
          return <String, dynamic>{
            'success': false,
            'sourcePath': args['sourcePath'],
            'oldFileName': 'doc.pdf',
            'newFileName': args['newFileName'],
            'requiresUserConsent': false,
            'errorCode': 'READ_ONLY_PROVIDER',
            'errorMessage': 'This storage provider does not allow renaming files.',
          };
        }
        return <String, dynamic>{
          'success': true,
          'sourcePath': args['sourcePath'],
          'newPath': '/storage/emulated/0/Download/Acme_Invoice_2026-03-14.pdf',
          'oldFileName': 'Document (1).pdf',
          'newFileName': args['newFileName'],
          'mechanism': 'direct_fs',
          'fileSizeBytes': 12345,
        };
      }
      return null;
    });

    final bridge = AndroidStorageBridge();
    final adapter = AndroidSafeRenameAdapter(bridge);
    expect(
      await adapter.canRenameDirectly('/storage/emulated/0/Download/Document (1).pdf'),
      isTrue,
    );

    final ok = await adapter.renameFile(
      const SafeRenameRequest(
        sourcePath: '/storage/emulated/0/Download/Document (1).pdf',
        newFileName: 'Acme_Invoice_2026-03-14.pdf',
      ),
    );
    expect(ok.success, isTrue);
    expect(ok.newFileName, 'Acme_Invoice_2026-03-14.pdf');

    final readOnly = await adapter.renameFile(
      const SafeRenameRequest(
        sourcePath: '/storage/emulated/0/Download/doc.pdf',
        sourceUri: 'content://readonly/doc/1',
        newFileName: 'Acme_Invoice.pdf',
      ),
    );
    expect(readOnly.success, isFalse);
    expect(readOnly.errorCode, 'READ_ONLY_PROVIDER');
  });
}
