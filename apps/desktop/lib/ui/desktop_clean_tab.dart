part of 'ordo_app.dart';

enum _DesktopCleanKind {
  junkAndEmpty,
  obsoleteInstallers,
  duplicates,
  largeFiles,
  cachesAndTrash,
}

enum _DesktopCleanSortMode { largest, newest, name }

class _DesktopCleanTab extends StatelessWidget {
  const _DesktopCleanTab({
    super.key,
    required this.controller,
  });

  final OrdoController controller;

  @override
  Widget build(BuildContext context) {
    final cleaner = controller.cleaner;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, cleaner]),
      builder: (context, _) {
        final isDark = controller.isDarkMode;
        final reduceTransparency = controller.reduceTransparency;
        final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
        final result = cleaner.scanResult;
        final breakdown = cleaner.overviewBreakdown;

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Clean', style: _MacTypography.title(isDark).copyWith(fontSize: 22)),
                            const SizedBox(height: 2),
                            Text(
                              'Inspect Linux clutter, obsolete installers, exact SHA-256 duplicates, large files, and user caches locally.',
                              style: _MacTypography.secondary(isDark),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _MacCircleIconButton(
                        icon: CupertinoIcons.arrow_clockwise,
                        isDark: isDark,
                        onPressed:
                            cleaner.isScanning ? () {} : cleaner.refreshStorageStats,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (cleaner.errorMessage != null) ...[
                    _MacElevatedCard(
                      isDark: isDark,
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        cleaner.errorMessage!,
                        style: _MacTypography.secondary(isDark)
                            .copyWith(color: c.offlineFg),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 1. Storage Overview Dashboard Card
                  RepaintBoundary(
                    child: _DesktopStorageOverviewCard(
                      breakdown: breakdown,
                      scanResult: result,
                      isScanning: cleaner.isScanning,
                      scanPhase: cleaner.scanPhase,
                      filesScanned: cleaner.filesScanned,
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      onScanTap: cleaner.startScan,
                      onCancelTap: cleaner.cancelScan,
                    ),
                  ),

                  const SizedBox(height: 22),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      'STORAGE CLUTTER & TOOLS',
                      style: _MacTypography.microLabel(isDark),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 2. Five Interactive Cleaner Category Cards
                  RepaintBoundary(
                    child: GlassGroupedSection(
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.cardSurface,
                      margin: EdgeInsets.zero,
                      children: [
                        _buildCategoryRow(
                          context: context,
                          isDark: isDark,
                          icon: CupertinoIcons.trash_fill,
                          badgeColor: _kMacAmber,
                          title: 'Junk, Temp & Empty Folders',
                          subtitle: result == null
                              ? 'Temporary files (.tmp, .swp, *~), thumbnails, empty folders'
                              : '${result.junkItems.length + result.emptyFolders.length} item(s) · ${DesktopCleanerController.formatBytes(result.junkReclaimableBytes)}',
                          trailingPill: result == null
                              ? null
                              : (
                                  label: cleaner.selectedCountFor(
                                            cleaner.junkAndEmptyItems,
                                          ) >
                                          0
                                      ? '${cleaner.selectedCountFor(cleaner.junkAndEmptyItems)} selected'
                                      : '${result.junkItems.length + result.emptyFolders.length}',
                                  bg: cleaner.selectedCountFor(
                                            cleaner.junkAndEmptyItems,
                                          ) >
                                          0
                                      ? c.warningBg
                                      : c.skipBg,
                                  fg: cleaner.selectedCountFor(
                                            cleaner.junkAndEmptyItems,
                                          ) >
                                          0
                                      ? c.warningFg
                                      : c.skipFg,
                                ),
                          onTap: () => _openReviewSheet(
                            context,
                            _DesktopCleanKind.junkAndEmpty,
                          ),
                        ),
                        _buildCategoryRow(
                          context: context,
                          isDark: isDark,
                          icon: CupertinoIcons.cube_box_fill,
                          badgeColor: const Color(0xFF5E5CE6),
                          title: 'Obsolete Linux Installers',
                          subtitle: result == null
                              ? '.deb, .rpm, .AppImage, .flatpakref, .snap, .run in Downloads'
                              : '${result.installerItems.length} installer(s) · ${DesktopCleanerController.formatBytes(result.installerReclaimableBytes)}',
                          trailingPill: result == null
                              ? null
                              : (
                                  label: '${result.installerItems.length}',
                                  bg: result.installerItems.isEmpty
                                      ? c.skipBg
                                      : c.archiveBg,
                                  fg: result.installerItems.isEmpty
                                      ? c.skipFg
                                      : c.archiveFg,
                                ),
                          onTap: () => _openReviewSheet(
                            context,
                            _DesktopCleanKind.obsoleteInstallers,
                          ),
                        ),
                        _buildCategoryRow(
                          context: context,
                          isDark: isDark,
                          icon: CupertinoIcons.doc_on_doc_fill,
                          badgeColor: _kMacBlue,
                          title: 'Duplicate Files (SHA-256)',
                          subtitle: result == null
                              ? 'Exact byte-for-byte duplicates · Keep Oldest protection'
                              : result.duplicateGroups.isEmpty
                                  ? 'No exact duplicates found'
                                  : '${result.duplicateGroups.length} cluster(s) · ${DesktopCleanerController.formatBytes(result.duplicateReclaimableBytes)} reclaimable',
                          trailingPill: result == null
                              ? null
                              : (
                                  label: 'Keep Oldest',
                                  bg: c.categoryBg,
                                  fg: c.categoryFg,
                                ),
                          onTap: () => _openReviewSheet(
                            context,
                            _DesktopCleanKind.duplicates,
                          ),
                        ),
                        GlassListTile(
                          leading: _CleanIconBadge(
                            icon: CupertinoIcons.arrow_up_left_arrow_down_right,
                            color: const Color(0xFFBF5AF2),
                            isDark: isDark,
                          ),
                          title: Text(
                            'Large Files',
                            style: _MacTypography.body(isDark),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                result == null
                                    ? 'Largest files above selected threshold'
                                    : '${result.largeFiles.length} file(s) ≥ ${DesktopCleanerController.formatBytes(cleaner.largeFileThresholdBytes)} · ${DesktopCleanerController.formatBytes(result.largeFilesReclaimableBytes)}',
                                style: _MacTypography.secondary(isDark),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: 390,
                                child: GlassSegmentedControl(
                                  useOwnLayer: !reduceTransparency,
                                  quality: reduceTransparency
                                      ? GlassQuality.minimal
                                      : null,
                                  backgroundColor: reduceTransparency
                                      ? (isDark
                                          ? const Color(0xFF2C2C2E)
                                          : const Color(0xFFE5E5EA))
                                      : null,
                                  indicatorColor: reduceTransparency
                                      ? (isDark
                                          ? const Color(0xFF48484A)
                                          : Colors.white)
                                      : null,
                                  selectedIndex: kLargeFileThresholdOptionsBytes
                                      .indexOf(cleaner.largeFileThresholdBytes)
                                      .clamp(
                                        0,
                                        kLargeFileThresholdOptionsBytes.length -
                                            1,
                                      ),
                                  onSegmentSelected: (idx) {
                                    cleaner.setLargeFileThreshold(
                                      kLargeFileThresholdOptionsBytes[idx],
                                    );
                                  },
                                  selectedTextStyle: _MacTypography.button(
                                    isDark,
                                  ).copyWith(fontSize: 11.5),
                                  unselectedTextStyle: _MacTypography.button(
                                    isDark,
                                    color: c.secondaryText,
                                  ).copyWith(fontSize: 11.5),
                                  segments: [
                                    for (final bytes
                                        in kLargeFileThresholdOptionsBytes)
                                      GlassSegment(
                                        label: '${bytes ~/ (1024 * 1024)} MB',
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (result != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: _MutedPill(
                                    label: '${result.largeFiles.length}',
                                    bgColor: result.largeFiles.isEmpty
                                        ? c.skipBg
                                        : c.aiBg,
                                    fgColor: result.largeFiles.isEmpty
                                        ? c.skipFg
                                        : c.aiFg,
                                  ),
                                ),
                              Icon(
                                CupertinoIcons.chevron_right,
                                size: 14,
                                color: c.tertiaryText,
                              ),
                            ],
                          ),
                          onTap: () => _openReviewSheet(
                            context,
                            _DesktopCleanKind.largeFiles,
                          ),
                        ),
                        _buildCategoryRow(
                          context: context,
                          isDark: isDark,
                          icon: CupertinoIcons.archivebox_fill,
                          badgeColor: const Color(0xFF30D158),
                          title: 'User Caches & Trash',
                          subtitle: result == null
                              ? '~/.local/share/Trash, thumbnails, pip & npm caches (unchecked by default)'
                              : result.cacheBuckets.isEmpty
                                  ? 'No Trash or user cache clutter found'
                                  : '${result.cacheItemCount} item(s) across ${result.cacheBuckets.length} bucket(s) · ${DesktopCleanerController.formatBytes(result.cacheReclaimableBytes)}',
                          trailingPill: result == null
                              ? null
                              : (
                                  label: '${result.cacheItemCount}',
                                  bg: result.cacheItemCount == 0
                                      ? c.skipBg
                                      : c.activeBg,
                                  fg: result.cacheItemCount == 0
                                      ? c.skipFg
                                      : c.activeFg,
                                ),
                          onTap: () => _openReviewSheet(
                            context,
                            _DesktopCleanKind.cachesAndTrash,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCategoryRow({
    required BuildContext context,
    required bool isDark,
    required IconData icon,
    required Color badgeColor,
    required String title,
    required String subtitle,
    ({String label, Color bg, Color fg})? trailingPill,
    required VoidCallback onTap,
  }) {
    final c = _MacColors(isDark);
    return GlassListTile(
      leading: _CleanIconBadge(icon: icon, color: badgeColor, isDark: isDark),
      title: Text(title, style: _MacTypography.body(isDark)),
      subtitle: Text(
        subtitle,
        style: _MacTypography.secondary(isDark).copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingPill != null) ...[
            _MutedPill(
              label: trailingPill.label,
              bgColor: trailingPill.bg,
              fgColor: trailingPill.fg,
            ),
            const SizedBox(width: 8),
          ],
          Icon(
            CupertinoIcons.chevron_right,
            size: 14,
            color: c.tertiaryText,
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  void _openReviewSheet(BuildContext context, _DesktopCleanKind kind) {
    final cleaner = controller.cleaner;
    if (cleaner.scanResult == null && !cleaner.isScanning) {
      GlassToast.show(
        context,
        message: 'Run Scan Storage first to inspect files.',
        type: GlassToastType.info,
      );
      return;
    }
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      quality: reduceTransparency ? GlassQuality.minimal : null,
      builder: (sheetCtx) => DefaultTextStyle(
        style: _MacTypography.base(isDark),
        child: _DesktopCleanReviewSheet(
          controller: controller,
          kind: kind,
          onClose: () {
            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
          },
        ),
      ),
    );
  }
}

class _CleanIconBadge extends StatelessWidget {
  const _CleanIconBadge({
    required this.icon,
    required this.color,
    required this.isDark,
  });

  final IconData icon;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.13),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, size: 17, color: color),
    );
  }
}

class _DesktopStorageOverviewCard extends StatelessWidget {
  const _DesktopStorageOverviewCard({
    required this.breakdown,
    required this.scanResult,
    required this.isScanning,
    required this.scanPhase,
    required this.filesScanned,
    required this.isDark,
    required this.reduceTransparency,
    required this.onScanTap,
    required this.onCancelTap,
  });

  final StorageBreakdown? breakdown;
  final CleanScanResult? scanResult;
  final bool isScanning;
  final String scanPhase;
  final int filesScanned;
  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onScanTap;
  final VoidCallback onCancelTap;

  static const Map<StorageMediaBucket, Color> _bucketColors = {
    StorageMediaBucket.videos: Color(0xFFFF375F),
    StorageMediaBucket.images: Color(0xFF0A84FF),
    StorageMediaBucket.audio: Color(0xFFBF5AF2),
    StorageMediaBucket.documents: Color(0xFF30D158),
    StorageMediaBucket.apks: Color(0xFFFF9F0A),
    StorageMediaBucket.archives: Color(0xFF64D2FF),
    StorageMediaBucket.other: Color(0xFF8E8E93),
  };

  static const Map<StorageMediaBucket, String> _bucketLabels = {
    StorageMediaBucket.videos: 'Videos',
    StorageMediaBucket.images: 'Images',
    StorageMediaBucket.audio: 'Audio',
    StorageMediaBucket.documents: 'Docs',
    StorageMediaBucket.apks: 'Installers',
    StorageMediaBucket.archives: 'Archives',
    StorageMediaBucket.other: 'Other',
  };

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
    final total = breakdown?.totalBytes ?? 0;
    final used = breakdown?.usedBytes ?? 0;
    final free = breakdown?.freeBytes ?? 0;
    final categoryBytes =
        breakdown?.categoryBytes ?? const <StorageMediaBucket, int>{};
    final mediaSum = categoryBytes.values.fold<int>(0, (s, v) => s + v);

    final headline = total > 0
        ? '${DesktopCleanerController.formatBytes(used)} of ${DesktopCleanerController.formatBytes(total)} Used · ${DesktopCleanerController.formatBytes(free)} Free'
        : 'Click Scan Storage to analyze disk capacity and clutter';

    final barDenominator = total > 0 ? total : (mediaSum > 0 ? mediaSum : 1);

    return _MacElevatedCard(
      isDark: isDark,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LINUX HOME STORAGE',
                      style: _MacTypography.microLabel(isDark),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      headline,
                      style: _MacTypography.title(isDark).copyWith(
                        fontSize: 16,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (scanResult != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Potential reclaimable: ${DesktopCleanerController.formatBytes(scanResult!.totalReclaimableBytes)}',
                        style: _MacTypography.secondary(isDark).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 14),
              if (isScanning)
                SizedBox(
                  height: 38,
                  child: GlassButton.custom(
                    onTap: onCancelTap,
                    useOwnLayer: !reduceTransparency,
                    surfaceStyle: c.floatingSurfaceStyle,
                    color: reduceTransparency ? c.solidButtonFill : null,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 11),
                    child: Text('Cancel', style: _MacTypography.button(isDark)),
                  ),
                )
              else
                SizedBox(
                  height: 38,
                  child: GlassButton.custom(
                    onTap: onScanTap,
                    useOwnLayer: !reduceTransparency,
                    surfaceStyle: c.floatingSurfaceStyle,
                    style: GlassButtonStyle.prominent,
                    tintColor: _kMacBlue,
                    color: reduceTransparency ? _kMacBlue : null,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 11),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          CupertinoIcons.sparkles,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Scan Storage',
                          style: _MacTypography.button(
                            isDark,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Multi-segment media storage bar
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Container(
              height: 12,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.07),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  if (mediaSum <= 0 && used <= 0) {
                    return const SizedBox.shrink();
                  }
                  if (mediaSum <= 0 && total > 0) {
                    final usedRatio = (used / total).clamp(0.02, 1.0);
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: width * usedRatio,
                        color: _kMacBlue,
                      ),
                    );
                  }
                  return Row(
                    children: [
                      for (final bucket in StorageMediaBucket.values)
                        if ((categoryBytes[bucket] ?? 0) > 0)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 280),
                            width: (width *
                                    ((categoryBytes[bucket] ?? 0) /
                                        barDenominator))
                                .clamp(2.0, width),
                            color: _bucketColors[bucket],
                          ),
                    ],
                  );
                },
              ),
            ),
          ),

          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final bucket in StorageMediaBucket.values)
                if ((categoryBytes[bucket] ?? 0) > 0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _bucketColors[bucket],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${_bucketLabels[bucket]} ${DesktopCleanerController.formatBytes(categoryBytes[bucket] ?? 0)}',
                        style: _MacTypography.secondary(isDark).copyWith(
                          fontSize: 11.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
            ],
          ),

          if (isScanning) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 4,
                child: LinearProgressIndicator(
                  backgroundColor: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.08),
                  valueColor: const AlwaysStoppedAnimation<Color>(_kMacBlue),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              filesScanned > 0
                  ? '$scanPhase ($filesScanned files inspected)'
                  : scanPhase,
              style: _MacTypography.secondary(isDark).copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DesktopCleanReviewSheet extends StatefulWidget {
  const _DesktopCleanReviewSheet({
    required this.controller,
    required this.kind,
    required this.onClose,
  });

  final OrdoController controller;
  final _DesktopCleanKind kind;
  final VoidCallback onClose;

  @override
  State<_DesktopCleanReviewSheet> createState() =>
      _DesktopCleanReviewSheetState();
}

class _DesktopCleanReviewSheetState extends State<_DesktopCleanReviewSheet> {
  final TextEditingController _searchController = TextEditingController();
  _DesktopCleanSortMode _sortMode = _DesktopCleanSortMode.largest;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _title => switch (widget.kind) {
        _DesktopCleanKind.junkAndEmpty => 'Junk, Temp & Empty Folders',
        _DesktopCleanKind.obsoleteInstallers => 'Obsolete Linux Installers',
        _DesktopCleanKind.duplicates => 'Duplicate Files (SHA-256)',
        _DesktopCleanKind.largeFiles => 'Large Files',
        _DesktopCleanKind.cachesAndTrash => 'User Caches & Trash',
      };

  List<CleanableItem> _itemsForKind(
    DesktopCleanerController cleaner,
    CleanScanResult result,
  ) {
    return switch (widget.kind) {
      _DesktopCleanKind.junkAndEmpty => cleaner.junkAndEmptyItems,
      _DesktopCleanKind.obsoleteInstallers => result.installerItems,
      _DesktopCleanKind.duplicates => cleaner.allDuplicateItems(),
      _DesktopCleanKind.largeFiles => result.largeFiles,
      _DesktopCleanKind.cachesAndTrash => cleaner.allCacheAndTrashItems(),
    };
  }

  List<CleanableItem> _filterAndSort(List<CleanableItem> raw) {
    final q = _searchQuery.trim().toLowerCase();
    final list = q.isEmpty
        ? List<CleanableItem>.from(raw)
        : raw
            .where(
              (item) =>
                  item.name.toLowerCase().contains(q) ||
                  item.path.toLowerCase().contains(q) ||
                  item.reason.toLowerCase().contains(q),
            )
            .toList();

    switch (_sortMode) {
      case _DesktopCleanSortMode.largest:
        list.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      case _DesktopCleanSortMode.newest:
        list.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
      case _DesktopCleanSortMode.name:
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    return list;
  }

  Future<void> _confirmAndDeleteSelected(
    BuildContext context,
    DesktopCleanerController cleaner,
    List<CleanableItem> selectedItems,
    int selectedBytes,
  ) async {
    if (selectedItems.isEmpty) return;
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);

    final confirmed = await GlassDialog.show<bool>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete ${selectedItems.length} Selected Item(s)?',
      message:
          'Permanently delete ${selectedItems.length} item(s) (${DesktopCleanerController.formatBytes(selectedBytes)})? Deleted files cannot be undone.',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        GlassDialogAction(
          label: 'Delete Permanently',
          isDestructive: true,
          isPrimary: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );

    if (confirmed != true || !context.mounted) return;

    final report = await showDesktopOperationHud<CleanExecutionReport?>(
      context: context,
      appController: widget.controller,
      activeTitle: 'Deleting...',
      initialTotal: selectedItems.length,
      accentColor: c.destructiveRed,
      task: (hud) => cleaner.deleteSelected(
        selectedItems,
        onProgress: (deletedSoFar, totalCount, fileName, reclaimedBytes) {
          hud.updateProgress(
            deletedSoFar,
            totalCount,
            title: fileName.isEmpty ? 'Deleting...' : 'Deleting $fileName',
          );
        },
      ),
      onResult: (rep, hud) {
        if (rep == null) {
          hud.markPartialError(
            title: 'Delete Failed',
            subtitle: cleaner.errorMessage ?? 'Clean operation failed.',
          );
        } else if (rep.failedCount > 0) {
          hud.markPartialError(
            title: 'Partially Cleaned',
            subtitle:
                'Deleted ${rep.deletedCount}, failed ${rep.failedCount} · Freed ${DesktopCleanerController.formatBytes(rep.reclaimedBytes)}',
          );
        } else {
          hud.markCompleted(
            title: 'Cleaned',
            subtitle:
                'Freed ${DesktopCleanerController.formatBytes(rep.reclaimedBytes)}',
          );
        }
      },
    );

    if (report != null && report.deletedCount > 0 && context.mounted) {
      if (_itemsForKind(cleaner, cleaner.scanResult ?? CleanScanResult(
        scannedAt: DateTime.now(),
        scanDuration: Duration.zero,
      )).isEmpty) {
        widget.onClose();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cleaner = widget.controller.cleaner;

    return ListenableBuilder(
      listenable: cleaner,
      builder: (context, _) {
        final isDark = widget.controller.isDarkMode;
        final reduceTransparency = widget.controller.reduceTransparency;
        final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
        final result = cleaner.scanResult;
        final allItems = result == null
            ? const <CleanableItem>[]
            : _itemsForKind(cleaner, result);
        final selectedItems = cleaner.selectedItemsFrom(allItems);
        final selectedBytes = cleaner.selectedBytesFor(allItems);

        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_title, style: _MacTypography.title(isDark)),
                          const SizedBox(height: 2),
                          Text(
                            '${allItems.length} item(s) · ${selectedItems.length} selected (${DesktopCleanerController.formatBytes(selectedBytes)})',
                            style: _MacTypography.secondary(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    _MacCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 1, color: c.hairlineDivider),

              // Filter & Sort Toolbar
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 10),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 240,
                      child: GlassTextField(
                        controller: _searchController,
                        placeholder: 'Filter items...',
                        prefixIcon: Icon(
                          CupertinoIcons.search,
                          size: 14,
                          color: c.iconMuted,
                        ),
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.inputFill,
                        textStyle: _MacTypography.body(isDark)
                            .copyWith(fontSize: 12.5),
                        placeholderStyle: _MacTypography.secondary(isDark),
                        onChanged: (v) => setState(() => _searchQuery = v),
                      ),
                    ),
                    if (widget.kind != _DesktopCleanKind.duplicates)
                      SizedBox(
                        width: 230,
                        child: GlassSegmentedControl(
                          useOwnLayer: false,
                          backgroundColor: c.inputFill,
                          indicatorColor:
                              isDark ? const Color(0xFF3A3A3C) : Colors.white,
                          selectedIndex: _sortMode.index,
                          onSegmentSelected: (idx) => setState(
                            () => _sortMode = _DesktopCleanSortMode.values[idx],
                          ),
                          selectedTextStyle: _MacTypography.button(isDark)
                              .copyWith(fontSize: 12),
                          unselectedTextStyle: _MacTypography.button(
                            isDark,
                            color: c.secondaryText,
                          ).copyWith(fontSize: 12),
                          segments: const [
                            GlassSegment(label: 'Largest'),
                            GlassSegment(label: 'Newest'),
                            GlassSegment(label: 'Name'),
                          ],
                        ),
                      ),
                    if (widget.kind == _DesktopCleanKind.duplicates)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SubtleTextLink(
                            label: cleaner.isKeepOldestSelectCopiesActive
                                ? 'Clear Copies'
                                : 'Keep Oldest, Select Copies',
                            isDark: isDark,
                            onTap: () => cleaner.applyKeepOldestSelectCopies(
                              !cleaner.isKeepOldestSelectCopiesActive,
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SubtleTextLink(
                            label: 'Select All',
                            isDark: isDark,
                            onTap: () => cleaner.selectAll(allItems),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text('·',
                                style: _MacTypography.secondary(isDark)),
                          ),
                          _SubtleTextLink(
                            label: 'Select None',
                            isDark: isDark,
                            onTap: () => cleaner.deselectAll(allItems),
                          ),
                        ],
                      ),
                  ],
                ),
              ),

              if (cleaner.lastNotice != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _MutedPill(
                      label: cleaner.lastNotice!,
                      bgColor: c.warningBg,
                      fgColor: c.warningFg,
                    ),
                  ),
                ),

              // Items body
              Flexible(
                child: allItems.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(36),
                        child: Text(
                          'Nothing found in this category.',
                          style: _MacTypography.secondary(isDark),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
                        child: switch (widget.kind) {
                          _DesktopCleanKind.duplicates =>
                            _buildDuplicatesList(cleaner, result!, isDark, c),
                          _DesktopCleanKind.cachesAndTrash =>
                            _buildBucketsList(cleaner, result!, isDark, c),
                          _ => _buildFlatList(
                              cleaner,
                              _filterAndSort(allItems),
                              isDark,
                              c,
                            ),
                        },
                      ),
              ),

              Divider(height: 1, thickness: 1, color: c.hairlineDivider),

              // Sticky bottom Delete bar
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selectedItems.isEmpty
                            ? 'Select items above to delete permanently.'
                            : 'Permanent deletion cannot be undone.',
                        style: _MacTypography.secondary(isDark),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 42,
                      child: GlassButton.custom(
                        onTap: () => _confirmAndDeleteSelected(
                          context,
                          cleaner,
                          selectedItems,
                          selectedBytes,
                        ),
                        enabled: selectedItems.isNotEmpty && !cleaner.isDeleting,
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: selectedItems.isNotEmpty
                            ? c.destructiveRed
                            : c.inputFill,
                        shape: const LiquidRoundedSuperellipse(borderRadius: 12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.trash,
                                size: 14,
                                color: selectedItems.isNotEmpty
                                    ? Colors.white
                                    : c.disabledText,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                selectedItems.isEmpty
                                    ? 'Delete Selected'
                                    : 'Delete Selected (${DesktopCleanerController.formatBytes(selectedBytes)})',
                                style: _MacTypography.button(
                                  isDark,
                                  color: selectedItems.isNotEmpty
                                      ? Colors.white
                                      : c.disabledText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFlatList(
    DesktopCleanerController cleaner,
    List<CleanableItem> items,
    bool isDark,
    _MacColors c,
  ) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text('No items match "$_searchQuery".',
              style: _MacTypography.secondary(isDark)),
        ),
      );
    }
    return _MacElevatedCard(
      isDark: isDark,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 48,
                color: c.hairlineDivider,
              ),
            _CleanItemRow(
              item: items[i],
              checked: cleaner.isSelected(items[i].path),
              isDark: isDark,
              onToggle: () => cleaner.toggleItemSelection(items[i].path),
              onReveal: () => cleaner.revealInFileManager(items[i].path),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDuplicatesList(
    DesktopCleanerController cleaner,
    CleanScanResult result,
    bool isDark,
    _MacColors c,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    final groups = result.duplicateGroups.where((g) {
      if (q.isEmpty) return true;
      return g.files.any(
        (f) =>
            f.name.toLowerCase().contains(q) ||
            f.path.toLowerCase().contains(q),
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              'CLUSTER ${gi + 1} · ${DesktopCleanerController.formatBytes(groups[gi].fileSizeBytes)} EACH · ${groups[gi].files.length} COPIES',
              style: _MacTypography.microLabel(isDark),
            ),
          ),
          _MacElevatedCard(
            isDark: isDark,
            child: Column(
              children: [
                for (var fi = 0; fi < groups[gi].files.length; fi++) ...[
                  if (fi > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 48,
                      color: c.hairlineDivider,
                    ),
                  _CleanItemRow(
                    item: groups[gi].files[fi],
                    checked: cleaner.isSelected(groups[gi].files[fi].path),
                    isDark: isDark,
                    badgeLabel: fi == 0 ? 'Oldest Copy' : null,
                    onToggle: () => cleaner.toggleDuplicateItem(
                      groups[gi],
                      groups[gi].files[fi],
                    ),
                    onReveal: () =>
                        cleaner.revealInFileManager(groups[gi].files[fi].path),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBucketsList(
    DesktopCleanerController cleaner,
    CleanScanResult result,
    bool isDark,
    _MacColors c,
  ) {
    final entries = result.cacheBuckets.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var bi = 0; bi < entries.length; bi++) ...[
          if (bi > 0) const SizedBox(height: 14),
          Builder(
            builder: (_) {
              final bucketName = entries[bi].key;
              final bucketItems = _filterAndSort(entries[bi].value);
              if (bucketItems.isEmpty) return const SizedBox.shrink();
              final bucketBytes = bucketItems.fold<int>(
                0,
                (s, e) => s + e.sizeBytes,
              );
              final fullySelected = cleaner.isBucketFullySelected(bucketName);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                    child: Row(
                      children: [
                        Text(
                          '${bucketName.toUpperCase()} (${bucketItems.length} · ${DesktopCleanerController.formatBytes(bucketBytes)})',
                          style: _MacTypography.microLabel(isDark),
                        ),
                        const Spacer(),
                        _SubtleTextLink(
                          label: fullySelected ? 'Deselect Bucket' : 'Select Bucket',
                          isDark: isDark,
                          onTap: () => cleaner.toggleCacheBucket(bucketName),
                        ),
                      ],
                    ),
                  ),
                  _MacElevatedCard(
                    isDark: isDark,
                    child: Column(
                      children: [
                        for (var i = 0; i < bucketItems.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              indent: 48,
                              color: c.hairlineDivider,
                            ),
                          _CleanItemRow(
                            item: bucketItems[i],
                            checked: cleaner.isSelected(bucketItems[i].path),
                            isDark: isDark,
                            onToggle: () => cleaner.toggleItemSelection(
                              bucketItems[i].path,
                            ),
                            onReveal: () => cleaner
                                .revealInFileManager(bucketItems[i].path),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _CleanItemRow extends StatefulWidget {
  const _CleanItemRow({
    required this.item,
    required this.checked,
    required this.isDark,
    required this.onToggle,
    required this.onReveal,
    this.badgeLabel,
  });

  final CleanableItem item;
  final bool checked;
  final bool isDark;
  final VoidCallback onToggle;
  final VoidCallback onReveal;
  final String? badgeLabel;

  @override
  State<_CleanItemRow> createState() => _CleanItemRowState();
}

class _CleanItemRowState extends State<_CleanItemRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(widget.isDark);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        color: _hovered ? c.rowHover : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            _MacCircleCheck(
              checked: widget.checked,
              disabled: false,
              isDark: widget.isDark,
              onTap: widget.onToggle,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: GestureDetector(
                onTap: widget.onToggle,
                behavior: HitTestBehavior.opaque,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.item.name,
                            overflow: TextOverflow.ellipsis,
                            style: _MacTypography.body(widget.isDark),
                          ),
                        ),
                        if (widget.badgeLabel != null) ...[
                          const SizedBox(width: 8),
                          _MutedPill(
                            label: widget.badgeLabel!,
                            bgColor: c.activeBg,
                            fgColor: c.activeFg,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.item.path,
                      overflow: TextOverflow.ellipsis,
                      style: _MacTypography.mono(
                        widget.isDark,
                        fontSize: 11.5,
                        color: c.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              widget.item.isDirectory
                  ? 'Empty folder'
                  : DesktopCleanerController.formatBytes(widget.item.sizeBytes),
              style: _MacTypography.secondary(widget.isDark).copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 10),
            _MacCircleIconButton(
              icon: CupertinoIcons.folder_open,
              isDark: widget.isDark,
              onPressed: widget.onReveal,
            ),
          ],
        ),
      ),
    );
  }
}
