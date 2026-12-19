import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';

import '../models/batch_log.dart';
import 'executor.dart';
import 'planner.dart';

class FolderWatcher {
  FolderWatcher({
    required this.targetDirectory,
    required this.planner,
    required this.executor,
    this.useAi = false,
    this.debounceDuration = const Duration(seconds: 3),
    this.stabilityCheckInterval = const Duration(milliseconds: 500),
    DirectoryWatcher Function(String path)? watcherFactory,
  }) : _watcherFactory = watcherFactory ?? ((path) => DirectoryWatcher(path));

  final String targetDirectory;
  final Planner planner;
  final Executor executor;
  final bool useAi;
  final Duration debounceDuration;
  final Duration stabilityCheckInterval;
  final DirectoryWatcher Function(String path) _watcherFactory;

  final Map<String, Timer> _debounceTimers = {};
  final Set<String> _processingPaths = {};
  final StreamController<BatchLog> _batchController =
      StreamController<BatchLog>.broadcast();
  final StreamController<Object> _errorController =
      StreamController<Object>.broadcast();

  StreamSubscription<WatchEvent>? _subscription;
  DirectoryWatcher? _watcher;
  bool _running = false;

  bool get isRunning => _running;
  Stream<BatchLog> get batches => _batchController.stream;
  Stream<Object> get errors => _errorController.stream;

  Future<void> start() async {
    if (_running) return;
    _running = true;

    final normalizedDir = p.normalize(targetDirectory);
    _watcher = _watcherFactory(normalizedDir);
    _subscription = _watcher!.events.listen(
      (event) {
        if (event.type != ChangeType.ADD && event.type != ChangeType.MODIFY) {
          return;
        }
        final eventPath = p.normalize(event.path);
        // Only watch top-level files in targetDirectory.
        if (p.dirname(eventPath) != normalizedDir) {
          return;
        }
        _scheduleDebounce(eventPath);
      },
      onError: (Object error, StackTrace _) {
        if (!_errorController.isClosed) {
          _errorController.add(error);
        }
      },
    );

    await _watcher!.ready;
  }

  void _scheduleDebounce(String filePath) {
    _debounceTimers[filePath]?.cancel();
    _debounceTimers[filePath] = Timer(debounceDuration, () {
      _debounceTimers.remove(filePath);
      unawaited(_handleDebouncedFile(filePath));
    });
  }

  Future<void> _handleDebouncedFile(String filePath) async {
    if (!_running || _processingPaths.contains(filePath)) {
      return;
    }

    _processingPaths.add(filePath);
    try {
      final stable = await _isSizeStable(filePath);
      if (!stable || !_running) return;

      final plan = await planner.buildPlan(
        targetDirectory,
        useAi: useAi,
      );

      final hasActionableForFile = plan.actionableOperations
          .any((op) => p.normalize(op.sourcePath) == filePath);
      if (!hasActionableForFile) {
        return;
      }

      final log = await executor.execute(
        plan,
        selectedSourcePaths: {filePath},
      );
      if (log.moves.isNotEmpty && !_batchController.isClosed) {
        _batchController.add(log);
      }
    } catch (e) {
      if (!_errorController.isClosed) {
        _errorController.add(e);
      }
    } finally {
      _processingPaths.remove(filePath);
    }
  }

  Future<bool> _isSizeStable(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return false;
      final stat1 = await file.stat();
      if (stat1.type != FileSystemEntityType.file) return false;
      final size1 = stat1.size;

      await Future<void>.delayed(stabilityCheckInterval);
      if (!_running) return false;

      if (!await file.exists()) return false;
      final stat2 = await file.stat();
      if (stat2.type != FileSystemEntityType.file) return false;
      return stat2.size == size1;
    } catch (_) {
      return false;
    }
  }

  Future<void> stop() async {
    _running = false;
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    await _subscription?.cancel();
    _subscription = null;
  }

  Future<void> dispose() async {
    await stop();
    await _batchController.close();
    await _errorController.close();
  }
}
