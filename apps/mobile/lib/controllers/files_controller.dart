import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

enum QuickAccessKind {
  downloads('Downloads'),
  documents('Documents'),
  images('Images'),
  videos('Videos'),
  audio('Audio'),
  archives('Archives'),
  apks('APKs'),
  favourites('Favourites'),
  trash('Trash');

  const QuickAccessKind(this.label);
  final String label;
}

enum FileSortField {
  name('Name'),
  date('Date'),
  size('Size'),
  type('Type');

  const FileSortField(this.label);
  final String label;
}

class FileManagerEntry {
  const FileManagerEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.extension,
    required this.sizeBytes,
    required this.modifiedAt,
    this.childCount,
  });

  final String path;
  final String name;
  final bool isDirectory;
  final String extension;
  final int sizeBytes;
  final DateTime modifiedAt;
  final int? childCount;

  bool get isTrashItem => name.startsWith('.trashed-');

  String get displayName {
    if (isTrashItem) {
      final m = RegExp(r'^\.trashed-\d+-(.+)$').firstMatch(name);
      if (m != null) return m.group(1)!;
    }
    return name;
  }

  String get kindLabel {
    if (isDirectory) return 'Folder';
    if (extension.isEmpty) return 'File';
    return extension.toUpperCase();
  }
}

class QuickAccessSummary {
  const QuickAccessSummary({
    this.counts = const {},
    this.recentFiles = const [],
    this.indexedAt,
  });

  final Map<QuickAccessKind, int> counts;
  final List<FileManagerEntry> recentFiles;
  final DateTime? indexedAt;
}

class FilesController extends ChangeNotifier {
  FilesController({
    required this.bridge,
    required AndroidStoragePaths storagePaths,
    required this.hasAccessProvider,
    this.onMutationCompleted,
  }) : _paths = storagePaths;

  final AndroidStorageBridge bridge;
  final AndroidStoragePaths _paths;
  final bool Function() hasAccessProvider;
  final Future<void> Function(String message)? onMutationCompleted;

  static const Set<String> _imageExts = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
    'gif',
    'bmp',
  };
  static const Set<String> _videoExts = {
    'mp4',
    'mkv',
    'mov',
    'webm',
    '3gp',
    'avi',
  };
  static const Set<String> _audioExts = {
    'mp3',
    'm4a',
    'wav',
    'ogg',
    'flac',
    'aac',
    'opus',
  };
  static const Set<String> _docExts = {
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'txt',
    'md',
    'csv',
    'rtf',
    'odt',
  };
  static const Set<String> _archiveExts = {
    'zip',
    'rar',
    '7z',
    'tar',
    'gz',
    'bz2',
  };
  static const Set<String> _apkExts = {'apk', 'apks', 'xapk', 'aab'};

  List<StorageVolumeEntry> _volumes = const [];
  QuickAccessSummary _homeSummary = const QuickAccessSummary();
  bool _loadingHome = false;
  bool _hasLoadedHomeOnce = false;

  final Set<String> _favourites = {};
  List<FileManagerEntry> _recentFiles = const [];
  Map<QuickAccessKind, List<FileManagerEntry>> _categoryCache = const {};

  // Search state on Files Home
  Timer? _searchDebounce;
  String _homeSearchQuery = '';
  bool _searchingHome = false;
  List<FileManagerEntry> _homeSearchResults = const [];

  // Folder browser view preferences
  FileSortField _sortField = FileSortField.name;
  bool _sortAscending = true;
  bool _isGridView = false;

  List<StorageVolumeEntry> get volumes => _volumes;
  Map<QuickAccessKind, int> get quickAccessCounts {
    final map = Map<QuickAccessKind, int>.from(_homeSummary.counts);
    map[QuickAccessKind.favourites] = _favourites.length;
    return map;
  }

  List<FileManagerEntry> get recentFiles => _recentFiles;
  bool get loadingHome => _loadingHome;
  bool get hasLoadedHomeOnce => _hasLoadedHomeOnce;
  Set<String> get favourites => Set.unmodifiable(_favourites);

  String get homeSearchQuery => _homeSearchQuery;
  bool get searchingHome => _searchingHome;
  List<FileManagerEntry> get homeSearchResults => _homeSearchResults;

  FileSortField get sortField => _sortField;
  bool get sortAscending => _sortAscending;
  bool get isGridView => _isGridView;

  bool isFavourite(String path) => _favourites.contains(path);

  bool get supportsTrashCategory =>
      (_homeSummary.counts[QuickAccessKind.trash] ?? 0) > 0;

  String get primaryStorageRoot =>
      _volumes.where((v) => v.kind == 'internal').firstOrNull?.path ??
      '/storage/emulated/0';

  Future<void> initialize() async {
    await _loadFavourites();
    if (hasAccessProvider()) {
      await refreshHome(force: false);
    }
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  Future<void> refreshHome({bool force = true}) async {
    if (!hasAccessProvider()) return;
    if (_loadingHome) return;
    if (!force && _hasLoadedHomeOnce) return;

    _loadingHome = true;
    notifyListeners();
    try {
      final vols = await bridge.getStorageVolumes();
      _volumes = vols;
      final root = primaryStorageRoot;
      final scan = await Isolate.run(() => _indexHomeIsolate(root));
      _categoryCache = scan.categories;
      _recentFiles = scan.recent;
      _homeSummary = QuickAccessSummary(
        counts: scan.counts,
        recentFiles: scan.recent,
        indexedAt: DateTime.now(),
      );
      _hasLoadedHomeOnce = true;
    } finally {
      _loadingHome = false;
      notifyListeners();
    }
  }

  void setHomeSearchQuery(String raw) {
    _homeSearchQuery = raw;
    _searchDebounce?.cancel();
    final q = raw.trim();
    if (q.isEmpty) {
      _searchingHome = false;
      _homeSearchResults = const [];
      notifyListeners();
      return;
    }

    _searchingHome = true;
    notifyListeners();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      unawaited(_runHomeSearch(q));
    });
  }

  Future<void> _runHomeSearch(String query) async {
    final roots = _volumes.isNotEmpty
        ? _volumes.map((v) => v.path).toList()
        : [primaryStorageRoot];
    final hits = await Isolate.run(() => _searchFilesIsolate(roots, query));
    if (_homeSearchQuery.trim() != query) return;
    _homeSearchResults = hits;
    _searchingHome = false;
    notifyListeners();
  }

  Future<List<FileManagerEntry>> listDirectory(String dirPath) async {
    if (!hasAccessProvider()) return const [];
    if (AndroidDirectFsAdapter.isRestrictedSystemPath(dirPath)) {
      return const [];
    }
    final items = await Isolate.run(() => _listDirectoryIsolate(dirPath));
    return sortEntries(items);
  }

  Future<List<FileManagerEntry>> listCategoryFiles(
    QuickAccessKind kind, {
    bool refresh = false,
  }) async {
    if (kind == QuickAccessKind.favourites) {
      final list = <FileManagerEntry>[];
      for (final path in _favourites) {
        final f = File(path);
        final d = Directory(path);
        if (await f.exists()) {
          final st = await f.stat();
          final name = p.basename(path);
          list.add(
            FileManagerEntry(
              path: path,
              name: name,
              isDirectory: false,
              extension: p.extension(name).replaceFirst('.', '').toLowerCase(),
              sizeBytes: st.size,
              modifiedAt: st.modified.toUtc(),
            ),
          );
        } else if (await d.exists()) {
          final st = await d.stat();
          list.add(
            FileManagerEntry(
              path: path,
              name: p.basename(path),
              isDirectory: true,
              extension: '',
              sizeBytes: 0,
              modifiedAt: st.modified.toUtc(),
            ),
          );
        }
      }
      return sortEntries(list);
    }

    if (refresh || !_hasLoadedHomeOnce) {
      await refreshHome(force: true);
    }
    return sortEntries(_categoryCache[kind] ?? const []);
  }

  List<FileManagerEntry> sortEntries(List<FileManagerEntry> entries) {
    final copy = List<FileManagerEntry>.from(entries);
    copy.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      int cmp;
      switch (_sortField) {
        case FileSortField.name:
          cmp = a.displayName
              .toLowerCase()
              .compareTo(b.displayName.toLowerCase());
        case FileSortField.date:
          cmp = a.modifiedAt.compareTo(b.modifiedAt);
        case FileSortField.size:
          cmp = a.sizeBytes.compareTo(b.sizeBytes);
        case FileSortField.type:
          cmp = a.extension.compareTo(b.extension);
          if (cmp == 0) {
            cmp = a.displayName
                .toLowerCase()
                .compareTo(b.displayName.toLowerCase());
          }
      }
      return _sortAscending ? cmp : -cmp;
    });
    return copy;
  }

  void setSort(FileSortField field, {bool? ascending}) {
    if (_sortField == field && ascending == null) {
      _sortAscending = !_sortAscending;
    } else {
      _sortField = field;
      if (ascending != null) {
        _sortAscending = ascending;
      } else {
        _sortAscending = field == FileSortField.name || field == FileSortField.type;
      }
    }
    notifyListeners();
  }

  void toggleGridView() {
    _isGridView = !_isGridView;
    notifyListeners();
  }

  Future<void> toggleFavourite(String path) async {
    if (!_favourites.remove(path)) {
      _favourites.add(path);
    }
    notifyListeners();
    await _saveFavourites();
  }

  Future<bool> createFolder(String parentDir, String rawName) async {
    final clean = rawName.trim();
    if (clean.isEmpty ||
        clean == '.' ||
        clean == '..' ||
        clean.contains('/') ||
        clean.contains('\\') ||
        clean.startsWith('.')) {
      return false;
    }
    final target = p.join(parentDir, clean);
    if (AndroidDirectFsAdapter.isRestrictedSystemPath(target)) {
      return false;
    }
    await Directory(target).create(recursive: true);
    return true;
  }

  Future<int> copyFiles(List<String> sourcePaths, String destDir) async {
    if (AndroidDirectFsAdapter.isRestrictedSystemPath(destDir)) return 0;
    final copied = await Isolate.run(() {
      var count = 0;
      final outDir = Directory(destDir);
      if (!outDir.existsSync()) outDir.createSync(recursive: true);

      for (final src in sourcePaths) {
        final file = File(src);
        if (!file.existsSync()) continue;
        final destPath = _uniqueDestPath(destDir, p.basename(src));
        file.copySync(destPath);
        count++;
      }
      return count;
    });
    if (copied > 0) {
      unawaited(bridge.scanMediaFiles([destDir]).catchError((_) => 0));
      unawaited(refreshHome(force: true));
      await onMutationCompleted?.call('Copied $copied item(s)');
    }
    return copied;
  }

  Future<int> moveFiles(List<String> sourcePaths, String destDir) async {
    if (AndroidDirectFsAdapter.isRestrictedSystemPath(destDir)) return 0;
    final movedPairs = await Isolate.run(() {
      final pairs = <({String oldPath, String newPath})>[];
      final outDir = Directory(destDir);
      if (!outDir.existsSync()) outDir.createSync(recursive: true);

      for (final src in sourcePaths) {
        if (p.dirname(src) == destDir) continue;
        final file = File(src);
        if (!file.existsSync()) continue;
        final target = _uniqueDestPath(destDir, p.basename(src));
        try {
          file.renameSync(target);
          pairs.add((oldPath: src, newPath: target));
        } on FileSystemException {
          final tmp = '$target.ordo_tmp_${DateTime.now().microsecondsSinceEpoch}';
          final copied = file.copySync(tmp);
          if (copied.lengthSync() == file.lengthSync()) {
            File(tmp).renameSync(target);
            file.deleteSync();
            pairs.add((oldPath: src, newPath: target));
          } else if (File(tmp).existsSync()) {
            File(tmp).deleteSync();
          }
        }
      }
      return pairs;
    });

    if (movedPairs.isNotEmpty) {
      unawaited(bridge.notifyFilesMoved(movedPairs).catchError((_) => 0));
      for (final pair in movedPairs) {
        if (_favourites.remove(pair.oldPath)) {
          _favourites.add(pair.newPath);
        }
      }
      unawaited(_saveFavourites());
      unawaited(refreshHome(force: true));
      await onMutationCompleted?.call('Moved ${movedPairs.length} file(s)');
    }
    return movedPairs.length;
  }

  Future<({int deletedCount, int reclaimedBytes})> deleteEntities(
    List<String> paths, {
    CleanupHistoryStore? cleanupHistoryStore,
  }) async {
    final safePaths = paths
        .where(
          (pth) =>
              !AndroidDirectFsAdapter.isRestrictedSystemPath(pth) &&
              !CleanerGuard.isProtectedPath(pth),
        )
        .toList();
    if (safePaths.isEmpty) return (deletedCount: 0, reclaimedBytes: 0);

    final res = await Isolate.run(() {
      var deleted = 0;
      var bytes = 0;
      final names = <String>[];
      for (final pth in safePaths) {
        try {
          final f = File(pth);
          if (f.existsSync()) {
            final st = f.statSync();
            if (st.type == FileSystemEntityType.link) continue;
            bytes += st.size;
            f.deleteSync();
            deleted++;
            names.add(p.basename(pth));
            continue;
          }
          final d = Directory(pth);
          if (d.existsSync()) {
            d.deleteSync(recursive: true);
            deleted++;
            names.add(p.basename(pth));
          }
        } catch (_) {}
      }
      return (deleted: deleted, bytes: bytes, names: names);
    });

    if (res.deleted > 0) {
      unawaited(bridge.notifyFilesDeleted(safePaths).catchError((_) => 0));
      for (final pth in safePaths) {
        _favourites.remove(pth);
      }
      unawaited(_saveFavourites());
      if (cleanupHistoryStore != null) {
        await cleanupHistoryStore.recordCleanup(
          deletedCount: res.deleted,
          reclaimedBytes: res.bytes,
          categoryLabel: 'Files Manager',
          itemNamesPreview: res.names,
        );
      }
      unawaited(refreshHome(force: true));
    }
    return (deletedCount: res.deleted, reclaimedBytes: res.bytes);
  }

  Future<bool> restoreTrashItem(FileManagerEntry entry) async {
    if (!entry.isTrashItem) return false;
    final parent = p.dirname(entry.path);
    final restoredPath = _uniqueDestPath(parent, entry.displayName);
    try {
      final f = File(entry.path);
      if (!await f.exists()) return false;
      await f.rename(restoredPath);
      unawaited(
        bridge
            .notifyFilesMoved([(oldPath: entry.path, newPath: restoredPath)])
            .catchError((_) => 0),
      );
      unawaited(refreshHome(force: true));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<OpenFileResult> openFile(String path) => bridge.openFileWith(path);
  Future<OpenFileResult> shareFiles(List<String> paths) =>
      bridge.shareFiles(paths);

  Future<void> _loadFavourites() async {
    try {
      final file = File(_paths.favouritesFilePath);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is List) {
        _favourites
          ..clear()
          ..addAll(decoded.map((e) => e.toString()));
      }
    } catch (_) {}
  }

  Future<void> _saveFavourites() async {
    try {
      final file = File(_paths.favouritesFilePath);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(_favourites.toList()));
    } catch (_) {}
  }

  static String _uniqueDestPath(String destDir, String fileName) {
    final existing = <String>{};
    try {
      for (final e in Directory(destDir).listSync(followLinks: false)) {
        existing.add(p.basename(e.path).toLowerCase());
      }
    } catch (_) {}

    if (!existing.contains(fileName.toLowerCase())) {
      return p.join(destDir, fileName);
    }
    final ext = p.extension(fileName);
    final base = p.basenameWithoutExtension(fileName);
    for (var i = 2; i < 9999; i++) {
      final candidate = '${base}_$i$ext';
      if (!existing.contains(candidate.toLowerCase())) {
        return p.join(destDir, candidate);
      }
    }
    return p.join(destDir, '${base}_${DateTime.now().millisecondsSinceEpoch}$ext');
  }

  static List<FileManagerEntry> _listDirectoryIsolate(String dirPath) {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return const [];
    final out = <FileManagerEntry>[];
    late final List<FileSystemEntity> children;
    try {
      children = dir.listSync(followLinks: false);
    } catch (_) {
      return const [];
    }

    for (final entity in children) {
      final path = entity.path;
      if (AndroidDirectFsAdapter.isRestrictedSystemPath(path)) continue;
      final name = p.basename(path);
      if (name.isEmpty || name.startsWith('.')) continue;

      FileStat stat;
      try {
        stat = entity.statSync();
      } catch (_) {
        continue;
      }

      final isDir = stat.type == FileSystemEntityType.directory;
      int? childCount;
      if (isDir) {
        try {
          childCount = Directory(path)
              .listSync(followLinks: false)
              .where((e) => !p.basename(e.path).startsWith('.'))
              .length;
        } catch (_) {
          childCount = 0;
        }
      }

      final ext = isDir
          ? ''
          : p.extension(name).replaceFirst('.', '').toLowerCase();
      out.add(
        FileManagerEntry(
          path: path,
          name: name,
          isDirectory: isDir,
          extension: ext,
          sizeBytes: isDir ? 0 : stat.size,
          modifiedAt: stat.modified.toUtc(),
          childCount: childCount,
        ),
      );
    }
    return out;
  }

  static ({
    Map<QuickAccessKind, int> counts,
    Map<QuickAccessKind, List<FileManagerEntry>> categories,
    List<FileManagerEntry> recent,
  }) _indexHomeIsolate(String rootDir) {
    final cats = <QuickAccessKind, List<FileManagerEntry>>{
      for (final k in QuickAccessKind.values) k: <FileManagerEntry>[],
    };
    final allRecent = <FileManagerEntry>[];
    final seenPaths = <String>{};

    final downloadsPath = p.join(rootDir, 'Download');
    final documentsPath = p.join(rootDir, 'Documents');
    final scanRoots = [
      downloadsPath,
      documentsPath,
      p.join(rootDir, 'Pictures'),
      p.join(rootDir, 'DCIM'),
      p.join(rootDir, 'Movies'),
      p.join(rootDir, 'Music'),
      p.join(rootDir, 'Recordings'),
    ];

    void addFile(File f, FileStat stat, String name) {
      final path = f.path;
      if (!seenPaths.add(path)) return;
      final ext = p.extension(name).replaceFirst('.', '').toLowerCase();
      final entry = FileManagerEntry(
        path: path,
        name: name,
        isDirectory: false,
        extension: ext,
        sizeBytes: stat.size,
        modifiedAt: stat.modified.toUtc(),
      );

      if (entry.isTrashItem) {
        cats[QuickAccessKind.trash]!.add(entry);
        return;
      }
      if (name.startsWith('.')) return;

      if (p.isWithin(downloadsPath, path) || p.dirname(path) == downloadsPath) {
        cats[QuickAccessKind.downloads]!.add(entry);
      }
      if (p.isWithin(documentsPath, path) || _docExts.contains(ext)) {
        cats[QuickAccessKind.documents]!.add(entry);
      }
      if (_imageExts.contains(ext)) {
        cats[QuickAccessKind.images]!.add(entry);
      } else if (_videoExts.contains(ext)) {
        cats[QuickAccessKind.videos]!.add(entry);
      } else if (_audioExts.contains(ext)) {
        cats[QuickAccessKind.audio]!.add(entry);
      } else if (_archiveExts.contains(ext)) {
        cats[QuickAccessKind.archives]!.add(entry);
      } else if (_apkExts.contains(ext)) {
        cats[QuickAccessKind.apks]!.add(entry);
      }

      if (stat.size > 0) {
        allRecent.add(entry);
      }
    }

    var visitedDirs = 0;
    const maxDirs = 400;
    final queue = <({String path, int depth})>[
      for (final r in scanRoots) (path: r, depth: 0),
    ];

    while (queue.isNotEmpty && visitedDirs < maxDirs) {
      final item = queue.removeAt(0);
      if (AndroidDirectFsAdapter.isRestrictedSystemPath(item.path)) continue;
      final dir = Directory(item.path);
      if (!dir.existsSync()) continue;
      visitedDirs++;

      late final List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } catch (_) {
        continue;
      }
      for (final entity in children) {
        final name = p.basename(entity.path);
        FileStat stat;
        try {
          stat = entity.statSync();
        } catch (_) {
          continue;
        }
        if (stat.type == FileSystemEntityType.directory) {
          if (!name.startsWith('.') && item.depth < 3) {
            queue.add((path: entity.path, depth: item.depth + 1));
          }
        } else if (stat.type == FileSystemEntityType.file) {
          addFile(File(entity.path), stat, name);
        }
      }
    }

    allRecent.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    final recentTop = allRecent.take(80).toList(growable: false);

    final counts = <QuickAccessKind, int>{
      for (final e in cats.entries) e.key: e.value.length,
    };

    return (counts: counts, categories: cats, recent: recentTop);
  }

  static List<FileManagerEntry> _searchFilesIsolate(
    List<String> roots,
    String query,
  ) {
    final lowerQ = query.toLowerCase();
    final hits = <FileManagerEntry>[];
    final seen = <String>{};
    final queue = <({String path, int depth})>[
      for (final r in roots) (path: r, depth: 0),
    ];
    var visitedDirs = 0;

    while (queue.isNotEmpty && visitedDirs < 500 && hits.length < 150) {
      final cur = queue.removeAt(0);
      if (AndroidDirectFsAdapter.isRestrictedSystemPath(cur.path)) continue;
      final dir = Directory(cur.path);
      if (!dir.existsSync()) continue;
      visitedDirs++;

      late final List<FileSystemEntity> children;
      try {
        children = dir.listSync(followLinks: false);
      } catch (_) {
        continue;
      }
      for (final entity in children) {
        final name = p.basename(entity.path);
        if (name.isEmpty || name.startsWith('.')) continue;
        FileStat stat;
        try {
          stat = entity.statSync();
        } catch (_) {
          continue;
        }
        final isDir = stat.type == FileSystemEntityType.directory;
        if (!seen.add(entity.path)) continue;

        if (name.toLowerCase().contains(lowerQ)) {
          hits.add(
            FileManagerEntry(
              path: entity.path,
              name: name,
              isDirectory: isDir,
              extension: isDir
                  ? ''
                  : p.extension(name).replaceFirst('.', '').toLowerCase(),
              sizeBytes: isDir ? 0 : stat.size,
              modifiedAt: stat.modified.toUtc(),
            ),
          );
        }

        if (isDir && cur.depth < 4) {
          queue.add((path: entity.path, depth: cur.depth + 1));
        }
      }
    }

    hits.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return b.modifiedAt.compareTo(a.modifiedAt);
    });
    return hits;
  }

  @override
  void dispose() {
    _disposed = true;
    _searchDebounce?.cancel();
    super.dispose();
  }
}
