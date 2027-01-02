import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AndroidStorageBridge parses multi-stage extraction layoutBlocks and metadata', () async {
    const channel = MethodChannel('com.ordo.android/storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'extractFileContent') {
        return <String, dynamic>{
          'sourcePath': '/storage/emulated/0/Download/NOC26CS150S684702029.pdf',
          'fileName': 'NOC26CS150S684702029.pdf',
          'extension': '.pdf',
          'fileSizeBytes': 94000,
          'modifiedAtMs': 1798873200000,
          'extractionSource': 'pdfPageOcr',
          'rawText': 'NPTEL Hall Ticket\nCourse Name | CS150 Cloud Computing',
          'titleLines': ['NPTEL Hall Ticket'],
          'headings': ['Course Name | CS150 Cloud Computing'],
          'ocrBlocks': ['NPTEL Hall Ticket'],
          'layoutBlocks': [
            {
              'text': 'Course Name',
              'pageIndex': 0,
              'left': 0.1,
              'top': 0.2,
              'right': 0.35,
              'bottom': 0.24,
              'height': 0.04,
              'isHeaderRegion': true,
              'isFooterRegion': false,
            },
            {
              'text': 'CS150 Cloud Computing',
              'pageIndex': 0,
              'left': 0.4,
              'top': 0.2,
              'right': 0.85,
              'bottom': 0.24,
              'height': 0.04,
              'isHeaderRegion': true,
              'isFooterRegion': false,
            },
          ],
          'secondaryTextBlocks': ['Exam Date: 18 Oct 2026'],
          'metadataFields': {'title': 'NPTEL Hall Ticket'},
          'extractionStagesRun': ['stage1', 'stage2'],
          'processingMs': 142,
          'pageCount': 1,
          'isTruncated': false,
          'isEncrypted': false,
          'isUnsupported': false,
        };
      }
      return null;
    });

    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final bridge = AndroidStorageBridge();
    final content = await bridge.extractFileContent(
      sourcePath: '/storage/emulated/0/Download/NOC26CS150S684702029.pdf',
    );

    expect(content.extractionSource, ExtractionSource.pdfPageOcr);
    expect(content.layoutBlocks.length, 2);
    expect(content.layoutBlocks.first.text, 'Course Name');
    expect(content.secondaryTextBlocks, ['Exam Date: 18 Oct 2026']);
    expect(content.metadataFields['title'], 'NPTEL Hall Ticket');
    expect(content.extractionStagesRun, ['stage1', 'stage2']);
    expect(content.processingMs, 142);

    final paths = AndroidStoragePaths(rootDir: '/data/user/0/com.ordo/files/ordo');
    expect(paths.personalizationRulesFilePath, endsWith('personalization_rules.json'));
  });
}
