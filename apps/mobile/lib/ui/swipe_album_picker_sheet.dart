part of 'ordo_mobile_app.dart';

enum _SwipePickerMode { albums, byMonth }

Future<void> _openSwipeBucket({
  required BuildContext context,
  required MobileController controller,
  required CleanerController cleaner,
  required SwipeBucket bucket,
}) async {
  HapticFeedback.selectionClick();
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;
  final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

  var unreviewed = bucket.unreviewedItems(cleaner.swipeReviewedKeys);
  if (unreviewed.isEmpty) {
    final reset = await GlassDialog.show<bool>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: '${bucket.title} Already Reviewed',
      message:
          'All ${CleanerController.pluralize(bucket.items.length, 'photo')} in ${bucket.title} are marked reviewed. Reset progress to swipe again?',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        GlassDialogAction(
          label: 'Review Again',
          isPrimary: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
    if (reset != true || !context.mounted) return;
    cleaner.resetSwipeBucketProgress(bucket);
    unreviewed = bucket.items;
  }

  if (unreviewed.isEmpty || !context.mounted) return;
  await launchSwipeCleanSession(
    context: context,
    controller: controller,
    cleaner: cleaner,
    title: bucket.title,
    items: unreviewed,
  );
}

class _IosSwipeTab extends StatefulWidget {
  const _IosSwipeTab({
    super.key,
    required this.controller,
    required this.titleController,
    required this.isActive,
    this.onOpenSettings,
  });

  final MobileController controller;
  final GlassLargeTitleController titleController;
  final bool isActive;
  final VoidCallback? onOpenSettings;

  @override
  State<_IosSwipeTab> createState() => _IosSwipeTabState();
}

class _IosSwipeTabState extends State<_IosSwipeTab> {
  _SwipePickerMode _mode = _SwipePickerMode.albums;
  bool _hasActivated = false;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) {
      _activateIfNeeded();
    }
  }

  @override
  void didUpdateWidget(_IosSwipeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _activateIfNeeded();
    }
  }

  void _activateIfNeeded() {
    if (_hasActivated) return;
    _hasActivated = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cleaner = widget.controller.cleaner;
      if (widget.controller.hasAllFilesAccess &&
          cleaner.swipeScanResult == null &&
          !cleaner.isScanningSwipe) {
        unawaited(cleaner.scanSwipePhotos());
      }
    });
  }

  Future<void> _openBucket(SwipeBucket bucket) async {
    await _openSwipeBucket(
      context: context,
      controller: widget.controller,
      cleaner: widget.controller.cleaner,
      bucket: bucket,
    );
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final cleaner = widget.controller.cleaner;
    final topPad = MediaQuery.paddingOf(context).top + 48.0;

    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, cleaner]),
      builder: (context, _) {
        final ctrl = widget.controller;
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final scanning = cleaner.isScanningSwipe;
        final scan = cleaner.swipeScanResult;
        final buckets = scan == null
            ? const <SwipeBucket>[]
            : (_mode == _SwipePickerMode.albums
                ? scan.albumBuckets
                : scan.monthBuckets);

        return CustomScrollView(
          controller: widget.titleController.scrollController,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: topPad)),
            GlassLargeTitle(
              text: 'Swipe',
              controller: widget.titleController,
              fontSize: 32,
              letterSpacing: -0.8,
              padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 10),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ctrl.hasAllFilesAccess && !scanning && scan != null) ...[
                    _IosCircleIconButton(
                      icon: CupertinoIcons.refresh,
                      isDark: isDark,
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        cleaner.scanSwipePhotos(forceRefresh: true);
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  _SettingsHeaderButton(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: () => widget.onOpenSettings?.call(),
                  ),
                ],
              ),
            ),
            if (!ctrl.hasAllFilesAccess)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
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
                          'Grant All Files Access so Ordo can browse your photo albums for swipe triage locally on your device.',
                          style: _IosTypography.secondary(isDark),
                        ),
                        const SizedBox(height: 16),
                        _IosPrimarySquircleButton(
                          label: ctrl.grantStorageAccessLabel,
                          height: 48,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ctrl.showDisclosurePrompt();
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
                    if (scanning)
                      _IosGroupedCard(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 42,
                        ),
                        child: Column(
                          children: [
                            const CupertinoActivityIndicator(radius: 15),
                            const SizedBox(height: 14),
                            Text(
                              cleaner.swipeScanPhase,
                              textAlign: TextAlign.center,
                              style: _IosTypography.secondary(isDark),
                            ),
                          ],
                        ),
                      )
                    else if (scan == null || scan.allPhotos.isEmpty)
                      _IosGroupedCard(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          children: [
                            Text(
                              'No Photos Found',
                              style: _IosTypography.title(isDark),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'No photos found in Camera, Screenshots, or Media albums.',
                              textAlign: TextAlign.center,
                              style: _IosTypography.secondary(isDark),
                            ),
                            const SizedBox(height: 16),
                            _IosPrimarySquircleButton(
                              label: 'Scan Albums',
                              height: 48,
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                cleaner.scanSwipePhotos(forceRefresh: true);
                              },
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          '${scan.totalUnreviewedCount} unreviewed · ${scan.allPhotos.length} total',
                          style: _IosTypography.secondary(isDark).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      GlassSegmentedControl(
                        useOwnLayer: !reduceTransparency,
                        quality:
                            reduceTransparency ? GlassQuality.minimal : null,
                        backgroundColor: reduceTransparency
                            ? (isDark
                                ? const Color(0xFF1C1C1E)
                                : const Color(0xFFE5E5EA))
                            : null,
                        selectedTextStyle:
                            _IosTypography.button(isDark, fontSize: 13),
                        unselectedTextStyle: _IosTypography.button(
                          isDark,
                          fontSize: 13,
                          color: c.secondaryText,
                        ),
                        segments: const [
                          GlassSegment(label: 'Albums'),
                          GlassSegment(label: 'By Month'),
                        ],
                        selectedIndex: _mode.index,
                        onSegmentSelected: (idx) {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _mode = _SwipePickerMode.values[idx];
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      GlassGroupedSection(
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.cardSurface,
                        margin: EdgeInsets.zero,
                        children: [
                          for (final bucket in buckets)
                            _SwipeBucketRow(
                              bucket: bucket,
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              thumbCacheWidth: cleaner.gridCacheWidth,
                              onTap: () => _openBucket(bucket),
                              onResetProgress: bucket.reviewedCount > 0
                                  ? () =>
                                      cleaner.resetSwipeBucketProgress(bucket)
                                  : null,
                            ),
                        ],
                      ),
                    ],
                  ]),
                ),
              ),
          ],
        );
      },
    );
  }
}

Future<void> showSwipeAlbumPickerSheet({
  required BuildContext context,
  required MobileController controller,
  required CleanerController cleaner,
}) {
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;

  return GlassModalSheet.show<void>(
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
        child: _SwipeAlbumPickerSheetBody(
          controller: controller,
          cleaner: cleaner,
        ),
      ),
    ),
  );
}

class _SwipeAlbumPickerSheetBody extends StatefulWidget {
  const _SwipeAlbumPickerSheetBody({
    required this.controller,
    required this.cleaner,
  });

  final MobileController controller;
  final CleanerController cleaner;

  @override
  State<_SwipeAlbumPickerSheetBody> createState() =>
      _SwipeAlbumPickerSheetBodyState();
}

class _SwipeAlbumPickerSheetBodyState
    extends State<_SwipeAlbumPickerSheetBody> {
  _SwipePickerMode _mode = _SwipePickerMode.albums;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.cleaner.swipeScanResult == null &&
          !widget.cleaner.isScanningSwipe) {
        unawaited(widget.cleaner.scanSwipePhotos());
      }
    });
  }

  Future<void> _openBucket(SwipeBucket bucket) async {
    await _openSwipeBucket(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      bucket: bucket,
    );
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListenableBuilder(
        listenable: widget.cleaner,
        builder: (context, _) {
          final scanning = widget.cleaner.isScanningSwipe;
          final scan = widget.cleaner.swipeScanResult;
          final buckets = scan == null
              ? const <SwipeBucket>[]
              : (_mode == _SwipePickerMode.albums
                  ? scan.albumBuckets
                  : scan.monthBuckets);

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
                            'Swipe Clean Photos',
                            style: _IosTypography.title(isDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            scanning
                                ? widget.cleaner.swipeScanPhase
                                : scan == null
                                    ? 'Choose an album or month to triage'
                                    : '${scan.totalUnreviewedCount} unreviewed · ${scan.allPhotos.length} total',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.secondary(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!scanning && scan != null) ...[
                      _IosCircleIconButton(
                        icon: CupertinoIcons.refresh,
                        isDark: isDark,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          widget.cleaner.scanSwipePhotos(forceRefresh: true);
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

                if (scanning)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 42),
                    child: Center(
                      child: CupertinoActivityIndicator(radius: 15),
                    ),
                  )
                else if (scan == null || scan.allPhotos.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 34),
                    child: Center(
                      child: Text(
                        'No photos found in Camera, Screenshots, or Media albums.',
                        textAlign: TextAlign.center,
                        style: _IosTypography.secondary(isDark),
                      ),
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
                    selectedTextStyle:
                        _IosTypography.button(isDark, fontSize: 13),
                    unselectedTextStyle: _IosTypography.button(
                      isDark,
                      fontSize: 13,
                      color: c.secondaryText,
                    ),
                    segments: const [
                      GlassSegment(label: 'Albums'),
                      GlassSegment(label: 'By Month'),
                    ],
                    selectedIndex: _mode.index,
                    onSegmentSelected: (idx) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _mode = _SwipePickerMode.values[idx];
                      });
                    },
                  ),
                  const SizedBox(height: 12),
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
                          for (final bucket in buckets)
                            _SwipeBucketRow(
                              bucket: bucket,
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              thumbCacheWidth: widget.cleaner.gridCacheWidth,
                              onTap: () => _openBucket(bucket),
                              onResetProgress: bucket.reviewedCount > 0
                                  ? () => widget.cleaner
                                      .resetSwipeBucketProgress(bucket)
                                  : null,
                            ),
                        ],
                      ),
                    ),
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

class _SwipeBucketRow extends StatelessWidget {
  const _SwipeBucketRow({
    required this.bucket,
    required this.isDark,
    required this.reduceTransparency,
    required this.onTap,
    this.onResetProgress,
    this.thumbCacheWidth = 180,
  });

  final SwipeBucket bucket;
  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onTap;
  final VoidCallback? onResetProgress;
  final int thumbCacheWidth;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final cover = bucket.coverPhoto;
    final doneAll = bucket.unreviewedCount == 0 && bucket.items.isNotEmpty;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 54,
                height: 54,
                color: c.inputFill,
                child: cover != null
                    ? Image(
                        image: ResizeImage(
                          FileImage(File(cover.path)),
                          width: thumbCacheWidth,
                        ),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          CupertinoIcons.photo,
                          size: 22,
                          color: c.iconMuted,
                        ),
                      )
                    : Icon(
                        CupertinoIcons.photo,
                        size: 22,
                        color: c.iconMuted,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bucket.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _IosTypography.body(isDark),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${CleanerController.pluralize(bucket.items.length, 'photo')} · ${CleanerController.formatBytes(bucket.totalBytes)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _IosTypography.secondary(isDark).copyWith(
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: SizedBox(
                            height: 4,
                            child: LinearProgressIndicator(
                              value: bucket.progress,
                              backgroundColor: c.hairlineDivider,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                doneAll
                                    ? const Color(0xFF30D158)
                                    : c.accentBlue,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${bucket.reviewedCount}/${bucket.items.length}',
                        style: _IosTypography.mono(
                          isDark,
                          fontSize: 11,
                          color: doneAll
                              ? const Color(0xFF30D158)
                              : c.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (onResetProgress != null)
              GlassMenu(
                useRootOverlay: true,
                menuWidth: 190,
                menuBorderRadius: 16,
                opaqueColor: c.menuOpaqueColor,
                border: BorderSide(color: c.overlayBorder, width: 1),
                settings: c.overlaySettings,
                quality: reduceTransparency ? GlassQuality.minimal : null,
                triggerBuilder: (ctx, toggle) => _IosCircleIconButton(
                  icon: CupertinoIcons.ellipsis,
                  isDark: isDark,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    toggle();
                  },
                ),
                items: [
                  GlassMenuItem(
                    title: 'Reset Progress',
                    height: 42,
                    icon: Icon(
                      CupertinoIcons.arrow_counterclockwise,
                      size: 16,
                      color: c.accentBlue,
                    ),
                    titleStyle: _IosTypography.button(isDark, fontSize: 14),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onResetProgress!();
                    },
                  ),
                ],
              )
            else
              Icon(
                CupertinoIcons.chevron_right,
                size: 16,
                color: c.tertiaryText,
              ),
          ],
        ),
      ),
    );
  }
}
