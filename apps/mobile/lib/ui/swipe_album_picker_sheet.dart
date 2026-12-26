part of 'ordo_mobile_app.dart';

enum _SwipePickerMode { albums, byMonth }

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
    HapticFeedback.selectionClick();
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

    var unreviewed = bucket.unreviewedItems(widget.cleaner.swipeReviewedKeys);
    if (unreviewed.isEmpty) {
      final reset = await GlassDialog.show<bool>(
        context: context,
        quality: reduceTransparency ? GlassQuality.minimal : null,
        settings: c.overlaySettings,
        title: '${bucket.title} Already Reviewed',
        message:
            'All ${bucket.items.length} photo(s) in ${bucket.title} are marked reviewed. Reset progress to swipe again?',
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
      if (reset != true || !mounted) return;
      widget.cleaner.resetSwipeBucketProgress(bucket);
      unreviewed = bucket.items;
    }

    if (unreviewed.isEmpty || !mounted) return;
    await launchSwipeCleanSession(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      title: bucket.title,
      items: unreviewed,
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
  });

  final SwipeBucket bucket;
  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onTap;
  final VoidCallback? onResetProgress;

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
                          width: 180,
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
                    '${bucket.items.length} photo(s) · ${CleanerController.formatBytes(bucket.totalBytes)}',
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
