import 'package:uuid/uuid.dart';

import '../models/execution_plan.dart';
import '../models/move_operation.dart';
import '../models/rule_config.dart';
import '../ports/file_system_adapter.dart';
import '../utils/virtual_path.dart';
import 'duplicate_detector.dart';
import 'rule_engine.dart';
import 'safety_guard.dart';

class Planner {
  Planner({
    required this.fs,
    required this.config,
    SafetyGuard? safetyGuard,
    RuleEngine? ruleEngine,
    DuplicateDetector? duplicateDetector,
    bool caseInsensitivePaths = false,
    Uuid? uuid,
  })  : safetyGuard = safetyGuard ?? const SafetyGuard(),
        ruleEngine = ruleEngine ?? RuleEngine(),
        duplicateDetector = duplicateDetector ??
            DuplicateDetector(fs, caseInsensitivePaths: caseInsensitivePaths),
        _uuid = uuid ?? const Uuid();

  final FileSystemAdapter fs;
  final RuleConfig config;
  final SafetyGuard safetyGuard;
  final RuleEngine ruleEngine;
  final DuplicateDetector duplicateDetector;
  final Uuid _uuid;

  /// Pure, side-effect-free planning pass. Never mutates the filesystem.
  Future<ExecutionPlan> buildPlan(
    String targetDir, {
    bool useAi = false,
    DateTime? now,
  }) async {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final entries = await fs.listTopLevelFiles(targetDir);
    entries.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final skippedOps = <MoveOperation>[];
    final candidates = <CandidateMove>[];

    for (final entry in entries) {
      final skipReason = safetyGuard.evaluate(entry, config, now: referenceNow);
      if (skipReason != null) {
        skippedOps.add(
          MoveOperation(
            sourcePath: entry.path,
            destinationPath: entry.path,
            category: 'Skipped',
            action: OperationAction.skip,
            reason: skipReason,
          ),
        );
        continue;
      }

      final coldDays = config.coldArchiveDays;
      if (coldDays != null &&
          referenceNow.difference(entry.modifiedAt.toUtc()).inDays >= coldDays) {
        final modifiedUtc = entry.modifiedAt.toUtc();
        final year = modifiedUtc.year.toString();
        final month = modifiedUtc.month.toString().padLeft(2, '0');
        final archiveCategory = VirtualPath.isVirtual(targetDir)
            ? 'Archive/$year-$month'
            : VirtualPath.join('Archive', '$year-$month');
        candidates.add(
          CandidateMove(
            entry: entry,
            targetCategory: archiveCategory,
            targetFilename: entry.name,
            action: OperationAction.archive,
            reason: 'Older than $coldDays days (cold archive)',
          ),
        );
        continue;
      }

      final classification = await ruleEngine.classify(
        entry,
        config,
        useAi: useAi,
      );
      candidates.add(
        CandidateMove(
          entry: entry,
          targetCategory: classification.category,
          targetFilename: classification.targetFilename,
          action: OperationAction.move,
          reason: classification.reason,
          usedAi: classification.usedAi,
        ),
      );
    }

    final resolvedMoves = await duplicateDetector.resolveBatch(
      targetDir: targetDir,
      candidates: candidates,
    );

    final allOps = <MoveOperation>[
      ...resolvedMoves,
      ...skippedOps,
    ];

    return ExecutionPlan(
      planId: _uuid.v4(),
      targetDirectory: targetDir,
      createdAt: referenceNow,
      operations: List<MoveOperation>.unmodifiable(allOps),
    );
  }
}
