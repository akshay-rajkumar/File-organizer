part of 'ordo_mobile_app.dart';

class _RedundantArchiveSheet extends StatelessWidget {
  const _RedundantArchiveSheet({
    required this.controller,
    required this.cleaner,
  });

  final MobileController controller;
  final CleanerController cleaner;

  Future<void> _confirmAndDelete(
    BuildContext context,
    List<RedundantArchiveItem> selected,
  ) async {
    if (selected.isEmpty || cleaner.isDeleting) return;
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final totalBytes = selected.fold<int>(0, (s, e) => s + e.archiveSizeBytes);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete ${CleanerController.pluralize(selected.length, 'Archive')}?',
      message:
          'Delete ${CleanerController.pluralize(selected.length, 'archive file')} (${CleanerController.formatBytes(totalBytes)})? Only the archive files will be deleted; extracted folders will remain untouched.',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Delete',
          isDestructive: true,
          isPrimary: true,
          onPressed: () async {
            Navigator.of(context).pop();
            final cleanables = selected
                .map((e) => e.toCleanableItem())
                .toList(growable: false);
            final report = await showIosOperationHud<CleanExecutionReport?>(
              context: context,
              appController: controller,
              activeTitle: 'Deleting...',
              initialTotal: cleanables.length,
              accentColor: c.destructiveRed,
              task: (hud) => cleaner.deleteSelected(
                cleanables,
                onProgress: (deletedSoFar, totalCount, _, _) {
                  hud.updateProgress(deletedSoFar, totalCount);
                },
              ),
              onResult: (report, hud) {
                if (report == null) {
                  hud.markPartialError(
                    title: 'Cleanup Failed',
                    subtitle: 'Could not delete selected archives',
                  );
                  return;
                }
                final freed = CleanerController.formatBytes(
                  report.reclaimedBytes,
                );
                if (report.failedCount == 0) {
                  hud.markCompleted(
                    title: 'Cleaned',
                    subtitle: 'Freed $freed',
                  );
                } else {
                  hud.markPartialError(
                    title: 'Partially Cleaned',
                    subtitle: 'Freed $freed · ${report.failedCount} skipped',
                  );
                }
              },
            );
            if (!context.mounted || report == null) return;
            final remaining = cleaner.redundantArchiveScan?.items ?? const [];
            if (report.failedCount == 0 && remaining.isEmpty) {
              Navigator.of(context).pop();
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListenableBuilder(
        listenable: cleaner,
        builder: (context, _) {
          final result = cleaner.scanResult;
          final archiveScan = cleaner.redundantArchiveScan;
          final items = archiveScan?.items ?? const <RedundantArchiveItem>[];
          final selected = items
              .where((item) => cleaner.isSelected(item.archivePath))
              .toList(growable: false);
          final selectedBytes = selected.fold<int>(
            0,
            (s, e) => s + e.archiveSizeBytes,
          );
          final hasExactMatches = items.any(
            (e) => e.confidence == ArchiveMatchConfidence.exact,
          );

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Extracted Archives',
                            style: _IosTypography.title(isDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            archiveScan == null
                                ? 'Run Scan Storage first'
                                : '${CleanerController.pluralize(items.length, 'archive')} · ${CleanerController.formatBytes(archiveScan.totalReclaimableBytes)} reclaimable',
                            style: _IosTypography.secondary(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hasExactMatches)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            cleaner.selectExactRedundantArchives();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: ShapeDecoration(
                              color: c.accentBlue.withValues(alpha: 0.14),
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              'Select Exact Matches',
                              style: _IosTypography.button(
                                isDark,
                                fontSize: 12,
                                color: c.accentBlue,
                              ),
                            ),
                          ),
                        ),
                      ),
                    _IosCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (result == null || archiveScan == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Column(
                      children: [
                        Text(
                          'No storage scan data yet.',
                          style: _IosTypography.secondary(isDark),
                        ),
                        const SizedBox(height: 14),
                        _IosPrimarySquircleButton(
                          label: 'Scan Storage Now',
                          height: 48,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          insideSolidCard: true,
                          onTap: () {
                            Navigator.of(context).pop();
                            cleaner.startScan();
                          },
                        ),
                      ],
                    ),
                  )
                else if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 34),
                    child: Center(
                      child: Text(
                        'No redundant archives found.',
                        style: _IosTypography.secondary(isDark),
                      ),
                    ),
                  )
                else ...[
                  Flexible(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      child: GlassGroupedSection(
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.cardSurface,
                        margin: EdgeInsets.zero,
                        children: [
                          for (final item in items)
                            _RedundantArchiveRow(
                              item: item,
                              selected: cleaner.isSelected(item.archivePath),
                              isDark: isDark,
                              onToggle: () {
                                HapticFeedback.selectionClick();
                                cleaner.toggleItemSelection(item.archivePath);
                              },
                              onInspectDetails: () {
                                HapticFeedback.selectionClick();
                                _showFileDetailsSheet(
                                  context: context,
                                  controller: controller,
                                  operation: MoveOperation(
                                    sourcePath: item.archivePath,
                                    destinationPath: item.extractedFolderPath,
                                    category: 'Archives',
                                    action: OperationAction.skip,
                                    reason:
                                        'Extracted to ${item.extractedFolderName}/ (${item.extractedFileCount} files)',
                                    usedAi: false,
                                  ),
                                  targetDirectory: p.dirname(item.archivePath),
                                  onDeleted: () => unawaited(
                                    cleaner.recordExternalDeletedPaths({
                                      item.archivePath,
                                    }),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _IosPrimarySquircleButton(
                    label: selected.isEmpty
                        ? 'Select Archives to Delete'
                        : 'Delete Selected Archives (${CleanerController.formatBytes(selectedBytes)})',
                    icon: CupertinoIcons.trash_fill,
                    height: 50,
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    enabled: selected.isNotEmpty && !cleaner.isDeleting,
                    backgroundColor: c.destructiveRed,
                    insideSolidCard: true,
                    onTap: () => _confirmAndDelete(context, selected),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RedundantArchiveRow extends StatelessWidget {
  const _RedundantArchiveRow({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.onToggle,
    required this.onInspectDetails,
  });

  final RedundantArchiveItem item;
  final bool selected;
  final bool isDark;
  final VoidCallback onToggle;
  final VoidCallback onInspectDetails;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    final isExact = item.confidence == ArchiveMatchConfidence.exact;
    final local = item.archiveModifiedAt.toLocal();
    final dateText =
        '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _CleanCircleCheck(selected: selected, isDark: isDark),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item.archiveName} · ${CleanerController.formatBytes(item.archiveSizeBytes)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.body(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          dateText,
                          style: _IosTypography.secondary(isDark).copyWith(
                            fontSize: 11.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (isExact)
                      Text(
                        '✓ Extracted to ${item.extractedFolderName}/ · ${CleanerController.formatBytes(item.extractedFolderBytes)} · ${item.extractedFileCount} files',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _IosTypography.secondary(isDark).copyWith(
                          fontSize: 12,
                          color: c.activeFg,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )
                    else ...[
                      _MutedPill(
                        label: 'Partial match · verify folder',
                        bgColor: c.warningBg,
                        fgColor: c.warningFg,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${item.extractedFolderName}/ (${CleanerController.formatBytes(item.extractedFolderBytes)} · ${item.extractedFileCount} files)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _IosTypography.secondary(isDark)
                            .copyWith(fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _IosCircleIconButton(
                icon: CupertinoIcons.ellipsis,
                isDark: isDark,
                onPressed: onInspectDetails,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
