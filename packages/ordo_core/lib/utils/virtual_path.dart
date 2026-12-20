import 'package:path/path.dart' as p;

/// Cross-platform path helper supporting both OS filesystem paths (POSIX /
/// Windows) and virtual handles such as Android SAF (`saf::<base64Url>`).
class VirtualPath {
  const VirtualPath._();

  static const String safPrefix = 'saf::';

  static bool isVirtual(String path) =>
      path.startsWith(safPrefix) || path.contains('://');

  static String join(
    String base,
    String part1, [
    String? part2,
    String? part3,
  ]) {
    final parts = [part1, if (part2 != null) part2, if (part3 != null) part3]
        .where((s) => s.isNotEmpty)
        .toList();
    if (!isVirtual(base) && !parts.any(isVirtual)) {
      var result = base;
      for (final part in parts) {
        result = p.join(result, part);
      }
      return result;
    }

    var current = trimTrailingSlash(base);
    for (final rawPart in parts) {
      final cleaned = rawPart
          .replaceAll('\\', '/')
          .split('/')
          .where((s) => s.isNotEmpty && s != '.')
          .toList();
      for (final seg in cleaned) {
        if (seg == '..') {
          current = dirname(current);
        } else {
          current = '$current/$seg';
        }
      }
    }
    return current;
  }

  static String trimTrailingSlash(String path) {
    if (path.endsWith('://')) return path;
    var out = path;
    while (out.length > 1 && out.endsWith('/')) {
      if (out.endsWith('://')) break;
      out = out.substring(0, out.length - 1);
    }
    return out;
  }

  static (String root, String relative) splitRootAndRelative(String path) {
    final normalized = path.replaceAll('\\', '/');
    if (normalized.startsWith(safPrefix)) {
      final slash = normalized.indexOf('/');
      if (slash == -1) return (normalized, '');
      return (
        normalized.substring(0, slash),
        _trimSlashes(normalized.substring(slash + 1)),
      );
    }
    final schemeIdx = normalized.indexOf('://');
    if (schemeIdx != -1) {
      final afterScheme = schemeIdx + 3;
      final firstSlash = normalized.indexOf('/', afterScheme);
      if (firstSlash == -1) return (normalized, '');
      return (
        normalized.substring(0, firstSlash),
        _trimSlashes(normalized.substring(firstSlash + 1)),
      );
    }
    return ('', normalized);
  }

  static String _trimSlashes(String value) {
    var out = value;
    while (out.startsWith('/')) {
      out = out.substring(1);
    }
    while (out.endsWith('/')) {
      out = out.substring(0, out.length - 1);
    }
    return out;
  }

  static String normalize(String path) {
    if (!isVirtual(path)) return p.normalize(path);
    final (root, rel) = splitRootAndRelative(path);
    if (rel.isEmpty) return root;
    final cleanParts = <String>[];
    for (final seg in rel.split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (cleanParts.isNotEmpty) cleanParts.removeLast();
      } else {
        cleanParts.add(seg);
      }
    }
    return cleanParts.isEmpty ? root : '$root/${cleanParts.join('/')}';
  }

  static String dirname(String path) {
    if (!isVirtual(path)) return p.dirname(path);
    final normalized = normalize(path);
    final (root, rel) = splitRootAndRelative(normalized);
    if (rel.isEmpty) return root;
    final lastSlash = rel.lastIndexOf('/');
    if (lastSlash == -1) return root;
    return '$root/${rel.substring(0, lastSlash)}';
  }

  static String basename(String path) {
    if (!isVirtual(path)) return p.basename(path);
    final normalized = normalize(path);
    final (_, rel) = splitRootAndRelative(normalized);
    if (rel.isEmpty) return normalized;
    final lastSlash = rel.lastIndexOf('/');
    return lastSlash == -1 ? rel : rel.substring(lastSlash + 1);
  }

  /// Returns relative segments from [from] down to [targetDir].
  /// Returns an empty list if [targetDir] equals [from] or is outside it.
  static List<String> relativeSegments(
    String targetDir, {
    required String from,
  }) {
    if (!isVirtual(targetDir) && !isVirtual(from)) {
      final normTarget = p.normalize(targetDir);
      final normFrom = p.normalize(from);
      if (normTarget == normFrom) return const [];
      final rel = p.relative(normTarget, from: normFrom);
      if (rel == '.' || rel.startsWith('..')) return const [];
      return p.split(rel).where((s) => s.isNotEmpty && s != '.').toList();
    }

    final normTarget = normalize(targetDir);
    final normFrom = normalize(from);
    if (normTarget == normFrom) return const [];
    final (rootA, relA) = splitRootAndRelative(normFrom);
    final (rootB, relB) = splitRootAndRelative(normTarget);
    if (rootA != rootB) return const [];
    if (relA.isEmpty) {
      return relB.isEmpty ? const [] : relB.split('/');
    }
    if (!relB.startsWith('$relA/')) return const [];
    final suffix = relB.substring(relA.length + 1);
    return suffix.isEmpty ? const [] : suffix.split('/');
  }
}
