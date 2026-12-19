import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart';

class TrayService with TrayListener {
  TrayService({
    required this.onToggleWatch,
    required this.onQuit,
  });

  final VoidCallback onToggleWatch;
  final VoidCallback onQuit;
  bool _initialized = false;

  Future<void> init({required bool isWatching}) async {
    if (!Platform.isLinux) return;
    try {
      trayManager.addListener(this);
      await trayManager.setToolTip('TidyFlow — Smart File Organizer');
      await updateMenu(isWatching: isWatching);
      _initialized = true;
    } catch (_) {
      // Optional system tray: ignore gracefully if desktop tray daemon is absent.
    }
  }

  Future<void> updateMenu({required bool isWatching}) async {
    if (!_initialized) return;
    try {
      final menu = Menu(
        items: [
          MenuItem(
            key: 'toggle_watch',
            label: isWatching ? 'Stop Watch Mode' : 'Start Watch Mode',
          ),
          MenuItem.separator(),
          MenuItem(
            key: 'quit',
            label: 'Quit TidyFlow',
          ),
        ],
      );
      await trayManager.setContextMenu(menu);
    } catch (_) {
      // Best-effort tray update.
    }
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    if (menuItem.key == 'toggle_watch') {
      onToggleWatch();
    } else if (menuItem.key == 'quit') {
      onQuit();
    }
  }

  Future<void> dispose() async {
    if (!_initialized) return;
    try {
      trayManager.removeListener(this);
      await trayManager.destroy();
    } catch (_) {}
  }
}
