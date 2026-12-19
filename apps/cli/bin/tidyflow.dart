import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:tidyflow_core/tidyflow_core.dart';
import 'package:tidyflow_linux/tidyflow_linux.dart';

Future<void> main(List<String> arguments) async {
  final runner = buildCliRunner();
  try {
    final exitCode = await runner.run(arguments) ?? 0;
    exit(exitCode);
  } on UsageException catch (e) {
    stderr.writeln(e.message);
    stderr.writeln(e.usage);
    exit(64);
  } catch (e) {
    stderr.writeln('Error: $e');
    exit(1);
  }
}

CommandRunner<int> buildCliRunner({
  StringSink? out,
  StringSink? err,
}) {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;

  final runner = CommandRunner<int>(
    'tidyflow',
    'TidyFlow — Local-first, safe smart file organizer (Linux)',
  )
    ..addCommand(_PlanCommand(stdoutSink, stderrSink))
    ..addCommand(_RunCommand(stdoutSink, stderrSink))
    ..addCommand(_WatchCommand(stdoutSink, stderrSink))
    ..addCommand(_UndoCommand(stdoutSink, stderrSink))
    ..addCommand(_HistoryCommand(stdoutSink, stderrSink))
    ..addCommand(_RulesCommand(stdoutSink, stderrSink));

  return runner;
}

class _CliContext {
  _CliContext({
    required this.fs,
    required this.xdg,
    required this.config,
    required this.dataDir,
    required this.historyStore,
    required this.planner,
    required this.executor,
  });

  final LinuxFileSystemAdapter fs;
  final XdgPaths xdg;
  final RuleConfig config;
  final String dataDir;
  final HistoryStore historyStore;
  final Planner planner;
  final Executor executor;
}

Future<_CliContext> _createContext({
  String? configPath,
  String? dataDirOverride,
  bool enableAi = false,
  String? ollamaEndpoint,
  String? ollamaModel,
  bool? autoRename,
  int? coldArchiveDays,
  bool withNotifier = false,
}) async {
  final xdg = XdgPaths();
  final fs = LinuxFileSystemAdapter();
  final dataDir = dataDirOverride ?? xdg.historyDir;

  RuleConfig baseConfig;
  final resolvedConfigPath = configPath ?? xdg.rulesFilePath;
  final configFile = File(resolvedConfigPath);
  if (await configFile.exists()) {
    baseConfig = RuleConfig.fromYaml(await configFile.readAsString());
  } else {
    baseConfig = RuleConfig.defaults();
  }

  final aiConfig = baseConfig.aiConfig.copyWith(
    enabled: enableAi ? true : baseConfig.aiConfig.enabled,
    endpoint: ollamaEndpoint ?? baseConfig.aiConfig.endpoint,
    model: ollamaModel ?? baseConfig.aiConfig.model,
    allowAutoRename: autoRename ?? baseConfig.aiConfig.allowAutoRename,
  );

  final effectiveConfig = baseConfig.copyWith(
    aiConfig: aiConfig,
    coldArchiveDays: coldArchiveDays ?? baseConfig.coldArchiveDays,
  );

  final aiClassifier = AiClassifier(
    fs: fs,
    cacheFilePath: p.join(
      dataDirOverride ?? xdg.dataDir,
      'ai_cache.json',
    ),
  );
  final ruleEngine = RuleEngine(aiClassifier: aiClassifier);
  final planner = Planner(
    fs: fs,
    config: effectiveConfig,
    ruleEngine: ruleEngine,
  );
  final historyStore = HistoryStore(dataDirectory: dataDir, fs: fs);
  final executor = Executor(
    fs: fs,
    historyStore: historyStore,
    notifier: withNotifier ? LinuxNotifier() : null,
  );

  return _CliContext(
    fs: fs,
    xdg: xdg,
    config: effectiveConfig,
    dataDir: dataDir,
    historyStore: historyStore,
    planner: planner,
    executor: executor,
  );
}

void _addCommonTargetOptions(dynamic argParser) {
  argParser
    ..addOption(
      'dir',
      abbr: 'd',
      help: 'Target directory to organize.',
    )
    ..addOption(
      'config',
      abbr: 'c',
      help: 'Path to rules.yaml (defaults to XDG config dir).',
    )
    ..addOption(
      'data-dir',
      help: 'Override TidyFlow state/history directory.',
    )
    ..addFlag(
      'ai',
      negatable: false,
      help: 'Enable local Ollama AI fallback for uncategorized/vague files.',
    )
    ..addOption(
      'ollama-endpoint',
      help: 'Override Ollama endpoint (default http://localhost:11434).',
    )
    ..addOption(
      'ollama-model',
      help: 'Override Ollama model (default qwen3:1.7b).',
    )
    ..addFlag(
      'auto-rename',
      negatable: false,
      help: 'Allow AI to suggest cleaner filenames (preserves extension).',
    )
    ..addOption(
      'cold-archive-days',
      help: 'Move files older than N days into Archive/YYYY-MM/.',
    )
    ..addFlag(
      'json',
      negatable: false,
      help: 'Output JSON.',
    );
}

String _resolveTargetDir(Command<int> cmd) {
  final dirOpt = cmd.argResults!['dir'] as String?;
  final rest = cmd.argResults!.rest;
  final raw = dirOpt ?? (rest.isNotEmpty ? rest.first : null);
  if (raw == null || raw.trim().isEmpty) {
    throw UsageException(
      'Specify a target directory with --dir <path> or as a positional argument.',
      cmd.usage,
    );
  }
  return p.canonicalize(raw);
}

class _PlanCommand extends Command<int> {
  _PlanCommand(this.out, this.err) {
    _addCommonTargetOptions(argParser);
  }

  final StringSink out;
  final StringSink err;

  @override
  String get name => 'plan';

  @override
  List<String> get aliases => const ['scan'];

  @override
  String get description =>
      'Scan a directory and print a dry-run execution plan without moving files.';

  @override
  Future<int> run() async {
    final targetDir = _resolveTargetDir(this);
    if (!await Directory(targetDir).exists()) {
      err.writeln('Directory does not exist: $targetDir');
      return 1;
    }

    final results = argResults!;
    final coldDaysRaw = results['cold-archive-days'] as String?;
    final ctx = await _createContext(
      configPath: results['config'] as String?,
      dataDirOverride: results['data-dir'] as String?,
      enableAi: results['ai'] as bool,
      ollamaEndpoint: results['ollama-endpoint'] as String?,
      ollamaModel: results['ollama-model'] as String?,
      autoRename: (results['auto-rename'] as bool) ? true : null,
      coldArchiveDays: coldDaysRaw != null ? int.tryParse(coldDaysRaw) : null,
    );

    final plan = await ctx.planner.buildPlan(
      targetDir,
      useAi: results['ai'] as bool || ctx.config.aiConfig.enabled,
    );

    if (results['json'] as bool) {
      out.writeln(const JsonEncoder.withIndent('  ').convert(plan.toJson()));
      return 0;
    }

    _printPlan(out, plan);
    return 0;
  }
}

class _RunCommand extends Command<int> {
  _RunCommand(this.out, this.err) {
    _addCommonTargetOptions(argParser);
    argParser
      ..addFlag(
        'dry-run',
        negatable: false,
        help: 'Preview plan without executing file moves.',
      )
      ..addFlag(
        'yes',
        abbr: 'y',
        negatable: false,
        help: 'Execute without interactive confirmation.',
      )
      ..addFlag(
        'notify',
        defaultsTo: true,
        help: 'Send Linux desktop notification when finished.',
      );
  }

  final StringSink out;
  final StringSink err;

  @override
  String get name => 'run';

  @override
  List<String> get aliases => const ['organize'];

  @override
  String get description => 'Organize files in a target directory.';

  @override
  Future<int> run() async {
    final targetDir = _resolveTargetDir(this);
    if (!await Directory(targetDir).exists()) {
      err.writeln('Directory does not exist: $targetDir');
      return 1;
    }

    final results = argResults!;
    final coldDaysRaw = results['cold-archive-days'] as String?;
    final ctx = await _createContext(
      configPath: results['config'] as String?,
      dataDirOverride: results['data-dir'] as String?,
      enableAi: results['ai'] as bool,
      ollamaEndpoint: results['ollama-endpoint'] as String?,
      ollamaModel: results['ollama-model'] as String?,
      autoRename: (results['auto-rename'] as bool) ? true : null,
      coldArchiveDays: coldDaysRaw != null ? int.tryParse(coldDaysRaw) : null,
      withNotifier: results['notify'] as bool,
    );

    final plan = await ctx.planner.buildPlan(
      targetDir,
      useAi: results['ai'] as bool || ctx.config.aiConfig.enabled,
    );

    final asJson = results['json'] as bool;
    final dryRun = results['dry-run'] as bool;

    if (dryRun) {
      if (asJson) {
        out.writeln(const JsonEncoder.withIndent('  ').convert(plan.toJson()));
      } else {
        _printPlan(out, plan);
        out.writeln('\nDry run complete. No files were moved.');
      }
      return 0;
    }

    if (plan.actionableOperations.isEmpty) {
      if (asJson) {
        out.writeln(const JsonEncoder.withIndent('  ').convert(plan.toJson()));
      } else {
        out.writeln('Nothing to organize in $targetDir (${plan.skipCount} skipped).');
      }
      return 0;
    }

    if (!(results['yes'] as bool)) {
      _printPlan(out, plan);
      stdout.write('\nProceed with ${plan.actionableOperations.length} move(s)? [y/N]: ');
      final answer = stdin.readLineSync()?.trim().toLowerCase();
      if (answer != 'y' && answer != 'yes') {
        out.writeln('Cancelled.');
        return 0;
      }
    }

    final batch = await ctx.executor.execute(plan);
    if (asJson) {
      out.writeln(const JsonEncoder.withIndent('  ').convert(batch.toJson()));
    } else {
      out.writeln(
        'Batch ${batch.batchId}: ${batch.successCount} moved, ${batch.failureCount} failed.',
      );
      for (final move in batch.moves.where((m) => !m.succeeded)) {
        err.writeln('  FAILED ${move.sourcePath}: ${move.errorMessage}');
      }
    }
    return batch.failureCount > 0 ? 1 : 0;
  }
}

class _WatchCommand extends Command<int> {
  _WatchCommand(this.out, this.err) {
    _addCommonTargetOptions(argParser);
    argParser.addFlag(
      'notify',
      defaultsTo: true,
      help: 'Send Linux desktop notification on organized files.',
    );
  }

  final StringSink out;
  final StringSink err;

  @override
  String get name => 'watch';

  @override
  String get description => 'Watch a directory and automatically organize stable files.';

  @override
  Future<int> run() async {
    final targetDir = _resolveTargetDir(this);
    if (!await Directory(targetDir).exists()) {
      err.writeln('Directory does not exist: $targetDir');
      return 1;
    }

    final results = argResults!;
    final coldDaysRaw = results['cold-archive-days'] as String?;
    final ctx = await _createContext(
      configPath: results['config'] as String?,
      dataDirOverride: results['data-dir'] as String?,
      enableAi: results['ai'] as bool,
      ollamaEndpoint: results['ollama-endpoint'] as String?,
      ollamaModel: results['ollama-model'] as String?,
      autoRename: (results['auto-rename'] as bool) ? true : null,
      coldArchiveDays: coldDaysRaw != null ? int.tryParse(coldDaysRaw) : null,
      withNotifier: results['notify'] as bool,
    );

    final watcher = FolderWatcher(
      targetDirectory: targetDir,
      planner: ctx.planner,
      executor: ctx.executor,
      useAi: results['ai'] as bool || ctx.config.aiConfig.enabled,
    );

    final completer = Completer<void>();
    final batchSub = watcher.batches.listen((batch) {
      out.writeln(
        '[${batch.executedAt.toIso8601String()}] Batch ${batch.batchId}: ${batch.successCount} moved, ${batch.failureCount} failed.',
      );
    });
    final errorSub = watcher.errors.listen((e) {
      err.writeln('Watcher error: $e');
    });

    final sigIntSub = ProcessSignal.sigint.watch().listen((_) {
      if (!completer.isCompleted) completer.complete();
    });
    final sigTermSub = ProcessSignal.sigterm.watch().listen((_) {
      if (!completer.isCompleted) completer.complete();
    });

    await watcher.start();
    out.writeln('Watching $targetDir (Ctrl+C to stop)...');

    await completer.future;
    await sigIntSub.cancel();
    await sigTermSub.cancel();
    await batchSub.cancel();
    await errorSub.cancel();
    await watcher.dispose();
    out.writeln('Stopped watching $targetDir.');
    return 0;
  }
}

class _UndoCommand extends Command<int> {
  _UndoCommand(this.out, this.err) {
    argParser
      ..addOption('batch', abbr: 'b', help: 'Specific batch ID to undo.')
      ..addOption('data-dir', help: 'Override TidyFlow state/history directory.')
      ..addFlag('json', negatable: false, help: 'Output JSON.');
  }

  final StringSink out;
  final StringSink err;

  @override
  String get name => 'undo';

  @override
  String get description => 'Undo the last organized batch (or a specific --batch).';

  @override
  Future<int> run() async {
    final results = argResults!;
    final xdg = XdgPaths();
    final fs = LinuxFileSystemAdapter();
    final history = HistoryStore(
      dataDirectory: (results['data-dir'] as String?) ?? xdg.historyDir,
      fs: fs,
    );

    final batchId = results['batch'] as String?;
    final BatchLog? undoLog = batchId != null
        ? await history.undoBatch(batchId)
        : await history.undoLast();

    if (undoLog == null) {
      out.writeln('No undoable batches found.');
      return 0;
    }

    if (results['json'] as bool) {
      out.writeln(const JsonEncoder.withIndent('  ').convert(undoLog.toJson()));
    } else {
      out.writeln(
        'Undo complete: ${undoLog.successCount} restored, ${undoLog.failureCount} failed.',
      );
      for (final m in undoLog.moves.where((m) => !m.succeeded)) {
        err.writeln('  FAILED ${m.sourcePath}: ${m.errorMessage}');
      }
    }
    return undoLog.failureCount > 0 ? 1 : 0;
  }
}

class _HistoryCommand extends Command<int> {
  _HistoryCommand(this.out, this.err) {
    argParser
      ..addOption('data-dir', help: 'Override TidyFlow state/history directory.')
      ..addFlag('json', negatable: false, help: 'Output JSON.');
  }

  final StringSink out;
  final StringSink err;

  @override
  String get name => 'history';

  @override
  String get description => 'List recorded file organization batches.';

  @override
  Future<int> run() async {
    final results = argResults!;
    final xdg = XdgPaths();
    final fs = LinuxFileSystemAdapter();
    final history = HistoryStore(
      dataDirectory: (results['data-dir'] as String?) ?? xdg.historyDir,
      fs: fs,
    );

    final entries = await history.listIndex();
    if (results['json'] as bool) {
      out.writeln(
        const JsonEncoder.withIndent('  ')
            .convert(entries.map((e) => e.toJson()).toList()),
      );
      return 0;
    }

    if (entries.isEmpty) {
      out.writeln('No batch history recorded.');
      return 0;
    }

    for (final entry in entries) {
      final status = entry.undone ? 'UNDONE' : 'ACTIVE';
      out.writeln(
        '${entry.batchId} | $status | ${entry.executedAt.toLocal()} | ${entry.moveCount} file(s) | ${entry.targetDirectory}',
      );
    }
    return 0;
  }
}

class _RulesCommand extends Command<int> {
  _RulesCommand(this.out, this.err) {
    argParser
      ..addOption('config', abbr: 'c', help: 'Path to rules.yaml.')
      ..addFlag('init', negatable: false, help: 'Write default rules.yaml to config path.')
      ..addFlag('force', negatable: false, help: 'Overwrite existing rules.yaml when used with --init.');
  }

  final StringSink out;
  final StringSink err;

  @override
  String get name => 'rules';

  @override
  String get description => 'Inspect or initialize TidyFlow rules.yaml.';

  @override
  Future<int> run() async {
    final results = argResults!;
    final xdg = XdgPaths();
    final path = (results['config'] as String?) ?? xdg.rulesFilePath;
    final file = File(path);

    if (results['init'] as bool) {
      if (await file.exists() && !(results['force'] as bool)) {
        out.writeln('Config already exists at $path (use --force to overwrite).');
        return 0;
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(RuleConfig.defaults().toYamlString());
      out.writeln('Wrote default rules to $path');
      return 0;
    }

    final config = await file.exists()
        ? RuleConfig.fromYaml(await file.readAsString())
        : RuleConfig.defaults();

    out.writeln('# Active rules (${await file.exists() ? path : 'built-in defaults'})');
    out.writeln(config.toYamlString());
    return 0;
  }
}

void _printPlan(StringSink out, ExecutionPlan plan) {
  out.writeln('Plan ${plan.planId} for ${plan.targetDirectory}');
  out.writeln(
    'Summary: ${plan.moveCount} move(s), ${plan.duplicateCount} duplicate(s), ${plan.skipCount} skipped',
  );
  for (final op in plan.operations) {
    final tag = switch (op.action) {
      OperationAction.move => 'MOVE',
      OperationAction.moveDuplicate => 'DUPE',
      OperationAction.archive => 'ARCH',
      OperationAction.skip => 'SKIP',
    };
    final aiTag = op.usedAi ? ' [AI]' : '';
    if (op.action == OperationAction.skip) {
      out.writeln('  [$tag] ${p.basename(op.sourcePath)} — ${op.reason}');
    } else {
      final relDest = p.relative(op.destinationPath, from: plan.targetDirectory);
      out.writeln('  [$tag]$aiTag ${p.basename(op.sourcePath)} -> $relDest (${op.reason})');
    }
  }
}
