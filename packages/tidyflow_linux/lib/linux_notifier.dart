import 'dart:io';

import 'package:tidyflow_core/tidyflow_core.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

class LinuxNotifier implements NotifierPort {
  LinuxNotifier({ProcessRunner? processRunner})
      : _runProcess = processRunner ?? Process.run;

  final ProcessRunner _runProcess;
  bool? _hasNotifySend;

  Future<bool> _isNotifySendAvailable() async {
    if (_hasNotifySend != null) return _hasNotifySend!;
    try {
      final result = await _runProcess('which', const ['notify-send']);
      _hasNotifySend = result.exitCode == 0;
    } catch (_) {
      _hasNotifySend = false;
    }
    return _hasNotifySend!;
  }

  @override
  Future<void> notify(String title, String body) async {
    try {
      if (!await _isNotifySendAvailable()) return;
      await _runProcess('notify-send', [
        '--app-name=TidyFlow',
        title,
        body,
      ]);
    } catch (_) {
      // Notifications must never crash file organization.
    }
  }
}
