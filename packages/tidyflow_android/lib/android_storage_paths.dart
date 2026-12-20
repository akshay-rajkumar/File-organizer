import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// App-private file paths for TidyFlow on Android (`getApplicationSupportDirectory`),
/// keeping configuration, batch logs, and caches off shared external storage.
class AndroidStoragePaths {
  AndroidStoragePaths({required this.rootDir});

  final String rootDir;

  String get configDir => rootDir;
  String get dataDir => rootDir;
  String get rulesFilePath => p.join(rootDir, 'rules.yaml');
  String get historyDir => p.join(rootDir, 'history');
  String get aiCacheFilePath => p.join(rootDir, 'ai_cache.json');
  String get uiPreferencesFilePath => p.join(rootDir, 'ui_preferences.json');

  static Future<AndroidStoragePaths> resolve({
    Future<Directory> Function()? supportDirProvider,
  }) async {
    final baseDir =
        await (supportDirProvider ?? getApplicationSupportDirectory)();
    final tidyDir = Directory(p.join(baseDir.path, 'tidyflow'));
    await tidyDir.create(recursive: true);
    return AndroidStoragePaths(rootDir: tidyDir.path);
  }
}
