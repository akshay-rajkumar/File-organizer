part of 'ordo_mobile_app.dart';

enum _ScreenshotFilterMode {
  all('All'),
  older30('> 30d'),
  older90('> 90d'),
  largest('Largest');

  const _ScreenshotFilterMode(this.label);
  final String label;
}

class _ScreenshotCleanerSheet extends StatefulWidget {
  const _ScreenshotCleanerSheet({
    required this.controller,
    required this.cleaner,
  });

  final MobileController controller;
  final CleanerController cleaner;

  @override
  State<_ScreenshotCleanerSheet> createState() =>
      _ScreenshotCleanerSheetState();
}

class _ScreenshotCleanerSheetState extends State<_ScreenshotCleanerSheet> {
  _ScreenshotFilterMode _filter = _ScreenshotFilterMode.all;

  List<ScreenshotItem> _filteredItems(ScreenshotScanResult scan) {
    final Iterable<ScreenshotItem> source = switch (_filter) {
      _ScreenshotFilterMode.all || _ScreenshotFilterMode.largest => scan.items,
      _ScreenshotFilterMode.older30 => scan.items.where(
          (i) =>
              i.ageBucket == ScreenshotAgeBucket.days30To90 ||
              i.ageBucket == ScreenshotAgeBucket.olderThan90Days,
        ),
      _ScreenshotFilterMode.older90 => scan.items.where(
          (i) => i.ageBucket == ScreenshotAgeBucket.olderThan90Days,
        ),
    };
    final list = source.toList(growable: false);
    if (_filter == _ScreenshotFilterMode.largest) {
      list.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    }
    return list;
  }

  List<ScreenshotAgeBucket> _bucketsForFilter() {
    return switch (_filter) {
      _ScreenshotFilterMode.older90 => const [
          ScreenshotAgeBucket.olderThan90Days,
        ],
      _ScreenshotFilterMode.older30 => const [
          ScreenshotAgeBucket.olderThan90Days,
          ScreenshotAgeBucket.days30To90,
        ],
      _ => const [
          ScreenshotAgeBucket.olderThan90Days,
          ScreenshotAgeBucket.days30To90,
          ScreenshotAgeBucket.days7To30,
          ScreenshotAgeBucket.last7Days,
        ],
    };
  }

  Future<void> _confirmAndDelete(List<ScreenshotItem> selected) async {
    if (selected.isEmpty || widget.cleaner.isDeleting) return;
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final totalBytes = selected.fold<int>(0, (s, e) => s + e.sizeBytes);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete ${CleanerController.pluralize(selected.length, 'Screenshot')}?',
      message:
          'Permanently delete ${CleanerController.pluralize(selected.length, 'screenshot')} (${CleanerController.formatBytes(totalBytes)})? Permanent deletion cannot be undone.',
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
            final cleanables =
                selected.map((e) => e.toCleanableItem()).toList(growable: false);
            final report = await showIosOperationHud<CleanExecutionReport?>(
              context: context,
              appController: widget.controller,
              activeTitle: 'Deleting...',
              initialTotal: cleanables.length,
              accentColor: c.destructiveRed,
              task: (hud) => widget.cleaner.deleteSelected(
                cleanables,
                onProgress: (deletedSoFar, totalCount, _, _) {
                  hud.updateProgress(deletedSoFar, totalCount);
                },
              ),
              onResult: (report, hud) {
                if (report == null) {
                  hud.markPartialError(
                    title: 'Cleanup Failed',
                    subtitle: 'Could not delete selected screenshots',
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
            if (!mounted || report == null) return;
            final remaining = widget.cleaner.screenshotScan?.items ?? const [];
            if (report.failedCount == 0 && remaining.isEmpty) {
              Navigator.of(context).pop();
            }
          },
        ),
      ],
    );
  }

  void _openLightbox(List<CleanableItem> pool, int initialIndex) {
    HapticFeedback.selectionClick();
    showUnifiedMediaPreviewLightbox(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: pool,
      initialIndex: initialIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.90;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListenableBuilder(
        listenable: widget.cleaner,
        builder: (context, _) {
          final result = widget.cleaner.scanResult;
          final shotScan = widget.cleaner.screenshotScan;
          final items =
              shotScan == null ? const <ScreenshotItem>[] : _filteredItems(shotScan);
          final selected = items
              .where((item) => widget.cleaner.isSelected(item.path))
              .toList(growable: false);
          final selectedBytes = selected.fold<int>(0, (s, e) => s + e.sizeBytes);

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Screenshots',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.title(isDark),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              shotScan == null
                                  ? 'Run Scan Storage first'
                                  : '${CleanerController.pluralize(shotScan.items.length, 'screenshot')} · ${CleanerController.formatBytes(shotScan.totalBytes)}',
                              maxLines: 1,
                              softWrap: false,
                              style: _IosTypography.secondary(isDark).copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _IosCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                if (shotScan != null &&
                    (shotScan.items.isNotEmpty ||
                        shotScan.olderThan30DaysCount > 0)) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (shotScan.items.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            final swipeItems = items
                                .map(
                                  (e) => SwipePhotoItem(
                                    path: e.path,
                                    name: e.name,
                                    sizeBytes: e.sizeBytes,
                                    modifiedAt: e.modifiedAt,
                                    albumName: 'Screenshots',
                                  ),
                                )
                                .toList(growable: false);
                            launchSwipeCleanSession(
                              context: context,
                              controller: widget.controller,
                              cleaner: widget.cleaner,
                              title: 'Screenshots',
                              items: swipeItems,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: ShapeDecoration(
                              color: c.accentBlue.withValues(alpha: 0.14),
                              shape: const StadiumBorder(),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.rectangle_stack,
                                  size: 13,
                                  color: c.accentBlue,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Swipe',
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 12,
                                    color: c.accentBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (shotScan.olderThan30DaysCount > 0)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.cleaner.selectScreenshotsOlderThan30Days();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: ShapeDecoration(
                              color: c.accentBlue.withValues(alpha: 0.14),
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              'Select > 30 Days',
                              style: _IosTypography.button(
                                isDark,
                                fontSize: 12,
                                color: c.accentBlue,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),

                if (result == null || shotScan == null)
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
                            widget.cleaner.startScan();
                          },
                        ),
                      ],
                    ),
                  )
                else ...[
                  GlassSegmentedControl(
                    useOwnLayer: !reduceTransparency,
                    quality: reduceTransparency ? GlassQuality.minimal : null,
                    backgroundColor: reduceTransparency
                        ? (isDark
                            ? const Color(0xFF1C1C1E)
                            : const Color(0xFFE5E5EA))
                        : null,
                    selectedTextStyle: _IosTypography.button(isDark, fontSize: 12.5),
                    unselectedTextStyle: _IosTypography.button(
                      isDark,
                      fontSize: 12.5,
                      color: c.secondaryText,
                    ),
                    segments: [
                      for (final mode in _ScreenshotFilterMode.values)
                        GlassSegment(label: mode.label),
                    ],
                    selectedIndex: _filter.index,
                    onSegmentSelected: (idx) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _filter = _ScreenshotFilterMode.values[idx];
                      });
                    },
                  ),
                  const SizedBox(height: 12),

                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 34),
                      child: Center(
                        child: Text(
                          'No screenshots match this filter.',
                          style: _IosTypography.secondary(isDark),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: CustomScrollView(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        slivers: [
                          if (_filter == _ScreenshotFilterMode.largest) ...[
                            SliverToBoxAdapter(
                              child: _ScreenshotSectionHeader(
                                title: 'Largest Screenshots',
                                count: items.length,
                                totalBytes: items.fold<int>(
                                  0,
                                  (s, e) => s + e.sizeBytes,
                                ),
                                allSelected: items.every(
                                  (e) => widget.cleaner.isSelected(e.path),
                                ),
                                isDark: isDark,
                                onToggleSection: () {
                                  HapticFeedback.selectionClick();
                                  final cleanables = items
                                      .map((e) => e.toCleanableItem())
                                      .toList(growable: false);
                                  if (items.every(
                                    (e) => widget.cleaner.isSelected(e.path),
                                  )) {
                                    widget.cleaner.deselectAll(cleanables);
                                  } else {
                                    widget.cleaner.selectAll(cleanables);
                                  }
                                },
                              ),
                            ),
                            _buildGridSliver(items, isDark),
                          ] else
                            for (final bucket in _bucketsForFilter()) ...[
                              if ((shotScan.buckets[bucket] ?? const [])
                                  .isNotEmpty) ...[
                                SliverToBoxAdapter(
                                  child: _ScreenshotSectionHeader(
                                    title: bucket.label,
                                    count: shotScan.buckets[bucket]!.length,
                                    totalBytes: shotScan.buckets[bucket]!.fold<int>(
                                      0,
                                      (s, e) => s + e.sizeBytes,
                                    ),
                                    allSelected: shotScan.buckets[bucket]!.every(
                                      (e) => widget.cleaner.isSelected(e.path),
                                    ),
                                    isDark: isDark,
                                    onToggleSection: () {
                                      HapticFeedback.selectionClick();
                                      final bucketItems =
                                          shotScan.buckets[bucket]!;
                                      final cleanables = bucketItems
                                          .map((e) => e.toCleanableItem())
                                          .toList(growable: false);
                                      if (bucketItems.every(
                                        (e) => widget.cleaner.isSelected(e.path),
                                      )) {
                                        widget.cleaner.deselectAll(cleanables);
                                      } else {
                                        widget.cleaner.selectAll(cleanables);
                                      }
                                    },
                                  ),
                                ),
                                _buildGridSliver(
                                  shotScan.buckets[bucket]!,
                                  isDark,
                                ),
                                const SliverToBoxAdapter(
                                  child: SizedBox(height: 14),
                                ),
                              ],
                            ],
                        ],
                      ),
                    ),

                  const SizedBox(height: 12),
                  _IosPrimarySquircleButton(
                    label: selected.isEmpty
                        ? 'Select Screenshots to Delete'
                        : 'Delete Selected (${selected.length} · ${CleanerController.formatBytes(selectedBytes)})',
                    icon: CupertinoIcons.trash_fill,
                    height: 50,
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    enabled: selected.isNotEmpty && !widget.cleaner.isDeleting,
                    backgroundColor: c.destructiveRed,
                    insideSolidCard: true,
                    onTap: () => _confirmAndDelete(selected),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildGridSliver(List<ScreenshotItem> items, bool isDark) {
    final cleanables =
        items.map((e) => e.toCleanableItem()).toList(growable: false);
    return _UnifiedMediaGridSliver(
      items: cleanables,
      cleaner: widget.cleaner,
      isDark: isDark,
      isSelected: (path) => widget.cleaner.isSelected(path),
      onToggleSelect: (cleanable) =>
          widget.cleaner.toggleItemSelection(cleanable.path),
      onOpenPreview: (idx) => _openLightbox(cleanables, idx),
    );
  }
}

class _ScreenshotSectionHeader extends StatelessWidget {
  const _ScreenshotSectionHeader({
    required this.title,
    required this.count,
    required this.totalBytes,
    required this.allSelected,
    required this.isDark,
    required this.onToggleSection,
  });

  final String title;
  final int count;
  final int totalBytes;
  final bool allSelected;
  final bool isDark;
  final VoidCallback onToggleSection;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${title.toUpperCase()} (${CleanerController.formatCount(count)} · ${CleanerController.formatBytes(totalBytes)})',
              style: _IosTypography.microLabel(isDark),
            ),
          ),
          GestureDetector(
            onTap: onToggleSection,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Text(
                allSelected ? 'Clear' : 'Select All',
                style: _IosTypography.button(
                  isDark,
                  fontSize: 12.5,
                  color: c.accentBlue,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
