import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/swipe_clean_models.dart';
import 'cleaner_guard.dart';

class SwipePhotoScanner {
  SwipePhotoScanner({CleanerGuard? guard})
      : guard = guard ?? const CleanerGuard();

  final CleanerGuard guard;

  static const Set<String> imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
  };

  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String formatMonthId(DateTime utc) {
    final local = utc.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}';
  }

  static String formatMonthTitle(DateTime utc) {
    final local = utc.toLocal();
    final name = _monthNames[(local.month - 1).clamp(0, 11)];
    return '$name ${local.year}';
  }

  SwipeScanResult scanSync(
    String rootPath, {
    Set<String> reviewedKeys = const {},
    IsScanCancelled? isCancelled,
    CleanScanProgress? onProgress,
  }) {
    final sw = Stopwatch()..start();
    final seenCanonical = <String>{};
    final collected = <SwipePhotoItem>[];
    var scanned = 0;

    final dirSpecs = <({String relPath, String albumName, bool recursive})>[
      (relPath: 'DCIM/Camera', albumName: 'Camera', recursive: true),
      (relPath: 'Pictures/Screenshots', albumName: 'Screenshots', recursive: true),
      (relPath: 'DCIM/Screenshots', albumName: 'Screenshots', recursive: true),
      (relPath: 'Screenshots', albumName: 'Screenshots', recursive: true),
      (
        relPath: 'Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images',
        albumName: 'WhatsApp Images',
        recursive: true,
      ),
      (
        relPath: 'WhatsApp/Media/WhatsApp Images',
        albumName: 'WhatsApp Images',
        recursive: true,
      ),
      (relPath: 'Pictures/Instagram', albumName: 'Instagram', recursive: true),
      (relPath: 'Download', albumName: 'Downloads', recursive: true),
      (relPath: 'Downloads', albumName: 'Downloads', recursive: true),
      (relPath: 'Pictures', albumName: 'Pictures', recursive: true),
      (relPath: 'DCIM', albumName: 'Camera', recursive: true),
    ];

    void walk(Directory dir, String defaultAlbum, {required bool recursive}) {
      if (isCancelled?.call() == true) return;
      if (CleanerGuard.isProtectedPath(dir.path)) return;
      if (!dir.existsSync()) return;

      final dirName = p.basename(dir.path);
      if (dirName.startsWith('.')) return;

      List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false);
      } on FileSystemException {
        return;
      }

      for (final entity in entries) {
        if (isCancelled?.call() == true) return;
        if (CleanerGuard.isProtectedPath(entity.path)) continue;

        final name = p.basename(entity.path);
        if (name.startsWith('.') || name.startsWith('.trashed-')) continue;

        FileStat stat;
        try {
          stat = entity.statSync();
        } on FileSystemException {
          continue;
        }

        if (stat.type == FileSystemEntityType.link) continue;
        if (stat.type == FileSystemEntityType.directory) {
          if (recursive) {
            final lowerName = name.toLowerCase();
            final nextAlbum = lowerName == 'screenshots'
                ? 'Screenshots'
                : (defaultAlbum == 'Pictures' && lowerName != 'pictures')
                    ? name
                    : defaultAlbum;
            walk(Directory(entity.path), nextAlbum, recursive: true);
          }
          continue;
        }
        if (stat.type != FileSystemEntityType.file) continue;

        final modifiedUtc = stat.modified.toUtc();
        if (guard.isTooRecent(modifiedUtc)) continue;

        final dot = name.lastIndexOf('.');
        if (dot <= 0 || dot == name.length - 1) continue;
        final ext = name.substring(dot + 1).toLowerCase();
        if (!imageExtensions.contains(ext)) continue;

        final canonical = CleanerGuard.canonicalPathOf(entity.path);
        if (!seenCanonical.add(canonical)) continue;

        scanned++;
        if (scanned % 40 == 0) {
          onProgress?.call('Scanning photos...', scanned);
        }

        collected.add(
          SwipePhotoItem(
            path: entity.path,
            name: name,
            sizeBytes: stat.size,
            modifiedAt: modifiedUtc,
            albumName: defaultAlbum,
          ),
        );
      }
    }

    for (final spec in dirSpecs) {
      if (isCancelled?.call() == true) break;
      final dir = Directory(p.joinAll([rootPath, ...spec.relPath.split('/')]));
      walk(dir, spec.albumName, recursive: spec.recursive);
    }

    sw.stop();
    onProgress?.call('Organizing albums...', scanned);
    return buildResultFromPhotos(
      collected,
      reviewedKeys: reviewedKeys,
      scanDuration: sw.elapsed,
    );
  }

  static SwipeScanResult buildResultFromPhotos(
    List<SwipePhotoItem> rawPhotos, {
    Set<String> reviewedKeys = const {},
    Duration scanDuration = Duration.zero,
  }) {
    final seenPaths = <String>{};
    final deduped = <SwipePhotoItem>[];
    for (final photo in rawPhotos) {
      if (seenPaths.add(CleanerGuard.canonicalPathOf(photo.path))) {
        deduped.add(photo);
      }
    }
    final sortedAll = deduped
      ..sort((a, b) {
        final timeCmp = b.modifiedAt.compareTo(a.modifiedAt);
        if (timeCmp != 0) return timeCmp;
        return a.path.compareTo(b.path);
      });

    // Build Album Buckets
    final byAlbum = <String, List<SwipePhotoItem>>{};
    for (final photo in sortedAll) {
      byAlbum.putIfAbsent(photo.albumName, () => <SwipePhotoItem>[]).add(photo);
    }

    const preferredOrder = [
      'Camera',
      'Screenshots',
      'WhatsApp Images',
      'Instagram',
      'Downloads',
      'Pictures',
    ];

    final albumBuckets = <SwipeBucket>[];
    for (final entry in byAlbum.entries) {
      final items = List<SwipePhotoItem>.unmodifiable(entry.value);
      final totalBytes = items.fold<int>(0, (s, e) => s + e.sizeBytes);
      final reviewed = items
          .where((e) => reviewedKeys.contains(e.checkpointKey))
          .length;
      albumBuckets.add(
        SwipeBucket(
          id: 'album_${entry.key.toLowerCase().replaceAll(' ', '_')}',
          title: entry.key,
          items: items,
          totalBytes: totalBytes,
          reviewedCount: reviewed,
          unreviewedCount: items.length - reviewed,
        ),
      );
    }

    albumBuckets.sort((a, b) {
      final ia = preferredOrder.indexOf(a.title);
      final ib = preferredOrder.indexOf(b.title);
      if (ia != -1 && ib != -1) return ia.compareTo(ib);
      if (ia != -1) return -1;
      if (ib != -1) return 1;
      final cntCmp = b.items.length.compareTo(a.items.length);
      if (cntCmp != 0) return cntCmp;
      return a.title.compareTo(b.title);
    });

    // Build Month Buckets (newest-first)
    final byMonthId = <String, ({String title, List<SwipePhotoItem> items})>{};
    for (final photo in sortedAll) {
      final id = formatMonthId(photo.modifiedAt);
      final bucket = byMonthId.putIfAbsent(
        id,
        () => (
          title: formatMonthTitle(photo.modifiedAt),
          items: <SwipePhotoItem>[],
        ),
      );
      bucket.items.add(photo);
    }

    final sortedMonthIds = byMonthId.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    final monthBuckets = <SwipeBucket>[];
    for (final id in sortedMonthIds) {
      final data = byMonthId[id]!;
      final items = List<SwipePhotoItem>.unmodifiable(data.items);
      final totalBytes = items.fold<int>(0, (s, e) => s + e.sizeBytes);
      final reviewed = items
          .where((e) => reviewedKeys.contains(e.checkpointKey))
          .length;
      monthBuckets.add(
        SwipeBucket(
          id: 'month_$id',
          title: data.title,
          items: items,
          totalBytes: totalBytes,
          reviewedCount: reviewed,
          unreviewedCount: items.length - reviewed,
        ),
      );
    }

    final totalReviewed = sortedAll
        .where((e) => reviewedKeys.contains(e.checkpointKey))
        .length;

    return SwipeScanResult(
      albumBuckets: List<SwipeBucket>.unmodifiable(albumBuckets),
      monthBuckets: List<SwipeBucket>.unmodifiable(monthBuckets),
      allPhotos: List<SwipePhotoItem>.unmodifiable(sortedAll),
      totalReviewedCount: totalReviewed,
      totalUnreviewedCount: sortedAll.length - totalReviewed,
      scanDuration: scanDuration,
    );
  }
}

class SwipeSessionController {
  SwipeSessionController({
    required List<SwipePhotoItem> items,
    DateTime Function()? clock,
    this.onKeepCheckpoint,
    this.onUnkeepCheckpoint,
  })  : _deck = List<SwipePhotoItem>.from(items),
        _clock = clock ?? DateTime.now;

  final List<SwipePhotoItem> _deck;
  final DateTime Function() _clock;
  final void Function(String checkpointKey)? onKeepCheckpoint;
  final void Function(String checkpointKey)? onUnkeepCheckpoint;

  int _currentIndex = 0;
  final List<SwipeHistoryEntry> _undoStack = <SwipeHistoryEntry>[];
  final Set<String> _keptPaths = <String>{};
  final List<SwipePhotoItem> _trashQueue = <SwipePhotoItem>[];

  List<SwipePhotoItem> get deck => List<SwipePhotoItem>.unmodifiable(_deck);
  int get currentIndex => _currentIndex;
  int get totalCount => _deck.length;
  bool get isFinished => _currentIndex >= _deck.length;
  SwipePhotoItem? get currentItem =>
      isFinished ? null : _deck[_currentIndex];
  List<SwipeHistoryEntry> get undoStack =>
      List<SwipeHistoryEntry>.unmodifiable(_undoStack);
  Set<String> get keptPaths => Set<String>.unmodifiable(_keptPaths);
  List<SwipePhotoItem> get trashQueue =>
      List<SwipePhotoItem>.unmodifiable(_trashQueue);
  int get trashQueueBytes =>
      _trashQueue.fold<int>(0, (sum, item) => sum + item.sizeBytes);

  SwipePhotoItem? swipeRight() {
    final item = currentItem;
    if (item == null) return null;
    _keptPaths.add(item.path);
    _undoStack.add(
      SwipeHistoryEntry(
        item: item,
        decision: SwipeDecision.keep,
        decidedAt: _clock().toUtc(),
      ),
    );
    _currentIndex++;
    onKeepCheckpoint?.call(item.checkpointKey);
    return item;
  }

  SwipePhotoItem? swipeLeft() {
    final item = currentItem;
    if (item == null) return null;
    _trashQueue.add(item);
    _undoStack.add(
      SwipeHistoryEntry(
        item: item,
        decision: SwipeDecision.trash,
        decidedAt: _clock().toUtc(),
      ),
    );
    _currentIndex++;
    return item;
  }

  SwipeHistoryEntry? rewind() {
    if (_undoStack.isEmpty || _currentIndex <= 0) return null;
    final last = _undoStack.removeLast();
    _currentIndex--;
    if (last.decision == SwipeDecision.keep) {
      _keptPaths.remove(last.item.path);
      onUnkeepCheckpoint?.call(last.item.checkpointKey);
    } else {
      _trashQueue.removeWhere((e) => e.path == last.item.path);
    }
    return last;
  }

  bool restoreFromTrash(String path) {
    final before = _trashQueue.length;
    _trashQueue.removeWhere((e) => e.path == path);
    return _trashQueue.length < before;
  }

  void markDeleted(Set<String> deletedPaths) {
    if (deletedPaths.isEmpty) return;
    _trashQueue.removeWhere((e) => deletedPaths.contains(e.path));
    _keptPaths.removeAll(deletedPaths);
    _undoStack.removeWhere((e) => deletedPaths.contains(e.item.path));

    var shiftedBeforeCursor = 0;
    for (var i = 0; i < _currentIndex && i < _deck.length; i++) {
      if (deletedPaths.contains(_deck[i].path)) {
        shiftedBeforeCursor++;
      }
    }
    _deck.removeWhere((e) => deletedPaths.contains(e.path));
    _currentIndex =
        (_currentIndex - shiftedBeforeCursor).clamp(0, _deck.length);
  }
}

/// Persists reviewed-kept photo checkpoint keys (`path|modifiedAtMs`) locally
/// in app-private support storage (`swipe_reviewed.json`).
class SwipeCheckpointStore {
  SwipeCheckpointStore({required this.filePath});

  final String filePath;

  Future<Set<String>> load() async {
    final file = File(filePath);
    if (!await file.exists()) return <String>{};
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return <String>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['keys'] is List) {
        return (decoded['keys'] as List)
            .whereType<String>()
            .toSet();
      }
    } catch (_) {
      // Recover cleanly on corrupt checkpoint file.
    }
    return <String>{};
  }

  Future<void> save(Set<String> keys) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    final tmp = File('$filePath.tmp');
    final payload = jsonEncode({
      'version': 1,
      'keys': keys.toList(growable: false),
    });
    await tmp.writeAsString(payload, flush: true);
    try {
      await tmp.rename(filePath);
    } on FileSystemException {
      await tmp.copy(filePath);
      if (await tmp.exists()) await tmp.delete();
    }
  }
}
