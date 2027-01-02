part of 'ordo_mobile_app.dart';

enum _CleanReviewKind {
  junkAndEmpty,
  obsoleteApks,
  duplicates,
  largeFiles,
  whatsappMedia,
}

enum _CleanSortMode { largest, newest, name }

class _IosCleanTab extends StatelessWidget {
  const _IosCleanTab({
    super.key,
    required this.controller,
    required this.titleController,
    this.onOpenHistory,
    this.onOpenSettings,
  });

  final MobileController controller;
  final GlassLargeTitleController titleController;
  final VoidCallback? onOpenHistory;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final cleaner = controller.cleaner;
    final topPad = MediaQuery.paddingOf(context).top + 48.0;

    return ListenableBuilder(
      listenable: Listenable.merge([controller, cleaner]),
      builder: (context, _) {
        final isDark = controller.isDarkMode;
        final reduceTransparency = controller.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final result = cleaner.scanResult;
        final breakdown = cleaner.overviewBreakdown;

        return CustomScrollView(
          controller: titleController.scrollController,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: topPad)),
            GlassLargeTitle(
              text: 'Clean',
              controller: titleController,
              fontSize: 32,
              letterSpacing: -0.8,
              padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 10),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (controller.hasAllFilesAccess) ...[
                    _IosCircleIconButton(
                      icon: CupertinoIcons.arrow_clockwise,
                      isDark: isDark,
                      onPressed:
                          cleaner.isScanning ? () {} : cleaner.startScan,
                    ),
                    const SizedBox(width: 4),
                  ],
                  _HistoryHeaderButton(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: () => onOpenHistory?.call(),
                  ),
                  const SizedBox(width: 4),
                  _SettingsHeaderButton(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: () => onOpenSettings?.call(),
                  ),
                ],
              ),
            ),
            if (!controller.hasAllFilesAccess)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
                sliver: SliverToBoxAdapter(
                  child: _IosGroupedCard(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'All Files Access Needed',
                          style: _IosTypography.title(isDark),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Grant All Files Access so Ordo can detect duplicates, temporary clutter, and large files locally on your device.',
                          style: _IosTypography.secondary(isDark),
                        ),
                        const SizedBox(height: 16),
                        _IosPrimarySquircleButton(
                          label: controller.grantStorageAccessLabel,
                          height: 48,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            controller.showDisclosurePrompt();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    if (cleaner.errorMessage != null) ...[
                      _IosGroupedCard(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          cleaner.errorMessage!,
                          style: _IosTypography.secondary(isDark)
                              .copyWith(color: c.offlineFg),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // 1. Storage Overview Dashboard Card
                    RepaintBoundary(
                      child: _StorageOverviewCard(
                        breakdown: breakdown,
                        scanResult: result,
                        isScanning: cleaner.isScanning,
                        scanPhase: cleaner.scanPhase,
                        filesScanned: cleaner.filesScanned,
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        onScanTap: () {
                          HapticFeedback.selectionClick();
                          cleaner.startScan();
                        },
                        onCancelTap: () {
                          HapticFeedback.selectionClick();
                          cleaner.cancelScan();
                        },
                        onExploreFolderSpace: () {
                          HapticFeedback.selectionClick();
                          _openFolderSpaceAnalyzer(context);
                        },
                      ),
                    ),

                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 7),
                      child: Text(
                        'QUICK CLEANUP',
                        style: _IosTypography.microLabel(isDark),
                      ),
                    ),
                    RepaintBoundary(
                      child: GlassGroupedSection(
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.cardSurface,
                        margin: EdgeInsets.zero,
                        children: [
                          _buildCategoryTile(
                            context: context,
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            icon: CupertinoIcons.trash_fill,
                            badgeColor: const Color(0xFFFF9F0A),
                            title: 'Junk & Empty Folders',
                            subtitle: result == null
                                ? 'Temporary files, thumbnails & empty folders'
                                : '${CleanerController.pluralize(result.junkItems.length + result.emptyFolders.length, 'item')} · ${CleanerController.formatBytes(result.junkReclaimableBytes)}',
                            onTap: () => _openReviewSheet(
                              context,
                              _CleanReviewKind.junkAndEmpty,
                            ),
                          ),
                          _buildCategoryTile(
                            context: context,
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            icon: CupertinoIcons.arrow_up_doc_fill,
                            badgeColor: const Color(0xFFBF5AF2),
                            title: 'Large Files',
                            subtitle: result == null
                                ? 'Review large items over ${(cleaner.largeFileThresholdBytes / (1024 * 1024)).round()} MB (not marked disposable)'
                                : '${CleanerController.pluralize(result.largeFiles.length, 'file')} over ${(cleaner.largeFileThresholdBytes / (1024 * 1024)).round()} MB · Review before deleting',
                            onTap: () => _openReviewSheet(
                              context,
                              _CleanReviewKind.largeFiles,
                            ),
                          ),
                          _buildCategoryTile(
                            context: context,
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            icon: CupertinoIcons.doc_on_doc_fill,
                            badgeColor: const Color(0xFF0A84FF),
                            title: 'Duplicate Files',
                            subtitle: result == null
                                ? 'Exact copies wasting storage'
                                : '${CleanerController.pluralize(result.duplicateGroups.length, 'group')} · ${CleanerController.formatBytes(result.duplicateReclaimableBytes)} reclaimable',
                            onTap: () => _openReviewSheet(
                              context,
                              _CleanReviewKind.duplicates,
                            ),
                          ),
                          _buildCategoryTile(
                            context: context,
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            icon: CupertinoIcons.chat_bubble_2_fill,
                            badgeColor: const Color(0xFF32D74B),
                            title: 'App Media',
                            subtitle: () {
                              final appScan = result?.appMediaScan;
                              if (result == null) {
                                return 'WhatsApp, Instagram, Telegram & downloads';
                              }
                              if (appScan != null && appScan.apps.isNotEmpty) {
                                final names = appScan.apps
                                    .map((a) => a.displayName)
                                    .take(2)
                                    .join(', ');
                                final more = appScan.apps.length > 2
                                    ? ' +${appScan.apps.length - 2}'
                                    : '';
                                return '$names$more · ${CleanerController.pluralize(appScan.totalItemCount, 'file')} · ${CleanerController.formatBytes(appScan.totalBytes)}';
                              }
                              if (result.whatsappBuckets.isNotEmpty) {
                                return '${CleanerController.pluralize(result.whatsappItemCount, 'file')} · ${CleanerController.formatBytes(result.whatsappReclaimableBytes)}';
                              }
                              return 'No app media folders found';
                            }(),
                            onTap: () => _openAppMediaSheet(context),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 7),
                      child: Text(
                        'PHOTOS & MEDIA',
                        style: _IosTypography.microLabel(isDark),
                      ),
                    ),
                    RepaintBoundary(
                      child: GlassGroupedSection(
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.cardSurface,
                        margin: EdgeInsets.zero,
                        children: [
                          Builder(
                            builder: (_) {
                              final shotScan = cleaner.screenshotScan;
                              return GlassListTile(
                                leading: const _CategoryBadgeIcon(
                                  icon: CupertinoIcons.photo_on_rectangle,
                                  color: Color(0xFFFF375F),
                                ),
                                title: Text(
                                  'Screenshots',
                                  style: _IosTypography.body(isDark),
                                ),
                                subtitle: Text(
                                  shotScan == null
                                      ? 'Age-grouped screenshots with quick preview'
                                      : shotScan.items.isEmpty
                                          ? 'No screenshots found'
                                          : '${CleanerController.pluralize(shotScan.items.length, 'screenshot')} · ${CleanerController.formatBytes(shotScan.totalBytes)}',
                                  style: _IosTypography.secondary(isDark).copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (shotScan != null &&
                                        shotScan.olderThan30DaysCount > 0) ...[
                                      _MutedPill(
                                        label:
                                            '${CleanerController.formatCount(shotScan.olderThan30DaysCount)} older than 30d',
                                        bgColor: c.warningBg,
                                        fgColor: c.warningFg,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Icon(
                                      CupertinoIcons.chevron_right,
                                      size: 16,
                                      color: c.tertiaryText,
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _openScreenshotsSheet(context);
                                },
                              );
                            },
                          ),
                          Builder(
                            builder: (_) {
                              final pq = cleaner.photoQualityResult;
                              return GlassListTile(
                                leading: const _CategoryBadgeIcon(
                                  icon: CupertinoIcons.photo_fill_on_rectangle_fill,
                                  color: Color(0xFF5856D6),
                                ),
                                title: Text(
                                  'Similar & Blurry Photos',
                                  style: _IosTypography.body(isDark),
                                ),
                                subtitle: Text(
                                  pq == null
                                      ? 'Burst duplicates & blurry camera shots'
                                      : '${CleanerController.pluralize(pq.similarGroups.length, 'similar group')} · ${CleanerController.formatCount(pq.blurryPhotos.length)} blurry · ${CleanerController.formatBytes(pq.totalSimilarReclaimableBytes + pq.totalBlurryBytes)} reclaimable',
                                  style: _IosTypography.secondary(isDark).copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                trailing: Icon(
                                  CupertinoIcons.chevron_right,
                                  size: 16,
                                  color: c.tertiaryText,
                                ),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _openPhotoQualitySheet(context);
                                },
                              );
                            },
                          ),
                          GlassListTile(
                            leading: _CategoryBadgeIcon(
                              icon: CupertinoIcons.arrow_down_right_arrow_up_left,
                              color: c.accentBlue,
                            ),
                            title: Text(
                              'Compress Media',
                              style: _IosTypography.body(isDark),
                            ),
                            subtitle: Text(
                              'Shrink heavy photos & videos without deleting',
                              style: _IosTypography.secondary(isDark),
                            ),
                            trailing: Icon(
                              CupertinoIcons.chevron_right,
                              size: 16,
                              color: c.tertiaryText,
                            ),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _openMediaCompressorSheet(context);
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 7),
                      child: Text(
                        'FILES & INSTALLERS',
                        style: _IosTypography.microLabel(isDark),
                      ),
                    ),
                    RepaintBoundary(
                      child: GlassGroupedSection(
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.cardSurface,
                        margin: EdgeInsets.zero,
                        children: [
                          _buildCategoryTile(
                            context: context,
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            icon: CupertinoIcons.cube_box_fill,
                            badgeColor: const Color(0xFF30D158),
                            title: 'APK Installers',
                            subtitle: result == null
                                ? 'Downloaded .apk & .apks packages'
                                : '${CleanerController.pluralize(result.apkItems.length, 'installer')} · ${CleanerController.formatBytes(result.apkReclaimableBytes)}',
                            onTap: () => _openReviewSheet(
                              context,
                              _CleanReviewKind.obsoleteApks,
                            ),
                          ),
                          Builder(
                            builder: (_) {
                              final archScan = cleaner.redundantArchiveScan;
                              return GlassListTile(
                                leading: const _CategoryBadgeIcon(
                                  icon: CupertinoIcons.archivebox_fill,
                                  color: Color(0xFF64D2FF),
                                ),
                                title: Text(
                                  'Extracted Archives',
                                  style: _IosTypography.body(isDark),
                                ),
                                subtitle: Text(
                                  archScan == null
                                      ? 'ZIP & archive files already extracted'
                                      : archScan.items.isEmpty
                                          ? 'No extracted archives found'
                                          : '${CleanerController.pluralize(archScan.items.length, 'extracted archive')} · ${CleanerController.formatBytes(archScan.totalReclaimableBytes)} reclaimable',
                                  style: _IosTypography.secondary(isDark).copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                trailing: Icon(
                                  CupertinoIcons.chevron_right,
                                  size: 16,
                                  color: c.tertiaryText,
                                ),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _openRedundantArchivesSheet(context);
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 7),
                      child: Text(
                        'SYSTEM UTILITIES',
                        style: _IosTypography.microLabel(isDark),
                      ),
                    ),

                    // 3. System App Cache Utility Card
                    GlassGroupedSection(
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.cardSurface,
                      margin: EdgeInsets.zero,
                      children: [
                        GlassListTile(
                          leading: _CategoryBadgeIcon(
                            icon: CupertinoIcons.device_phone_portrait,
                            color: const Color(0xFF5E5CE6),
                          ),
                          title: Text(
                            'App Cache Settings',
                            style: _IosTypography.body(isDark),
                          ),
                          subtitle: Text(
                            'Open Android Storage settings to clear individual app caches safely',
                            style: _IosTypography.secondary(isDark),
                          ),
                          trailing: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              cleaner.openSystemStorageSettings();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: ShapeDecoration(
                                color: c.accentBlue.withValues(alpha: 0.14),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                'Open',
                                style: _IosTypography.button(
                                  isDark,
                                  fontSize: 13,
                                  color: c.accentBlue,
                                ),
                              ),
                            ),
                          ),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            cleaner.openSystemStorageSettings();
                          },
                        ),
                      ],
                    ),
                  ]),
                ),
              ),
          ],
        );
      },
    );
  }

  GlassListTile _buildCategoryTile({
    required BuildContext context,
    required bool isDark,
    required bool reduceTransparency,
    required IconData icon,
    required Color badgeColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return GlassListTile(
      leading: _CategoryBadgeIcon(icon: icon, color: badgeColor),
      title: Text(title, style: _IosTypography.body(isDark)),
      subtitle: Text(subtitle, style: _IosTypography.secondary(isDark)),
      trailing: Icon(
        CupertinoIcons.chevron_right,
        size: 16,
        color: c.tertiaryText,
      ),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }

  void _openReviewSheet(BuildContext context, _CleanReviewKind kind) {
    final cleaner = controller.cleaner;
    final isDark = controller.isDarkMode;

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
          child: _CleanCategoryReviewSheet(
            controller: controller,
            cleaner: cleaner,
            kind: kind,
          ),
        ),
      ),
    );
  }

  void _openScreenshotsSheet(BuildContext context) {
    final cleaner = controller.cleaner;
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      quality: reduceTransparency ? GlassQuality.minimal : null,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: _ScreenshotCleanerSheet(
            controller: controller,
            cleaner: cleaner,
          ),
        ),
      ),
    );
  }

  void _openAppMediaSheet(BuildContext context) {
    final cleaner = controller.cleaner;
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      quality: reduceTransparency ? GlassQuality.minimal : null,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: _AppMediaCleanerSheet(
            controller: controller,
            cleaner: cleaner,
          ),
        ),
      ),
    );
  }

  void _openRedundantArchivesSheet(BuildContext context) {
    final cleaner = controller.cleaner;
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      quality: reduceTransparency ? GlassQuality.minimal : null,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: _RedundantArchiveSheet(
            controller: controller,
            cleaner: cleaner,
          ),
        ),
      ),
    );
  }

  void _openPhotoQualitySheet(BuildContext context) {
    final cleaner = controller.cleaner;
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      quality: reduceTransparency ? GlassQuality.minimal : null,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: _PhotoQualitySheet(
            controller: controller,
            cleaner: cleaner,
          ),
        ),
      ),
    );
  }

  void _openMediaCompressorSheet(BuildContext context) {
    final cleaner = controller.cleaner;
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      quality: reduceTransparency ? GlassQuality.minimal : null,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: _MediaCompressorSheet(
            controller: controller,
            cleaner: cleaner,
          ),
        ),
      ),
    );
  }

  void _openFolderSpaceAnalyzer(BuildContext context) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => _FolderSpaceAnalyzerPage(
          controller: controller,
          cleaner: controller.cleaner,
        ),
      ),
    );
  }
}

class _CategoryBadgeIcon extends StatelessWidget {
  const _CategoryBadgeIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: ShapeDecoration(
        color: color,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      child: Icon(icon, size: 17, color: Colors.white),
    );
  }
}

class _StorageOverviewCard extends StatelessWidget {
  const _StorageOverviewCard({
    required this.breakdown,
    required this.scanResult,
    required this.isScanning,
    required this.scanPhase,
    required this.filesScanned,
    required this.isDark,
    required this.reduceTransparency,
    required this.onScanTap,
    required this.onCancelTap,
    required this.onExploreFolderSpace,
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
  final VoidCallback onExploreFolderSpace;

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
    StorageMediaBucket.apks: 'APKs',
    StorageMediaBucket.archives: 'Archives',
    StorageMediaBucket.other: 'System / Other',
  };

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final total = breakdown?.totalBytes ?? 0;
    final used = breakdown?.usedBytes ?? 0;
    final free = breakdown?.freeBytes ?? 0;
    final categories =
        breakdown?.categoryBytes ?? const <StorageMediaBucket, int>{};
    final scannedMediaSum = categories.values.fold<int>(0, (s, v) => s + v);
    final uncategorizedUsed =
        (used - scannedMediaSum).clamp(0, used > 0 ? used : 0);

    return _IosGroupedCard(
      isDark: isDark,
      reduceTransparency: reduceTransparency,
      padding: const EdgeInsets.all(18),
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
                      total > 0
                          ? '${CleanerController.formatBytes(used)} of ${CleanerController.formatBytes(total)} Used'
                          : 'Device Storage',
                      style: _IosTypography.title(isDark),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      total > 0
                          ? '${CleanerController.formatBytes(free)} Available'
                          : 'Run a storage scan to inspect usage',
                      style: _IosTypography.secondary(isDark),
                    ),
                  ],
                ),
              ),
              if (scanResult != null) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _MutedPill(
                      label:
                          '${CleanerController.formatBytes(scanResult!.totalReclaimableBytes)} verified',
                      bgColor: c.activeBg,
                      fgColor: c.activeFg,
                    ),
                    if (scanResult!.largeFiles.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${CleanerController.formatBytes(scanResult!.largeFiles.fold<int>(0, (s, e) => s + e.sizeBytes))} review candidates',
                        style: _IosTypography.secondary(isDark)
                            .copyWith(fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          // Multi-segment iOS Storage Bar
          LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth;
              final denom = total > 0 ? total : (used > 0 ? used : 1);
              final segments = <({Color color, double width})>[];

              if (scannedMediaSum > 0) {
                for (final bucket in StorageMediaBucket.values) {
                  final bytes = categories[bucket] ?? 0;
                  if (bytes <= 0) continue;
                  final w = (bytes / denom) * maxW;
                  if (w >= 2.0) {
                    segments.add((color: _bucketColors[bucket]!, width: w));
                  }
                }
                if (uncategorizedUsed > 0) {
                  final w = (uncategorizedUsed / denom) * maxW;
                  if (w >= 2.0) {
                    segments.add((
                      color: isDark
                          ? const Color(0xFF48484A)
                          : const Color(0xFFC7C7CC),
                      width: w,
                    ));
                  }
                }
              } else if (used > 0) {
                segments.add((
                  color: c.accentBlue,
                  width: ((used / denom) * maxW).clamp(4.0, maxW),
                ));
              }

              return ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: 12,
                  color: c.hairlineDivider,
                  child: Row(
                    children: [
                      for (final seg in segments)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOutCubic,
                          width: seg.width,
                          height: 12,
                          color: seg.color,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 12),
          if (scannedMediaSum > 0)
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final bucket in StorageMediaBucket.values)
                  if ((categories[bucket] ?? 0) > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _bucketColors[bucket],
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${_bucketLabels[bucket]} · ${CleanerController.formatBytes(categories[bucket]!)}',
                          style: _IosTypography.secondary(isDark)
                              .copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
              ],
            )
          else
            Text(
              'Media category breakdown appears after scanning.',
              style: _IosTypography.secondary(isDark).copyWith(fontSize: 12),
            ),

          const SizedBox(height: 14),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onExploreFolderSpace,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: ShapeDecoration(
                color: c.inputFill,
                shape: ContinuousRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  _CategoryBadgeIcon(
                    icon: CupertinoIcons.chart_pie_fill,
                    color: c.accentBlue,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Storage Breakdown',
                          style: _IosTypography.body(isDark),
                        ),
                        Text(
                          'Inspect what\'s using storage & 7-day heavy files',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _IosTypography.secondary(isDark)
                              .copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 16,
                    color: c.tertiaryText,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),
          if (isScanning)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: ShapeDecoration(
                color: c.inputFill,
                shape: ContinuousRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  const CupertinoActivityIndicator(radius: 10),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          scanPhase.isEmpty ? 'Scanning storage...' : scanPhase,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _IosTypography.body(isDark)
                              .copyWith(fontSize: 13),
                        ),
                        Text(
                          '$filesScanned items inspected',
                          style: _IosTypography.secondary(isDark)
                              .copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: onCancelTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: ShapeDecoration(
                        color: c.offlineBg,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        'Cancel',
                        style: _IosTypography.button(
                          isDark,
                          fontSize: 12.5,
                          color: c.offlineFg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            _IosPrimarySquircleButton(
              label: 'Scan Storage',
              icon: CupertinoIcons.search,
              height: 50,
              isDark: isDark,
              reduceTransparency: reduceTransparency,
              insideSolidCard: true,
              onTap: onScanTap,
            ),
        ],
      ),
    );
  }
}

class _CleanCategoryReviewSheet extends StatefulWidget {
  const _CleanCategoryReviewSheet({
    required this.controller,
    required this.cleaner,
    required this.kind,
  });

  final MobileController controller;
  final CleanerController cleaner;
  final _CleanReviewKind kind;

  @override
  State<_CleanCategoryReviewSheet> createState() =>
      _CleanCategoryReviewSheetState();
}

class _CleanCategoryReviewSheetState extends State<_CleanCategoryReviewSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  _CleanSortMode _sortMode = _CleanSortMode.largest;
  bool _gridMode = false;
  final Set<String> _expandedBuckets = {
    WhatsAppMediaScanner.sentVideosBucket,
    WhatsAppMediaScanner.receivedVideosBucket,
  };

  static bool _isVisualMedia(String path) =>
      AppMediaScanner.isImagePath(path) || AppMediaScanner.isVideoPath(path);

  void _openItemDetails(CleanableItem item, String categoryLabel) {
    _showFileDetailsSheet(
      context: context,
      controller: widget.controller,
      operation: MoveOperation(
        sourcePath: item.path,
        destinationPath: item.path,
        category: categoryLabel,
        action: OperationAction.skip,
        reason: item.reason,
        usedAi: false,
      ),
      targetDirectory: p.dirname(item.path),
      onDeleted: () => unawaited(
        widget.cleaner.recordExternalDeletedPaths({item.path}),
      ),
    );
  }

  void _openItemPreview(List<CleanableItem> pool, CleanableItem item) {
    final mediaPool =
        pool.where((e) => _isVisualMedia(e.path)).toList(growable: false);
    if (mediaPool.isEmpty) return;
    final idx = mediaPool.indexWhere((e) => e.path == item.path);
    showUnifiedMediaPreviewLightbox(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: mediaPool,
      initialIndex: idx < 0 ? 0 : idx,
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _title => switch (widget.kind) {
        _CleanReviewKind.junkAndEmpty => 'Junk & Empty Folders',
        _CleanReviewKind.obsoleteApks => 'APK Installers',
        _CleanReviewKind.duplicates => 'Duplicate Files',
        _CleanReviewKind.largeFiles => 'Large Files',
        _CleanReviewKind.whatsappMedia => 'WhatsApp Media',
      };

  List<CleanableItem> _itemsForKind(CleanScanResult? result) {
    if (result == null) return const [];
    return switch (widget.kind) {
      _CleanReviewKind.junkAndEmpty => [
          ...result.junkItems,
          ...result.emptyFolders,
        ],
      _CleanReviewKind.obsoleteApks => result.apkItems,
      _CleanReviewKind.duplicates => [
          for (final g in result.duplicateGroups) ...g.files,
        ],
      _CleanReviewKind.largeFiles => result.largeFiles,
      _CleanReviewKind.whatsappMedia => [
          for (final list in result.whatsappBuckets.values) ...list,
        ],
    };
  }

  List<CleanableItem> _applySearchAndSort(List<CleanableItem> input) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<CleanableItem>.from(input)
        : input
            .where(
              (item) =>
                  item.name.toLowerCase().contains(q) ||
                  item.path.toLowerCase().contains(q) ||
                  item.reason.toLowerCase().contains(q),
            )
            .toList();

    switch (_sortMode) {
      case _CleanSortMode.largest:
        filtered.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      case _CleanSortMode.newest:
        filtered.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
      case _CleanSortMode.name:
        filtered.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    }
    return filtered;
  }

  Future<void> _confirmAndDelete(List<CleanableItem> selectedItems) async {
    if (selectedItems.isEmpty || widget.cleaner.isDeleting) return;
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final totalBytes = selectedItems.fold<int>(0, (s, e) => s + e.sizeBytes);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete ${CleanerController.pluralize(selectedItems.length, 'Selected Item')}?',
      message:
          'Permanently delete ${CleanerController.pluralize(selectedItems.length, 'item')} (${CleanerController.formatBytes(totalBytes)}) from storage? Deleted files cannot be undone.',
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
            final report =
                await showIosOperationHud<CleanExecutionReport?>(
              context: context,
              appController: widget.controller,
              activeTitle: 'Deleting...',
              initialTotal: selectedItems.length,
              accentColor: c.destructiveRed,
              task: (hud) => widget.cleaner.deleteSelected(
                selectedItems,
                onProgress: (deletedSoFar, totalCount, _, _) {
                  hud.updateProgress(deletedSoFar, totalCount);
                },
              ),
              onResult: (report, hud) {
                if (report == null) {
                  hud.markPartialError(
                    title: 'Cleanup Failed',
                    subtitle: 'Could not delete selected items',
                  );
                  return;
                }
                final freedLabel =
                    CleanerController.formatBytes(report.reclaimedBytes);
                if (report.failedCount == 0) {
                  hud.markCompleted(
                    title: 'Cleaned',
                    subtitle: report.reclaimedBytes > 0
                        ? 'Freed $freedLabel'
                        : 'Deleted ${CleanerController.pluralize(report.deletedCount, 'item')}',
                  );
                } else {
                  hud.markPartialError(
                    title: 'Partially Cleaned',
                    subtitle:
                        'Freed $freedLabel · ${report.failedCount} skipped',
                  );
                }
              },
            );
            if (!mounted || report == null) return;
            if (report.failedCount == 0) {
              Navigator.of(context).pop();
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListenableBuilder(
        listenable: widget.cleaner,
        builder: (context, _) {
          final result = widget.cleaner.scanResult;
          final allKindItems = _itemsForKind(result);
          final selectedItems = widget.cleaner.selectedItemsFrom(allKindItems);
          final selectedBytes =
              selectedItems.fold<int>(0, (s, e) => s + e.sizeBytes);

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
                          Text(_title, style: _IosTypography.title(isDark)),
                          const SizedBox(height: 2),
                          Text(
                            result == null
                                ? 'Run Scan Storage first'
                                : '${CleanerController.pluralize(allKindItems.length, 'item')} · ${CleanerController.formatBytes(allKindItems.fold<int>(0, (s, e) => s + e.sizeBytes))}',
                            style: _IosTypography.secondary(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.kind == _CleanReviewKind.largeFiles &&
                        allKindItems.any((e) => _isVisualMedia(e.path))) ...[
                      _IosCircleIconButton(
                        icon: _gridMode
                            ? CupertinoIcons.list_bullet
                            : CupertinoIcons.square_grid_2x2_fill,
                        isDark: isDark,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setState(() => _gridMode = !_gridMode);
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    _IosCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (result == null)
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
                  // Large file threshold selector inside sheet
                  if (widget.kind == _CleanReviewKind.largeFiles) ...[
                    GlassSegmentedControl(
                      useOwnLayer: !reduceTransparency,
                      quality:
                          reduceTransparency ? GlassQuality.minimal : null,
                      backgroundColor: reduceTransparency
                          ? (isDark
                              ? const Color(0xFF1C1C1E)
                              : const Color(0xFFE5E5EA))
                          : null,
                      selectedTextStyle: _IosTypography.button(isDark),
                      unselectedTextStyle: _IosTypography.button(
                        isDark,
                        color: c.secondaryText,
                      ),
                      segments: const [
                        GlassSegment(label: '25 MB'),
                        GlassSegment(label: '50 MB'),
                        GlassSegment(label: '100 MB'),
                        GlassSegment(label: '250 MB'),
                      ],
                      selectedIndex: kLargeFileThresholdOptionsBytes
                          .indexOf(widget.cleaner.largeFileThresholdBytes)
                          .clamp(0, 3),
                      onSegmentSelected: (idx) {
                        HapticFeedback.selectionClick();
                        widget.cleaner.setLargeFileThreshold(
                          kLargeFileThresholdOptionsBytes[idx],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                  ],

                  // Duplicate controls: "Keep Oldest, Select Copies" + safety lock
                  if (widget.kind == _CleanReviewKind.duplicates &&
                      result.duplicateGroups.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: ShapeDecoration(
                        color: c.inputFill,
                        shape: ContinuousRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Keep Oldest, Select Copies',
                                  style: _IosTypography.body(isDark)
                                      .copyWith(fontSize: 13.5),
                                ),
                              ),
                              GlassSwitch(
                                value: widget.cleaner
                                    .isKeepOldestSelectCopiesActive,
                                onChanged: (v) {
                                  HapticFeedback.selectionClick();
                                  widget.cleaner
                                      .applyKeepOldestSelectCopies(v);
                                },
                              ),
                            ],
                          ),
                          Divider(height: 12, color: c.hairlineDivider),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Protect at least 1 copy per group',
                                  style: _IosTypography.secondary(isDark)
                                      .copyWith(fontSize: 12),
                                ),
                              ),
                              GlassSwitch(
                                value: widget.cleaner.protectOldestDuplicate,
                                onChanged: (v) {
                                  HapticFeedback.selectionClick();
                                  widget.cleaner
                                      .setProtectOldestDuplicate(v);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (widget.cleaner.lastNotice != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        widget.cleaner.lastNotice!,
                        style: _IosTypography.secondary(isDark)
                            .copyWith(color: c.warningFg, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],

                  // Search & Sort Controls (when non-empty)
                  if (allKindItems.isNotEmpty) ...[
                    Row(
                      children: [
                        Expanded(
                          child: GlassTextField(
                            controller: _searchCtrl,
                            placeholder: 'Filter by name or path',
                            surfaceStyle: GlassSurfaceStyle.solid,
                            color: c.inputFill,
                            textStyle: _IosTypography.body(isDark)
                                .copyWith(fontSize: 13),
                            placeholderStyle: _IosTypography.secondary(isDark),
                            onChanged: (v) => setState(() => _query = v),
                          ),
                        ),
                        if (widget.kind != _CleanReviewKind.duplicates &&
                            widget.kind != _CleanReviewKind.whatsappMedia) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _sortMode = _CleanSortMode.values[
                                    (_sortMode.index + 1) %
                                        _CleanSortMode.values.length];
                              });
                            },
                            child: Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: ShapeDecoration(
                                color: c.inputFill,
                                shape: ContinuousRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  switch (_sortMode) {
                                    _CleanSortMode.largest => 'Size',
                                    _CleanSortMode.newest => 'Date',
                                    _CleanSortMode.name => 'Name',
                                  },
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 12.5,
                                    color: c.accentBlue,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (widget.kind != _CleanReviewKind.duplicates)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${selectedItems.length} of ${allKindItems.length} selected',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _IosTypography.secondary(isDark),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.cleaner.selectAll(allKindItems);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Text(
                                'Select All',
                                style: _IosTypography.button(
                                  isDark,
                                  fontSize: 13,
                                  color: c.accentBlue,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.cleaner.deselectAll(allKindItems);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Text(
                                'None',
                                style: _IosTypography.button(
                                  isDark,
                                  fontSize: 13,
                                  color: c.secondaryText,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 6),
                  ],

                  // Scrollable body
                  Flexible(
                    child: _buildSheetBody(context, result, allKindItems, isDark, c),
                  ),

                  const SizedBox(height: 12),
                  _IosPrimarySquircleButton(
                    label: selectedItems.isEmpty
                        ? 'Select Items to Delete'
                        : 'Delete Selected (${CleanerController.formatBytes(selectedBytes)})',
                    icon: CupertinoIcons.trash_fill,
                    height: 50,
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    insideSolidCard: true,
                    enabled:
                        selectedItems.isNotEmpty && !widget.cleaner.isDeleting,
                    backgroundColor: c.destructiveRed,
                    onTap: () => _confirmAndDelete(selectedItems),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSheetBody(
    BuildContext context,
    CleanScanResult result,
    List<CleanableItem> allKindItems,
    bool isDark,
    _IosColors c,
  ) {
    if (allKindItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Text(
            widget.kind == _CleanReviewKind.whatsappMedia
                ? 'WhatsApp media folder not found on this device.'
                : 'Nothing found in this category.',
            textAlign: TextAlign.center,
            style: _IosTypography.secondary(isDark),
          ),
        ),
      );
    }

    if (widget.kind == _CleanReviewKind.duplicates) {
      final q = _query.trim().toLowerCase();
      final groups = q.isEmpty
          ? result.duplicateGroups
          : result.duplicateGroups
              .where(
                (g) => g.files.any(
                  (f) =>
                      f.name.toLowerCase().contains(q) ||
                      f.path.toLowerCase().contains(q),
                ),
              )
              .toList(growable: false);

      return ListView.separated(
        physics: const BouncingScrollPhysics(),
        shrinkWrap: true,
        itemCount: groups.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final group = groups[idx];
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: ShapeDecoration(
              color: c.inputFill,
              shape: ContinuousRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${group.files.length} copies · ${CleanerController.formatBytes(group.fileSizeBytes)} each',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _IosTypography.body(isDark)
                            .copyWith(fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      group.sha256.substring(0, 8),
                      style: _IosTypography.mono(isDark, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (var i = 0; i < group.files.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.hairlineDivider),
                  _CleanSelectableFileRow(
                    item: group.files[i],
                    selected: widget.cleaner.isSelected(group.files[i].path),
                    isDark: isDark,
                    cleaner: widget.cleaner,
                    controller: widget.controller,
                    reduceTransparency: widget.controller.reduceTransparency,
                    tagLabel:
                        i == 0 && !widget.cleaner.isSelected(group.files[i].path)
                            ? 'Keep Oldest'
                            : null,
                    tagBg: c.activeBg,
                    tagFg: c.activeFg,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.cleaner.toggleDuplicateItem(group, group.files[i]);
                    },
                    onPreview: _isVisualMedia(group.files[i].path)
                        ? () => _openItemPreview(group.files, group.files[i])
                        : null,
                    onOpenWith: () => triggerOpenFileWith(
                      context: context,
                      cleaner: widget.cleaner,
                      path: group.files[i].path,
                    ),
                    onCompress: _isVisualMedia(group.files[i].path)
                        ? () => showCompressionOptionsSheet(
                              context: context,
                              controller: widget.controller,
                              cleaner: widget.cleaner,
                              items: [group.files[i]],
                            )
                        : null,
                    onDetails: () =>
                        _openItemDetails(group.files[i], 'Duplicate'),
                    onDelete: () => confirmAndDeleteSingleCleanableItem(
                      context: context,
                      controller: widget.controller,
                      cleaner: widget.cleaner,
                      item: group.files[i],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      );
    }

    if (widget.kind == _CleanReviewKind.whatsappMedia) {
      final q = _query.trim().toLowerCase();
      final bucketEntries = result.whatsappBuckets.entries.toList(growable: false);
      return ListView.separated(
        physics: const BouncingScrollPhysics(),
        shrinkWrap: true,
        itemCount: bucketEntries.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final bucketName = bucketEntries[idx].key;
          final rawItems = bucketEntries[idx].value;
          final items = q.isEmpty
              ? rawItems
              : rawItems
                  .where(
                    (f) =>
                        f.name.toLowerCase().contains(q) ||
                        f.path.toLowerCase().contains(q),
                  )
                  .toList(growable: false);
          if (items.isEmpty) return const SizedBox.shrink();

          final bucketBytes = items.fold<int>(0, (s, e) => s + e.sizeBytes);
          final expanded = _expandedBuckets.contains(bucketName) || q.isNotEmpty;
          final fullySelected = widget.cleaner.isBucketFullySelected(bucketName);

          return Container(
            padding: const EdgeInsets.all(12),
            decoration: ShapeDecoration(
              color: c.inputFill,
              shape: ContinuousRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      if (expanded) {
                        _expandedBuckets.remove(bucketName);
                      } else {
                        _expandedBuckets.add(bucketName);
                      }
                    });
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.cleaner.toggleWhatsAppBucket(bucketName);
                          },
                          child: _CleanCircleCheck(
                            selected: fullySelected,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(bucketName, style: _IosTypography.body(isDark)),
                              Text(
                                '${CleanerController.pluralize(items.length, 'file')} · ${CleanerController.formatBytes(bucketBytes)}',
                                style: _IosTypography.secondary(isDark).copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          expanded
                              ? CupertinoIcons.chevron_up
                              : CupertinoIcons.chevron_down,
                          size: 16,
                          color: c.tertiaryText,
                        ),
                      ],
                    ),
                  ),
                ),
                if (expanded) ...[
                  const SizedBox(height: 6),
                  for (var i = 0; i < items.length; i++) ...[
                    Divider(height: 1, color: c.hairlineDivider),
                    _CleanSelectableFileRow(
                      item: items[i],
                      selected: widget.cleaner.isSelected(items[i].path),
                      isDark: isDark,
                      cleaner: widget.cleaner,
                      controller: widget.controller,
                      reduceTransparency: widget.controller.reduceTransparency,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.cleaner.toggleItemSelection(items[i].path);
                      },
                      onPreview: _isVisualMedia(items[i].path)
                          ? () => _openItemPreview(items, items[i])
                          : null,
                      onOpenWith: () => triggerOpenFileWith(
                        context: context,
                        cleaner: widget.cleaner,
                        path: items[i].path,
                      ),
                      onDetails: () => _openItemDetails(items[i], bucketName),
                      onDelete: () => confirmAndDeleteSingleCleanableItem(
                        context: context,
                        controller: widget.controller,
                        cleaner: widget.cleaner,
                        item: items[i],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      );
    }

    final filtered = _applySearchAndSort(allKindItems);
    if (widget.kind == _CleanReviewKind.largeFiles && _gridMode) {
      final mediaItems =
          filtered.where((e) => _isVisualMedia(e.path)).toList(growable: false);
      final otherItems =
          filtered.where((e) => !_isVisualMedia(e.path)).toList(growable: false);
      return CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          if (mediaItems.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _ScreenshotSectionHeader(
                title: 'Photos & Videos',
                count: mediaItems.length,
                totalBytes: mediaItems.fold<int>(0, (s, e) => s + e.sizeBytes),
                allSelected: mediaItems.every(
                  (e) => widget.cleaner.isSelected(e.path),
                ),
                isDark: isDark,
                onToggleSection: () {
                  HapticFeedback.selectionClick();
                  if (mediaItems.every(
                    (e) => widget.cleaner.isSelected(e.path),
                  )) {
                    widget.cleaner.deselectAll(mediaItems);
                  } else {
                    widget.cleaner.selectAll(mediaItems);
                  }
                },
              ),
            ),
            _UnifiedMediaGridSliver(
              items: mediaItems,
              cleaner: widget.cleaner,
              isDark: isDark,
              isSelected: (path) => widget.cleaner.isSelected(path),
              onToggleSelect: (item) =>
                  widget.cleaner.toggleItemSelection(item.path),
              onOpenPreview: (idx) => showUnifiedMediaPreviewLightbox(
                context: context,
                controller: widget.controller,
                cleaner: widget.cleaner,
                items: mediaItems,
                initialIndex: idx,
              ),
            ),
          ],
          if (otherItems.isNotEmpty) ...[
            SliverPadding(
              padding: EdgeInsets.only(top: mediaItems.isNotEmpty ? 14 : 0),
              sliver: SliverToBoxAdapter(
                child: _ScreenshotSectionHeader(
                  title: 'Other Large Files',
                  count: otherItems.length,
                  totalBytes:
                      otherItems.fold<int>(0, (s, e) => s + e.sizeBytes),
                  allSelected: otherItems.every(
                    (e) => widget.cleaner.isSelected(e.path),
                  ),
                  isDark: isDark,
                  onToggleSection: () {
                    HapticFeedback.selectionClick();
                    if (otherItems.every(
                      (e) => widget.cleaner.isSelected(e.path),
                    )) {
                      widget.cleaner.deselectAll(otherItems);
                    } else {
                      widget.cleaner.selectAll(otherItems);
                    }
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  for (final item in otherItems)
                    _CleanSelectableFileRow(
                      item: item,
                      selected: widget.cleaner.isSelected(item.path),
                      isDark: isDark,
                      cleaner: widget.cleaner,
                      controller: widget.controller,
                      reduceTransparency: widget.controller.reduceTransparency,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.cleaner.toggleItemSelection(item.path);
                      },
                      onOpenWith: () => triggerOpenFileWith(
                        context: context,
                        cleaner: widget.cleaner,
                        path: item.path,
                      ),
                      onDetails: () => _openItemDetails(item, _title),
                      onDelete: () => confirmAndDeleteSingleCleanableItem(
                        context: context,
                        controller: widget.controller,
                        cleaner: widget.cleaner,
                        item: item,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      shrinkWrap: true,
      itemExtent: 68,
      itemCount: filtered.length,
      itemBuilder: (_, idx) {
        final item = filtered[idx];
        return RepaintBoundary(
          child: Column(
            children: [
              if (idx > 0) Divider(height: 1, color: c.hairlineDivider),
              Expanded(
                child: _CleanSelectableFileRow(
                  item: item,
                  selected: widget.cleaner.isSelected(item.path),
                  isDark: isDark,
                  cleaner: widget.cleaner,
                  controller: widget.controller,
                  reduceTransparency: widget.controller.reduceTransparency,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.cleaner.toggleItemSelection(item.path);
                  },
                  onPreview: _isVisualMedia(item.path)
                      ? () => _openItemPreview(filtered, item)
                      : null,
                  onOpenWith: item.isDirectory
                      ? null
                      : () => triggerOpenFileWith(
                            context: context,
                            cleaner: widget.cleaner,
                            path: item.path,
                          ),
                  onCompress: !item.isDirectory && _isVisualMedia(item.path)
                      ? () => showCompressionOptionsSheet(
                            context: context,
                            controller: widget.controller,
                            cleaner: widget.cleaner,
                            items: [item],
                          )
                      : null,
                  onDetails: item.isDirectory
                      ? null
                      : () => _openItemDetails(item, _title),
                  onDelete: item.isDirectory
                      ? null
                      : () => confirmAndDeleteSingleCleanableItem(
                            context: context,
                            controller: widget.controller,
                            cleaner: widget.cleaner,
                            item: item,
                          ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CleanCircleCheck extends StatelessWidget {
  const _CleanCircleCheck({required this.selected, required this.isDark});

  final bool selected;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? c.accentBlue : Colors.transparent,
        border: Border.all(
          color: selected ? c.accentBlue : c.tertiaryText,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(
              CupertinoIcons.checkmark,
              size: 13,
              color: Colors.white,
            )
          : null,
    );
  }
}

class _CleanSelectableFileRow extends StatelessWidget {
  const _CleanSelectableFileRow({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.onTap,
    this.cleaner,
    this.controller,
    this.reduceTransparency = false,
    this.onPreview,
    this.onCompress,
    this.onOpenWith,
    this.onDetails,
    this.onDelete,
    this.tagLabel,
    this.tagBg,
    this.tagFg,
  });

  final CleanableItem item;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;
  final CleanerController? cleaner;
  final MobileController? controller;
  final bool reduceTransparency;
  final VoidCallback? onPreview;
  final VoidCallback? onCompress;
  final VoidCallback? onOpenWith;
  final VoidCallback? onDetails;
  final VoidCallback? onDelete;
  final String? tagLabel;
  final Color? tagBg;
  final Color? tagFg;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final parentLabel = p.basename(p.dirname(item.path));
    final showMediaThumb = !item.isDirectory &&
        cleaner != null &&
        (AppMediaScanner.isImagePath(item.path) ||
            AppMediaScanner.isVideoPath(item.path));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              _CleanCircleCheck(selected: selected, isDark: isDark),
              if (showMediaThumb) ...[
                const SizedBox(width: 10),
                _InlineMediaThumbTile(
                  path: item.path,
                  cleaner: cleaner!,
                  isDark: isDark,
                  onTap: onPreview ?? onTap,
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.body(isDark)
                                .copyWith(fontSize: 13.5),
                          ),
                        ),
                        if (tagLabel != null &&
                            tagBg != null &&
                            tagFg != null) ...[
                          const SizedBox(width: 8),
                          _MutedPill(
                            label: tagLabel!,
                            bgColor: tagBg!,
                            fgColor: tagFg!,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.isDirectory
                          ? '$parentLabel/${item.name} · Empty folder'
                          : '${CleanerController.formatBytes(item.sizeBytes)} · $parentLabel · ${item.reason}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _IosTypography.secondary(isDark)
                          .copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (!item.isDirectory) ...[
                const SizedBox(width: 8),
                Text(
                  CleanerController.formatBytes(item.sizeBytes),
                  style: _IosTypography.mono(
                    isDark,
                    fontSize: 11.5,
                    color: c.secondaryText,
                  ),
                ),
              ],
              if (onOpenWith != null &&
                  onDetails != null &&
                  onDelete != null) ...[
                const SizedBox(width: 6),
                _MediaSideMenuButton(
                  isDark: isDark,
                  reduceTransparency: reduceTransparency,
                  onSmartRename: controller != null &&
                          !item.isDirectory &&
                          SmartRenameRuleCatalog.isSupportedExtension(
                            p.extension(item.path),
                          )
                      ? () => showSmartRenameSheet(
                            context: context,
                            controller: controller!,
                            sourcePath: item.path,
                          )
                      : null,
                  onOpenWith: onOpenWith!,
                  onCompress: onCompress,
                  onDetails: onDetails!,
                  onDelete: onDelete!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
