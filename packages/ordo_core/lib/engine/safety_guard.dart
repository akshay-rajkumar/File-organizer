import '../models/file_entry.dart';
import '../models/rule_config.dart';

class SafetyGuard {
  const SafetyGuard();

  /// Returns a human-readable skip reason if [entry] should NOT be moved,
  /// or `null` if it is safe to organize.
  String? evaluate(
    FileEntry entry,
    RuleConfig config, {
    DateTime? now,
  }) {
    if (config.ignoreHiddenFiles &&
        (entry.isHidden || entry.name.startsWith('.'))) {
      return 'Hidden file ignored';
    }

    if (config.ignoreSymlinks && entry.isSymlink) {
      return 'Symlink ignored';
    }

    final ext = entry.extension.toLowerCase();
    if (ext.isNotEmpty &&
        config.ignoredExtensions.any((ignored) => ignored.toLowerCase() == ext)) {
      return 'Ignored temporary/partial extension (.$ext)';
    }

    final referenceNow = (now ?? DateTime.now()).toUtc();
    final ageSeconds =
        referenceNow.difference(entry.modifiedAt.toUtc()).inSeconds;
    if (ageSeconds < config.minFileAgeSeconds) {
      return 'File modified ${ageSeconds < 0 ? 0 : ageSeconds}s ago (< ${config.minFileAgeSeconds}s safety window)';
    }

    return null;
  }

  bool isSafe(
    FileEntry entry,
    RuleConfig config, {
    DateTime? now,
  }) {
    return evaluate(entry, config, now: now) == null;
  }
}
