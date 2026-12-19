import 'dart:io';

import 'package:path/path.dart' as p;

class XdgPaths {
  XdgPaths({Map<String, String>? environment})
      : _env = environment ?? Platform.environment;

  final Map<String, String> _env;

  String get homeDir => _env['HOME'] ?? '/tmp';

  String get configHome {
    final xdg = _env['XDG_CONFIG_HOME']?.trim();
    if (xdg != null && xdg.isNotEmpty) return xdg;
    return p.join(homeDir, '.config');
  }

  String get dataHome {
    final xdg = _env['XDG_DATA_HOME']?.trim();
    if (xdg != null && xdg.isNotEmpty) return xdg;
    return p.join(homeDir, '.local', 'share');
  }

  String get configDir => p.join(configHome, 'tidyflow');

  String get rulesFilePath => p.join(configDir, 'rules.yaml');

  String get dataDir => p.join(dataHome, 'tidyflow');

  String get historyDir => p.join(dataDir, 'history');

  String get aiCacheFilePath => p.join(dataDir, 'ai_cache.json');
}
