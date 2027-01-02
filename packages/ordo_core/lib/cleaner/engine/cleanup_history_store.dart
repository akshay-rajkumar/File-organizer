import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

class CleanupHistoryEntry {
  const CleanupHistoryEntry({
    required this.entryId,
    required this.executedAt,
    required this.deletedCount,
    required this.reclaimedBytes,
    required this.categoryLabel,
    this.itemNamesPreview = const [],
  });

  final String entryId;
  final DateTime executedAt;
  final int deletedCount;
  final int reclaimedBytes;
  final String categoryLabel;
  final List<String> itemNamesPreview;

  Map<String, dynamic> toJson() => {
        'entryId': entryId,
        'executedAt': executedAt.toUtc().toIso8601String(),
        'deletedCount': deletedCount,
        'reclaimedBytes': reclaimedBytes,
        'categoryLabel': categoryLabel,
        'itemNamesPreview': itemNamesPreview,
      };

  factory CleanupHistoryEntry.fromJson(Map<String, dynamic> json) {
    return CleanupHistoryEntry(
      entryId: json['entryId'] as String,
      executedAt: DateTime.parse(json['executedAt'] as String).toUtc(),
      deletedCount: (json['deletedCount'] as num?)?.toInt() ?? 0,
      reclaimedBytes: (json['reclaimedBytes'] as num?)?.toInt() ?? 0,
      categoryLabel: (json['categoryLabel'] as String?) ?? 'Storage cleanup',
      itemNamesPreview: (json['itemNamesPreview'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class CleanupHistoryStore {
  CleanupHistoryStore({
    required this.filePath,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final String filePath;
  final Uuid _uuid;

  Future<List<CleanupHistoryEntry>> listEntries() async {
    final file = File(filePath);
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(CleanupHistoryEntry.fromJson)
          .toList()
        ..sort((a, b) => b.executedAt.compareTo(a.executedAt));
    } catch (_) {
      return const [];
    }
  }

  Future<void> recordCleanup({
    required int deletedCount,
    required int reclaimedBytes,
    required String categoryLabel,
    List<String> itemNamesPreview = const [],
  }) async {
    if (deletedCount <= 0) return;
    final existing = await listEntries();
    final entry = CleanupHistoryEntry(
      entryId: _uuid.v4(),
      executedAt: DateTime.now().toUtc(),
      deletedCount: deletedCount,
      reclaimedBytes: reclaimedBytes,
      categoryLabel: categoryLabel,
      itemNamesPreview: itemNamesPreview.take(5).toList(),
    );
    final updated = [entry, ...existing].take(80).toList();
    final target = File(filePath);
    await Directory(p.dirname(filePath)).create(recursive: true);
    final tmp = File('$filePath.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert(updated.map((e) => e.toJson()).toList()),
      flush: true,
    );
    await tmp.rename(target.path);
  }
}
