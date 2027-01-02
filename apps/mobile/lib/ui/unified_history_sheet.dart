part of 'ordo_mobile_app.dart';

enum _UnifiedHistoryFilter {
  all('All'),
  organized('Organized'),
  renamed('Renamed'),
  cleanups('Cleanups');

  const _UnifiedHistoryFilter(this.label);
  final String label;
}

class _HistoryHeaderButton extends StatelessWidget {
  const _HistoryHeaderButton({
    required this.isDark,
    required this.reduceTransparency,
    required this.onTap,
  });

  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return Semantics(
      button: true,
      label: 'History',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: _DirectionalSpecularRim(
            isDark: isDark,
            reduceTransparency: reduceTransparency,
            borderRadius: 1000,
            child: GlassButton(
              icon: Icon(CupertinoIcons.clock, size: 18, color: c.iconPrimary),
              width: 36,
              height: 36,
              iconSize: 18,
              excludeFromSemantics: true,
              useOwnLayer: !reduceTransparency,
              surfaceStyle: c.floatingSurfaceStyle,
              color: reduceTransparency ? c.solidButtonFill : null,
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> openUnifiedHistoryPage({
  required BuildContext context,
  required MobileController controller,
}) async {
  HapticFeedback.selectionClick();
  unawaited(controller.refreshUnifiedHistory());
  await Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      builder: (_) => _UnifiedHistoryPage(controller: controller),
    ),
  );
}

sealed class _ActivityTimelineItem {
  DateTime get timestamp;
  _UnifiedHistoryFilter get kind;
}

class _OrganizeTimelineItem extends _ActivityTimelineItem {
  _OrganizeTimelineItem(this.entry);
  final HistoryIndexEntry entry;

  @override
  DateTime get timestamp => entry.executedAt;

  @override
  _UnifiedHistoryFilter get kind => _UnifiedHistoryFilter.organized;
}

class _RenameTimelineItem extends _ActivityTimelineItem {
  _RenameTimelineItem(this.batch);
  final RenameBatchRecord batch;

  @override
  DateTime get timestamp => batch.executedAt;

  @override
  _UnifiedHistoryFilter get kind => _UnifiedHistoryFilter.renamed;
}

class _CleanupTimelineItem extends _ActivityTimelineItem {
  _CleanupTimelineItem(this.entry);
  final CleanupHistoryEntry entry;

  @override
  DateTime get timestamp => entry.executedAt;

  @override
  _UnifiedHistoryFilter get kind => _UnifiedHistoryFilter.cleanups;
}

class _UnifiedHistoryPage extends StatefulWidget {
  const _UnifiedHistoryPage({required this.controller});

  final MobileController controller;

  @override
  State<_UnifiedHistoryPage> createState() => _UnifiedHistoryPageState();
}

class _UnifiedHistoryPageState extends State<_UnifiedHistoryPage> {
  _UnifiedHistoryFilter _filter = _UnifiedHistoryFilter.all;

  Future<void> _confirmUndoOrganize(
    BuildContext context,
    HistoryIndexEntry entry,
  ) async {
    final ctrl = widget.controller;
    final c = _IosColors(
      ctrl.isDarkMode,
      reduceTransparency: ctrl.reduceTransparency,
    );
    await GlassDialog.show<void>(
      context: context,
      quality: ctrl.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Undo Organization?',
      message:
          'Move ${CleanerController.pluralize(entry.moveCount, 'file')} back to their previous folder inside ${ctrl.friendlyDirectoryLabel(entry.targetDirectory)}?',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Undo',
          isDestructive: true,
          isPrimary: true,
          onPressed: () async {
            Navigator.of(context).pop();
            await showIosOperationHud<BatchLog?>(
              context: context,
              appController: ctrl,
              activeTitle: 'Restoring...',
              initialTotal: entry.moveCount,
              accentColor: c.accentBlue,
              task: (_) => ctrl.undoBatch(entry.batchId),
              onResult: (log, hud) {
                if (log == null) {
                  hud.markPartialError(
                    title: 'Nothing to Undo',
                    subtitle: 'Batch could not be restored',
                  );
                } else if (log.failureCount == 0) {
                  hud.markCompleted(
                    title: 'Restored',
                    subtitle:
                        'Restored ${CleanerController.pluralize(log.successCount, 'file')}',
                  );
                } else {
                  hud.markPartialError(
                    title: 'Partially Restored',
                    subtitle:
                        '${log.successCount} restored · ${log.failureCount} skipped',
                  );
                }
              },
            );
          },
        ),
      ],
    );
  }

  void _openOrganizeDiffSheet(HistoryIndexEntry entry) {
    final ctrl = widget.controller;
    final isDark = ctrl.isDarkMode;
    final c = _IosColors(isDark, reduceTransparency: ctrl.reduceTransparency);
    final batchFuture = ctrl.loadBatchDetails(entry.batchId);

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: FutureBuilder<BatchLog?>(
              future: batchFuture,
              initialData: ctrl.getBatchDetails(entry.batchId),
              builder: (_, snapshot) {
                final batch = snapshot.data;
                final loading =
                    snapshot.connectionState == ConnectionState.waiting &&
                        batch == null;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Organized ${CleanerController.pluralize(entry.moveCount, 'file')} in ${ctrl.friendlyDirectoryLabel(entry.targetDirectory)}',
                      style: _IosTypography.title(isDark),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatFriendlyDateTime(entry.executedAt),
                      style: _IosTypography.secondary(isDark),
                    ),
                    const SizedBox(height: 14),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: CupertinoActivityIndicator()),
                      )
                    else if (batch == null || batch.moves.isEmpty)
                      Text(
                        'No move records found.',
                        style: _IosTypography.secondary(isDark),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 300),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const BouncingScrollPhysics(),
                          itemCount: batch.moves.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, color: c.hairlineDivider),
                          itemBuilder: (_, idx) {
                            final move = batch.moves[idx];
                            final src = p.basename(move.sourcePath);
                            final dstFolder = p.basename(
                              p.dirname(move.destinationPath),
                            );
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(src, style: _IosTypography.body(isDark)),
                                  Text(
                                    'Moved to $dstFolder',
                                    style: _IosTypography.secondary(isDark),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        GlassButton.custom(
                          onTap: () => Navigator.of(sheetCtx).pop(),
                          surfaceStyle: GlassSurfaceStyle.solid,
                          color: c.inputFill,
                          size: GlassButtonSize.medium,
                          shape:
                              const LiquidRoundedSuperellipse(borderRadius: 14),
                          child: Text(
                            'Close',
                            style: _IosTypography.button(isDark),
                          ),
                        ),
                        if (!entry.undone && entry.moveCount > 0) ...[
                          const SizedBox(width: 10),
                          GlassButton.custom(
                            onTap: () {
                              Navigator.of(sheetCtx).pop();
                              _confirmUndoOrganize(context, entry);
                            },
                            surfaceStyle: GlassSurfaceStyle.solid,
                            color: c.destructiveRed,
                            style: GlassButtonStyle.prominent,
                            tintColor: c.destructiveRed,
                            size: GlassButtonSize.medium,
                            shape: const LiquidRoundedSuperellipse(
                              borderRadius: 14,
                            ),
                            child: Text(
                              'Undo Batch',
                              style: _IosTypography.button(
                                isDark,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([ctrl, ctrl.smartRename]),
      builder: (context, _) {
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final bottomPad = MediaQuery.paddingOf(context).bottom + 24;

        final timeline = <_ActivityTimelineItem>[
          for (final o in ctrl.historyEntries) _OrganizeTimelineItem(o),
          for (final r in ctrl.smartRename.historyBatches)
            _RenameTimelineItem(r),
          for (final cl in ctrl.cleanupHistoryEntries)
            _CleanupTimelineItem(cl),
        ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));

        final filtered = _filter == _UnifiedHistoryFilter.all
            ? timeline
            : timeline
                .where((item) => item.kind == _filter)
                .toList(growable: false);

        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: _IosAmbientBackground(
                  isDark: isDark,
                  reduceTransparency: reduceTransparency,
                ),
              ),
            ),
            Scaffold(
              backgroundColor: Colors.transparent,
              body: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: Row(
                        children: [
                          _SettingsBackButton(
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Activity History',
                              style: _IosTypography.title(isDark),
                            ),
                          ),
                          _IosCircleIconButton(
                            icon: CupertinoIcons.arrow_clockwise,
                            isDark: isDark,
                            onPressed: ctrl.refreshUnifiedHistory,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                      child: GlassSegmentedControl(
                        useOwnLayer: !reduceTransparency,
                        quality:
                            reduceTransparency ? GlassQuality.minimal : null,
                        backgroundColor: reduceTransparency
                            ? (isDark
                                ? const Color(0xFF1C1C1E)
                                : const Color(0xFFE5E5EA))
                            : null,
                        selectedTextStyle: _IosTypography.button(
                          isDark,
                          fontSize: 12.5,
                        ),
                        unselectedTextStyle: _IosTypography.button(
                          isDark,
                          fontSize: 12.5,
                          color: c.secondaryText,
                        ),
                        segments: [
                          for (final f in _UnifiedHistoryFilter.values)
                            GlassSegment(label: f.label),
                        ],
                        selectedIndex: _UnifiedHistoryFilter.values.indexOf(_filter),
                        onSegmentSelected: (idx) {
                          HapticFeedback.selectionClick();
                          setState(
                            () => _filter = _UnifiedHistoryFilter.values[idx],
                          );
                        },
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  'No activity recorded for this filter yet.',
                                  style: _IosTypography.secondary(isDark),
                                ),
                              ),
                            )
                          : ListView.separated(
                              physics: const BouncingScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                bottomPad,
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (ctx, i) {
                                final item = filtered[i];
                                return _buildActivityCard(
                                  context: context,
                                  item: item,
                                  isDark: isDark,
                                  c: c,
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildActivityCard({
    required BuildContext context,
    required _ActivityTimelineItem item,
    required bool isDark,
    required _IosColors c,
  }) {
    final ctrl = widget.controller;

    switch (item) {
      case _OrganizeTimelineItem(:final entry):
        final title =
            'Organized ${CleanerController.pluralize(entry.moveCount, 'file')} in ${ctrl.friendlyDirectoryLabel(entry.targetDirectory)}';
        final reversible = !entry.undone && entry.moveCount > 0;
        return _IosGroupedCard(
          isDark: isDark,
          reduceTransparency: ctrl.reduceTransparency,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _CategoryBadgeIcon(
                icon: CupertinoIcons.folder_badge_person_crop,
                color: c.accentBlue,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openOrganizeDiffSheet(entry),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: _IosTypography.body(isDark)),
                      const SizedBox(height: 2),
                      Text(
                        '${formatFriendlyDateTime(entry.executedAt)} · ${entry.undone ? 'Undone' : 'Tap to inspect'}',
                        style: _IosTypography.secondary(isDark),
                      ),
                    ],
                  ),
                ),
              ),
              if (reversible) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _confirmUndoOrganize(context, entry),
                  child: _MutedPill(
                    label: 'Undo',
                    bgColor: c.offlineBg,
                    fgColor: c.offlineFg,
                  ),
                ),
              ],
            ],
          ),
        );

      case _RenameTimelineItem(:final batch):
        final count = batch.operations.length;
        final title =
            'Renamed ${CleanerController.pluralize(count, 'file')}';
        return _IosGroupedCard(
          isDark: isDark,
          reduceTransparency: ctrl.reduceTransparency,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const _CategoryBadgeIcon(
                icon: CupertinoIcons.wand_stars,
                color: Color(0xFFBF5AF2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showRenameHistorySheet(
                    context: context,
                    controller: ctrl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: _IosTypography.body(isDark)),
                      const SizedBox(height: 2),
                      Text(
                        '${formatFriendlyDateTime(batch.executedAt)} · ${batch.undone ? 'Undone' : 'Tap to review'}',
                        style: _IosTypography.secondary(isDark),
                      ),
                    ],
                  ),
                ),
              ),
              if (batch.canUndo) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () async {
                    HapticFeedback.mediumImpact();
                    final res = await ctrl.smartRename.undoBatch(batch.batchId);
                    if (context.mounted) {
                      GlassToast.show(
                        context,
                        message:
                            'Restored ${CleanerController.pluralize(res.restoredCount, 'file')}',
                        type: res.failedCount == 0
                            ? GlassToastType.info
                            : GlassToastType.warning,
                      );
                    }
                  },
                  child: _MutedPill(
                    label: 'Undo',
                    bgColor: c.offlineBg,
                    fgColor: c.offlineFg,
                  ),
                ),
              ],
            ],
          ),
        );

      case _CleanupTimelineItem(:final entry):
        final title =
            'Cleaned ${CleanerController.pluralize(entry.deletedCount, 'item')} (${CleanerController.formatBytes(entry.reclaimedBytes)})';
        return _IosGroupedCard(
          isDark: isDark,
          reduceTransparency: ctrl.reduceTransparency,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const _CategoryBadgeIcon(
                icon: CupertinoIcons.trash_fill,
                color: Color(0xFFFF375F),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _IosTypography.body(isDark)),
                    const SizedBox(height: 2),
                    Text(
                      '${formatFriendlyDateTime(entry.executedAt)} · Permanent cleanup',
                      style: _IosTypography.secondary(isDark),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    }
  }
}
