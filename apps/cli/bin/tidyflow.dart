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
  bool? useAnsi,
}) {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final ansi = useAnsi ?? (out == null && stdout.hasTerminal);

  return CommandRunner<int>(
    'tidyflow',
    'TidyFlow — Local-first, safe smart file organizer (Linux)',
  )
    ..addCommand(_InitCommand(stdoutSink))
    ..addCommand(_ScanCommand(stdoutSink, stderrSink, ansi))
    ..addCommand(_UndoCommand(stdoutSink, stderrSink, ansi))
    ..addCommand(_WatchCommand(stdoutSink, stderrSink))
    ..addCommand(_PlanCommand(stdoutSink, stderrSink, ansi))
    ..addCommand(_RunCommand(stdoutSink, stderrSink, ansi))
    ..addCommand(_HistoryCommand(stdoutSink, stderrSink, ansi))
    ..addCommand(_RulesCommand(stdoutSink));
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
      help: 'Target directory to organize (also accepted as positional <dir>).',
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
      'model',
      abbr: 'm',
      help: 'Override Ollama model (default qwen3:1.7b).',
    )
    ..addOption(
      'ollama-endpoint',
      help: 'Override Ollama endpoint (default http://localhost:11434).',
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
  final raw = (rest.isNotEmpty ? rest.first : null) ?? dirOpt;
  if (raw == null || raw.trim().isEmpty) {
    throw UsageException(
      'Specify a target directory: tidyflow ${cmd.name} <dir> (or --dir <dir>).',
      cmd.usage,
    );
  }
  return p.canonicalize(raw);
}

class _InitCommand extends Command<int> {
  _InitCommand(this.out) {
    argParser
      ..addOption('config', abbr: 'c', help: 'Path to rules.yaml.')
      ..addFlag(
        'force',
        abbr: 'f',
        negatable: false,
        help: 'Overwrite rules.yaml if it already exists.',
      );
  }

  final StringSink out;

  @override
  String get name => 'init';

  @override
  String get description =>
      'Create default ~/.config/tidyflow/rules.yaml if missing.';

  @override
  Future<int> run() async {
    final results = argResults!;
    final xdg = XdgPaths();
    final path = (results['config'] as String?) ?? xdg.rulesFilePath;
    final file = File(path);

    if (await file.exists() && !(results['force'] as bool)) {
      out.writeln('Config already exists at $path');
      return 0;
    }

    await file.parent.create(recursive: true);
    await file.writeAsString(RuleConfig.defaults().toYamlString());
    out.writeln('Created default config at $path');
    return 0;
  }
}

class _ScanCommand extends Command<int> {
  _ScanCommand(this.out, this.err, this.ansi) {
    _addCommonTargetOptions(argParser);
    argParser
      ..addFlag(
        'dry-run',
        negatable: false,
        help: 'Print formatted plan table and exit without moving any files.',
      )
      ..addFlag(
        'notify',
        defaultsTo: true,
        help: 'Send Linux desktop notification when finished.',
      );
  }

  final StringSink out;
  final StringSink err;
  final bool ansi;

  @override
  String get name => 'scan';

  @override
  String get description =>
      'Scan <dir> and organize files (or preview with --dry-run).';

  @override
  Future<int> run() async {
    final targetDir = _resolveTargetDir(this);
    if (!await Directory(targetDir).exists()) {
      err.writeln('Directory does not exist: $targetDir');
      return 1;
    }

    final results = argResults!;
    final coldDaysRaw = results['cold-archive-days'] as String?;
    final useAiFlag = results['ai'] as bool;
    final dryRun = results['dry-run'] as bool;
    final asJson = results['json'] as bool;

    final ctx = await _createContext(
      configPath: results['config'] as String?,
      dataDirOverride: results['data-dir'] as String?,
      enableAi: useAiFlag,
      ollamaEndpoint: results['ollama-endpoint'] as String?,
      ollamaModel: results['model'] as String?,
      autoRename: (results['auto-rename'] as bool) ? true : null,
      coldArchiveDays: coldDaysRaw != null ? int.tryParse(coldDaysRaw) : null,
      withNotifier: !dryRun && (results['notify'] as bool),
    );

    final plan = await ctx.planner.buildPlan(
      targetDir,
      useAi: useAiFlag || ctx.config.aiConfig.enabled,
    );

    if (dryRun) {
      if (asJson) {
        out.writeln(const JsonEncoder.withIndent('  ').convert(plan.toJson()));
      } else {
        _printPlanTable(out, plan, ansi: ansi);
        out.writeln('\nDry run complete. No files were moved.');
      }
      return 0;
    }

    if (plan.actionableOperations.isEmpty) {
      if (asJson) {
        out.writeln(const JsonEncoder.withIndent('  ').convert(plan.toJson()));
      } else {
        _printPlanTable(out, plan, ansi: ansi);
        out.writeln('\nNothing to organize in $targetDir.');
      }
      return 0;
    }

    final batch = await ctx.executor.execute(plan);
    if (asJson) {
      out.writeln(const JsonEncoder.withIndent('  ').convert(batch.toJson()));
    } else {
      _printPlanTable(out, plan, ansi: ansi);
      out.writeln('');
      out.writeln(
        'Summary: ${batch.successCount} moved, ${batch.failureCount} failed, ${plan.duplicateCount} duplicate(s), ${plan.skipCount} skipped.',
      );
      out.writeln('Batch ID (for undo): ${batch.batchId}');
      for (final move in batch.moves.where((m) => !m.succeeded)) {
        err.writeln('  FAILED ${move.sourcePath}: ${move.errorMessage}');
      }
    }
    return batch.failureCount > 0 ? 1 : 0;
  }
}

class _PlanCommand extends Command<int> {
  _PlanCommand(this.out, this.err, this.ansi) {
    _addCommonTargetOptions(argParser);
  }

  final StringSink out;
  final StringSink err;
  final bool ansi;

  @override
  String get name => 'plan';

  @override
  String get description =>
      'Preview a dry-run execution plan table without moving files.';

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
      ollamaModel: results['model'] as String?,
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

    _printPlanTable(out, plan, ansi: ansi);
    return 0;
  }
}

class _RunCommand extends Command<int> {
  _RunCommand(this.out, this.err, this.ansi) {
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
  final bool ansi;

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
      ollamaModel: results['model'] as String?,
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
        _printPlanTable(out, plan, ansi: ansi);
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
      _printPlanTable(out, plan, ansi: ansi);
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
  String get description => 'Watch <dir> and automatically organize stable files.';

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
      ollamaModel: results['model'] as String?,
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
  _UndoCommand(this.out, this.err, this.ansi) {
    argParser
      ..addOption('batch', abbr: 'b', help: 'Specific batch ID to undo.')
      ..addFlag(
        'list',
        abbr: 'l',
        negatable: false,
        help: 'Show recent batches with timestamps and move counts.',
      )
      ..addOption('data-dir', help: 'Override TidyFlow state/history directory.')
      ..addFlag('json', negatable: false, help: 'Output JSON.');
  }

  final StringSink out;
  final StringSink err;
  final bool ansi;

  @override
  String get name => 'undo';

  @override
  String get description =>
      'Undo the most recent batch, a specific --batch, or --list recent batches.';

  @override
  Future<int> run() async {
    final results = argResults!;
    final xdg = XdgPaths();
    final fs = LinuxFileSystemAdapter();
    final history = HistoryStore(
      dataDirectory: (results['data-dir'] as String?) ?? xdg.historyDir,
      fs: fs,
    );

    if (results['list'] as bool) {
      final entries = await history.listIndex();
      if (results['json'] as bool) {
        out.writeln(
          const JsonEncoder.withIndent('  ')
              .convert(entries.map((e) => e.toJson()).toList()),
        );
        return 0;
      }
      _printHistoryTable(out, entries, ansi: ansi);
      return 0;
    }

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
  _HistoryCommand(this.out, this.err, this.ansi) {
    argParser
      ..addOption('data-dir', help: 'Override TidyFlow state/history directory.')
      ..addFlag('json', negatable: false, help: 'Output JSON.');
  }

  final StringSink out;
  final StringSink err;
  final bool ansi;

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

    _printHistoryTable(out, entries, ansi: ansi);
    return 0;
  }
}

class _RulesCommand extends Command<int> {
  _RulesCommand(this.out) {
    argParser
      ..addOption('config', abbr: 'c', help: 'Path to rules.yaml.')
      ..addFlag('init', negatable: false, help: 'Write default rules.yaml to config path.')
      ..addFlag('force', negatable: false, help: 'Overwrite existing rules.yaml when used with --init.');
  }

  final StringSink out;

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

void _printPlanTable(
  StringSink out,
  ExecutionPlan plan, {
  required bool ansi,
}) {
  out.writeln('Plan ${plan.planId} — ${plan.targetDirectory}');
  if (plan.operations.isEmpty) {
    out.writeln('No top-level files found.');
    return;
  }

  final rows = <List<String>>[
    ['File', 'Action', 'Destination', 'Reason'],
  ];

  for (final op in plan.operations) {
    final file = p.basename(op.sourcePath);
    final actionTag = switch (op.action) {
      OperationAction.move => op.usedAi ? 'MOVE [AI]' : 'MOVE',
      OperationAction.moveDuplicate => 'DUPLICATE',
      OperationAction.archive => 'ARCHIVE',
      OperationAction.skip => 'SKIP',
    };
    final dest = op.action == OperationAction.skip
        ? '-'
        : p.relative(op.destinationPath, from: plan.targetDirectory);
    rows.add([file, actionTag, dest, op.reason]);
  }

  _writeAnsiTable(
    out,
    rows,
    ansi: ansi,
    columnColorizer: (col, text) {
      if (!ansi || col != 1) return text;
      if (text.startsWith('MOVE')) return '\x1B[32m$text\x1B[0m';
      if (text == 'DUPLICATE') return '\x1B[33m$text\x1B[0m';
      if (text == 'ARCHIVE') return '\x1B[36m$text\x1B[0m';
      if (text == 'SKIP') return '\x1B[90m$text\x1B[0m';
      return text;
    },
  );
  out.writeln(
    'Totals: ${plan.moveCount} move(s) (${plan.archiveCount} archive), ${plan.duplicateCount} duplicate(s), ${plan.skipCount} skipped',
  );
}

void _printHistoryTable(
  StringSink out,
  List<HistoryIndexEntry> entries, {
  required bool ansi,
}) {
  if (entries.isEmpty) {
    out.writeln('No batch history recorded.');
    return;
  }

  final rows = <List<String>>[
    ['Batch ID', 'Status', 'Timestamp', 'Moves', 'Target Directory'],
  ];
  for (final entry in entries) {
    rows.add([
      entry.batchId,
      entry.undone ? 'UNDONE' : 'ACTIVE',
      entry.executedAt.toLocal().toString().split('.').first,
      '${entry.moveCount}',
      entry.targetDirectory,
    ]);
  }

  _writeAnsiTable(
    out,
    rows,
    ansi: ansi,
    columnColorizer: (col, text) {
      if (!ansi || col != 1) return text;
      return text == 'ACTIVE' ? '\x1B[32m$text\x1B[0m' : '\x1B[90m$text\x1B[0m';
    },
  );
}

void _writeAnsiTable(
  StringSink out,
  List<List<String>> rows, {
  required bool ansi,
  String Function(int colIndex, String cell)? columnColorizer,
}) {
  final colCount = rows.first.length;
  final widths = List<int>.filled(colCount, 0);
  for (final row in rows) {
    for (var i = 0; i < colCount; i++) {
      if (row[i].length > widths[i]) {
        widths[i] = row[i].length;
      }
    }
  }

  String formatRow(List<String> row, {bool isHeader = false}) {
    final parts = <String>[];
    for (var i = 0; i < colCount; i++) {
      final padded = row[i].padRight(widths[i]);
      if (isHeader) {
        parts.add(ansi ? '\x1B[1m$padded\x1B[0m' : padded);
      } else if (columnColorizer != null) {
        final colored = columnColorizer(i, row[i]);
        final extraPad = ' ' * (widths[i] - row[i].length);
        parts.add('$colored$extraPad');
      } else {
        parts.add(padded);
      }
    }
    return parts.join(' | ');
  }

  out.writeln(formatRow(rows.first, isHeader: true));
  out.writeln(widths.map((w) => '-' * w).join('-+-'));
  for (var r = 1; r < rows.length; r++) {
    out.writeln(formatRow(rows[r]));
  }
}
