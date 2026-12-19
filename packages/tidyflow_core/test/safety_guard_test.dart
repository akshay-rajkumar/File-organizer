import 'package:test/test.dart';
import 'package:tidyflow_core/tidyflow_core.dart';

void main() {
  final now = DateTime.utc(2026, 12, 19, 10, 0, 0);
  final config = RuleConfig.defaults();
  const guard = SafetyGuard();

  FileEntry makeEntry({
    String name = 'file.pdf',
    String extension = 'pdf',
    bool isHidden = false,
    bool isSymlink = false,
    DateTime? modifiedAt,
  }) {
    return FileEntry(
      path: '/tmp/tidyflow_sandbox/$name',
      name: name,
      extension: extension,
      sizeBytes: 100,
      modifiedAt: modifiedAt ?? now.subtract(const Duration(minutes: 5)),
      isSymlink: isSymlink,
      isHidden: isHidden,
    );
  }

  group('SafetyGuard', () {
    test('skips hidden files', () {
      final entry = makeEntry(name: '.hidden.pdf', isHidden: true);
      expect(guard.evaluate(entry, config, now: now), isNotNull);
    });

    test('skips symlinks', () {
      final entry = makeEntry(isSymlink: true);
      expect(guard.evaluate(entry, config, now: now), contains('Symlink'));
    });

    test('skips partial download extensions', () {
      for (final ext in ['crdownload', 'part', 'tmp', 'download', 'opdownload']) {
        final entry = makeEntry(name: 'archive.$ext', extension: ext);
        expect(guard.evaluate(entry, config, now: now), contains(ext));
      }
    });

    test('skips files modified within minFileAgeSeconds', () {
      final fresh = makeEntry(
        modifiedAt: now.subtract(const Duration(seconds: 2)),
      );
      expect(guard.evaluate(fresh, config, now: now), isNotNull);
    });

    test('allows safe old-enough file', () {
      final safe = makeEntry(
        modifiedAt: now.subtract(const Duration(seconds: 30)),
      );
      expect(guard.evaluate(safe, config, now: now), isNull);
    });
  });
}
