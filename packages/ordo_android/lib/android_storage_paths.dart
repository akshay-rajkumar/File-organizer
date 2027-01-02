import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// App-private file paths for Ordo on Android (`getApplicationSupportDirectory`),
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
  String get renameHistoryDir => p.join(rootDir, 'smart_rename_history');
  String get renamePreferencesFilePath =>
      p.join(rootDir, 'rename_preferences.json');
  String get personalizationRulesFilePath =>
      p.join(rootDir, 'personalization_rules.json');
  String get renameDismissedFilePath =>
      p.join(rootDir, 'smart_rename_dismissed.json');
  String get smartRenameRulesFilePath =>
      p.join(rootDir, 'smart_rename_rules.yaml');
  String get favouritesFilePath => p.join(rootDir, 'favourites.json');
  String get cleanupHistoryFilePath => p.join(rootDir, 'cleanup_history.json');

  static Future<AndroidStoragePaths> resolve({
    Future<Directory> Function()? supportDirProvider,
  }) async {
    final baseDir =
        await (supportDirProvider ?? getApplicationSupportDirectory)();
    final ordoDir = Directory(p.join(baseDir.path, 'ordo'));
    final legacyDir = Directory(p.join(baseDir.path, 'tidyflow'));
    if (!await ordoDir.exists() && await legacyDir.exists()) {
      try {
        await legacyDir.rename(ordoDir.path);
      } catch (_) {
        // Ignore rename failure; create fresh Ordo storage directory below.
      }
    }
    await ordoDir.create(recursive: true);
    return AndroidStoragePaths(rootDir: ordoDir.path);
  }
}
