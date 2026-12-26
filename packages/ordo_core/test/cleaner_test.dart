import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ordo_core/ordo_core.dart';

void main() {
  late Directory sandboxDir;
  late String rootPath;
  final oldTimestamp = DateTime.utc(2026, 12, 18, 12, 0, 0);

  setUp(() async {
    sandboxDir = await Directory.systemTemp.createTemp('tidyflow_cleaner_test_');
    rootPath = sandboxDir.path;
  });

  tearDown(() async {
    if (await sandboxDir.exists()) {
      await sandboxDir.delete(recursive: true);
    }
  });

  File createTestFile(
    String relativePath,
    List<int> bytes, {
    DateTime? modifiedAt,
  }) {
    final fullPath = p.joinAll([rootPath, ...relativePath.split('/')]);
    final file = File(fullPath);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes);
    file.setLastModifiedSync(modifiedAt ?? oldTimestamp);
    return file;
  }

  Directory createEmptyDir(String relativePath) {
    final fullPath = p.joinAll([rootPath, ...relativePath.split('/')]);
    final dir = Directory(fullPath);
    dir.createSync(recursive: true);
    return dir;
  }

  group('CleanerGuard', () {
    test('protects Android scoped directories, .nomedia, and recent files', () {
      final fixedNow = DateTime.utc(2026, 12, 20, 12, 0, 0);
      final guard = CleanerGuard(clock: () => fixedNow);

      expect(
        CleanerGuard.isProtectedPath(
          p.join(rootPath, 'Android', 'data', 'app', 'a.tmp'),
        ),
        isTrue,
      );
      expect(
        CleanerGuard.isProtectedPath(
          p.join(rootPath, 'Android', 'obb', 'game', 'a.obb'),
        ),
        isTrue,
      );
      expect(
        CleanerGuard.isProtectedPath(
          p.join(rootPath, 'Android', 'sandbox', 'pkg', 'x.log'),
        ),
        isTrue,
      );
      expect(
        CleanerGuard.isProtectedPath(p.join(rootPath, 'DCIM', '.nomedia')),
        isTrue,
      );
      expect(
        CleanerGuard.isProtectedPath(p.join(rootPath, 'Download', 'old.tmp')),
        isFalse,
      );

      expect(
        guard.isTooRecent(fixedNow.subtract(const Duration(seconds: 20))),
        isTrue,
      );
      expect(
        guard.isTooRecent(fixedNow.subtract(const Duration(seconds: 90))),
        isFalse,
      );
    });

    test('identifies standard root directories', () {
      for (final name in const [
        'Download',
        'Downloads',
        'DCIM',
        'Documents',
        'Pictures',
        'Movies',
        'Music',
        'Alarms',
        'Notifications',
        'Ringtones',
        'Podcasts',
        'Android',
      ]) {
        expect(
          CleanerGuard.isStandardRootDirectory(
            p.join(rootPath, name),
            rootPath: rootPath,
          ),
          isTrue,
        );
      }
      expect(
        CleanerGuard.isStandardRootDirectory(
          p.join(rootPath, 'CustomEmptyFolder'),
          rootPath: rootPath,
        ),
        isFalse,
      );
    });
  });

  group('JunkAndClutterScanner', () {
    test(
      'finds junk, thumbnails, APKs, and nested empty folders while respecting guards',
      () {
        createTestFile('Download/cache.tmp', List.filled(100, 1));
        createTestFile('Download/crash.log', List.filled(200, 2));
        createTestFile('Download/recent.tmp', List.filled(50, 3), modifiedAt: DateTime.now());
        createTestFile('DCIM/.thumbnails/thumb1.jpg', List.filled(300, 4));
        createTestFile('Pictures/.thumbnails/thumb2.jpg', List.filled(400, 5));
        createTestFile('Download/installer.apk', List.filled(500, 6));
        createTestFile('Documents/bundle.apks', List.filled(600, 7));
        createTestFile('Android/data/com.example/secret.tmp', List.filled(700, 8));
        createTestFile('DCIM/.nomedia', [1]);

        createEmptyDir('Download');
        createEmptyDir('DCIM');
        createEmptyDir('EmptyRoot');
        createEmptyDir('NestedParent/NestedChild/DeepEmpty');

        final scanner = JunkAndClutterScanner();
        final output = scanner.scanSync(rootPath);

        final junkNames = output.junkItems.map((e) => e.name).toSet();
        expect(junkNames, containsAll(['cache.tmp', 'crash.log', 'thumb1.jpg', 'thumb2.jpg']));
        expect(junkNames, isNot(contains('recent.tmp')));
        expect(junkNames, isNot(contains('secret.tmp')));
        expect(junkNames, isNot(contains('.nomedia')));

        final apkNames = output.apkItems.map((e) => e.name).toSet();
        expect(apkNames, equals({'installer.apk', 'bundle.apks'}));

        final emptyPaths = output.emptyFolders.map((e) => e.path).toSet();
        expect(emptyPaths, isNot(contains(p.join(rootPath, 'Download'))));
        expect(emptyPaths, isNot(contains(p.join(rootPath, 'DCIM'))));
        expect(emptyPaths, contains(p.join(rootPath, 'EmptyRoot')));
        expect(
          emptyPaths,
          contains(p.join(rootPath, 'NestedParent', 'NestedChild', 'DeepEmpty')),
        );
        expect(
          emptyPaths,
          contains(p.join(rootPath, 'NestedParent', 'NestedChild')),
        );
        expect(emptyPaths, contains(p.join(rootPath, 'NestedParent')));

        expect(output.categoryBytes[StorageMediaBucket.apks], 1100);
        expect(output.categoryBytes[StorageMediaBucket.images], 700);
      },
    );
  });

  group('GlobalDuplicateScanner', () {
    test(
      'groups identical files oldest-first and distinguishes different files of equal size',
      () async {
        final olderTime = DateTime.utc(2026, 12, 10, 8, 0, 0);
        final newerTime = DateTime.utc(2026, 12, 15, 9, 0, 0);
        final payloadA = List<int>.generate(12000, (i) => (i * 7) % 256);
        final payloadB = List<int>.generate(12000, (i) => (i * 13 + 3) % 256);

        final orig = createTestFile('Download/original.bin', payloadA, modifiedAt: olderTime);
        final copy = createTestFile('Documents/copy.bin', payloadA, modifiedAt: newerTime);
        createTestFile('Pictures/different_same_size.bin', payloadB, modifiedAt: newerTime);
        createTestFile('Music/unique.mp3', List.filled(4096, 9), modifiedAt: olderTime);
        createTestFile('Android/data/hidden_dup.bin', payloadA, modifiedAt: newerTime);

        final scanner = GlobalDuplicateScanner();
        final groups = await scanner.scan(rootPath);

        expect(groups, hasLength(1));
        final group = groups.single;
        expect(group.fileSizeBytes, 12000);
        expect(group.reclaimableBytes, 12000);
        expect(group.files.map((e) => e.path).toList(), [orig.path, copy.path]);
      },
    );
  });

  group('LargeFilesScanner', () {
    test('filters by threshold and sorts largest first', () {
      createTestFile('Movies/huge.mkv', List.filled(300, 1));
      createTestFile('Download/medium.zip', List.filled(150, 2));
      createTestFile('Documents/small.pdf', List.filled(50, 3));

      final scanner = LargeFilesScanner();
      final results = scanner.scanSync(rootPath, thresholdBytes: 100);

      expect(results.map((e) => e.name).toList(), ['huge.mkv', 'medium.zip']);
      expect(results.first.sizeBytes, 300);
    });
  });

  group('WhatsAppMediaScanner', () {
    test('maps modern WhatsApp and legacy buckets and skips .nomedia', () {
      createTestFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video/Sent/vid_sent.mp4',
        List.filled(400, 1),
      );
      createTestFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video/vid_recv.mp4',
        List.filled(300, 2),
      );
      createTestFile(
        'Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Images/Sent/img_sent.jpg',
        List.filled(200, 3),
      );
      createTestFile(
        'WhatsApp/Media/WhatsApp Images/img_legacy.jpg',
        List.filled(150, 4),
      );
      createTestFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents/doc.pdf',
        List.filled(120, 5),
      );
      createTestFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Voice Notes/202650/ptt.opus',
        List.filled(80, 6),
      );
      createTestFile(
        'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/.nomedia',
        [1],
      );

      final scanner = WhatsAppMediaScanner();
      final buckets = scanner.scanSync(rootPath);

      expect(buckets['Sent Videos']?.map((e) => e.name), ['vid_sent.mp4']);
      expect(buckets['Received Videos']?.map((e) => e.name), ['vid_recv.mp4']);
      expect(buckets['Sent Images']?.map((e) => e.name), ['img_sent.jpg']);
      expect(buckets['Received Images']?.map((e) => e.name), ['img_legacy.jpg']);
      expect(buckets['Documents']?.map((e) => e.name), ['doc.pdf']);
      expect(buckets['Audio & Voice Notes']?.map((e) => e.name), ['ptt.opus']);
    });
  });

  group('SafeCleanerExecutor', () {
    test('deletes files and nested empty dirs deepest-first while blocking protected paths', () {
      final junkFile = createTestFile('EmptyTree/a/b/temp.tmp', List.filled(256, 7));
      final protectedFile = createTestFile('Android/data/keep.tmp', List.filled(128, 8));
      final dirB = Directory(p.join(rootPath, 'EmptyTree', 'a', 'b'));
      final dirA = Directory(p.join(rootPath, 'EmptyTree', 'a'));
      final dirRoot = Directory(p.join(rootPath, 'EmptyTree'));

      final items = [
        CleanableItem(
          path: junkFile.path,
          name: 'temp.tmp',
          sizeBytes: 256,
          modifiedAt: oldTimestamp,
          category: CleanCategory.junkAndTemp,
          reason: 'Temporary file',
        ),
        CleanableItem(
          path: protectedFile.path,
          name: 'keep.tmp',
          sizeBytes: 128,
          modifiedAt: oldTimestamp,
          category: CleanCategory.junkAndTemp,
          reason: 'Should be blocked',
        ),
        CleanableItem(
          path: dirRoot.path,
          name: 'EmptyTree',
          sizeBytes: 0,
          modifiedAt: oldTimestamp,
          category: CleanCategory.emptyFolders,
          reason: 'Empty folder',
          isDirectory: true,
        ),
        CleanableItem(
          path: dirA.path,
          name: 'a',
          sizeBytes: 0,
          modifiedAt: oldTimestamp,
          category: CleanCategory.emptyFolders,
          reason: 'Empty folder',
          isDirectory: true,
        ),
        CleanableItem(
          path: dirB.path,
          name: 'b',
          sizeBytes: 0,
          modifiedAt: oldTimestamp,
          category: CleanCategory.emptyFolders,
          reason: 'Empty folder',
          isDirectory: true,
        ),
      ];

      final progressEvents = <(int, int, String, int)>[];
      final executor = SafeCleanerExecutor();
      final report = executor.executeSync(
        items,
        onProgress: (deletedSoFar, totalCount, fileName, bytesSoFar) {
          progressEvents.add((deletedSoFar, totalCount, fileName, bytesSoFar));
        },
      );

      expect(report.deletedCount, 4);
      expect(report.failedCount, 1);
      expect(report.reclaimedBytes, 256);
      expect(progressEvents, hasLength(5));
      expect(progressEvents.first.$1, 1);
      expect(progressEvents.first.$2, 5);
      expect(progressEvents.first.$3, 'temp.tmp');
      expect(progressEvents.first.$4, 256);
      expect(progressEvents.last.$1, 4);
      expect(junkFile.existsSync(), isFalse);
      expect(dirB.existsSync(), isFalse);
      expect(dirA.existsSync(), isFalse);
      expect(dirRoot.existsSync(), isFalse);
      expect(protectedFile.existsSync(), isTrue);
    });
  });

  group('Linux cleaner profile & LinuxCacheAndTrashScanner', () {
    test('blocks Linux system roots and sensitive user directories', () {
      for (final blocked in const [
        '/',
        '/bin/sh',
        '/boot/vmlinuz',
        '/etc/passwd',
        '/lib/x86_64-linux-gnu/libc.so.6',
        '/usr/bin/env',
        '/var/log/syslog',
        '/home/alice/.ssh/id_ed25519',
        '/home/alice/.gnupg/secring.gpg',
        '/home/alice/.pki/nssdb/cert9.db',
        '/home/alice/.config/gtk-3.0/settings.ini',
        '/home/alice/.local/share/keyrings/login.keyring',
        '/home/alice/.local/share/ordo/history/batch.json',
        '/home/alice/Projects/app/.git/HEAD',
      ]) {
        expect(CleanerGuard.isProtectedPath(blocked), isTrue, reason: blocked);
      }

      expect(
        CleanerGuard.isProtectedPath('/home/alice/.local/share/Trash/files/old.txt'),
        isFalse,
      );
      expect(
        CleanerGuard.isProtectedPath('/home/alice/.cache/thumbnails/normal/thumb.png'),
        isFalse,
      );
    });

    test('detects Linux installers, swap/tilde junk, and user Trash/cache buckets', () async {
      final home = Directory('/tmp/ordo_sandbox/core_linux_${DateTime.now().microsecondsSinceEpoch}');
      await home.create(recursive: true);
      addTearDown(() async {
        if (await home.exists()) await home.delete(recursive: true);
      });

      File writeAt(String rel, int bytes) {
        final f = File(p.joinAll([home.path, ...rel.split('/')]));
        f.parent.createSync(recursive: true);
        f.writeAsBytesSync(List<int>.filled(bytes, 5));
        f.setLastModifiedSync(oldTimestamp);
        return f;
      }

      writeAt('Downloads/app.deb', 500);
      writeAt('Downloads/Tool.AppImage', 700);
      writeAt('Downloads/my-app-installer.tar.gz', 600);
      writeAt('Downloads/normal_photos.zip', 800);
      writeAt('Documents/non_downloads.deb', 400);
      writeAt('Documents/.draft.dart.swp', 120);
      writeAt('Documents/notes.txt~', 90);
      writeAt('.ssh/id_rsa', 256);
      writeAt('Documents/repo/.git/HEAD', 64);
      writeAt('.local/share/Trash/files/trashed_video.mp4', 1024);
      writeAt('.cache/thumbnails/normal/thumb1.png', 200);
      writeAt('.cache/pip/wheel.whl', 300);

      final junkOut = JunkAndClutterScanner(
        includeLinuxInstallers: true,
        includeLinuxSwapAndTilde: true,
      ).scanSync(
        home.path,
        explicitRoots: [
          p.join(home.path, 'Downloads'),
          p.join(home.path, 'Documents'),
        ],
      );

      expect(
        junkOut.installerItems.map((e) => e.name),
        unorderedEquals(['app.deb', 'Tool.AppImage', 'my-app-installer.tar.gz']),
      );
      expect(
        junkOut.junkItems.map((e) => e.name),
        unorderedEquals(['.draft.dart.swp', 'notes.txt~']),
      );

      final buckets = LinuxCacheAndTrashScanner().scanSync(home.path);
      expect(buckets[LinuxCacheAndTrashScanner.bucketTrash]?.single.name, 'trashed_video.mp4');
      expect(buckets[LinuxCacheAndTrashScanner.bucketThumbnails]?.single.name, 'thumb1.png');
      expect(buckets[LinuxCacheAndTrashScanner.bucketPip]?.single.name, 'wheel.whl');
    });
  });
}
