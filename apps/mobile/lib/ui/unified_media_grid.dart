part of 'ordo_mobile_app.dart';

String formatMediaDuration(int durationMs) {
  if (durationMs <= 0) return '0:00';
  final totalSeconds = (durationMs / 1000).round();
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = hours > 0 ? minutes.toString().padLeft(2, '0') : minutes.toString();
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

Future<void> triggerOpenFileWith({
  required BuildContext context,
  required CleanerController cleaner,
  required String path,
}) async {
  HapticFeedback.selectionClick();
  final res = await cleaner.openFileWith(path);
  if (!context.mounted) return;
  if (!res.opened) {
    GlassToast.show(
      context,
      message: res.errorMessage ?? 'No app installed to open this file',
      type: GlassToastType.warning,
    );
  }
}

Future<bool> confirmAndDeleteSingleCleanableItem({
  required BuildContext context,
  required MobileController controller,
  required CleanerController cleaner,
  required CleanableItem item,
}) async {
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;
  final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
  final sizeLabel = CleanerController.formatBytes(item.sizeBytes);

  final confirmed = await GlassDialog.show<bool>(
    context: context,
    quality: reduceTransparency ? GlassQuality.minimal : null,
    settings: c.overlaySettings,
    title: 'Delete File?',
    message:
        'Permanently delete "${item.name}" ($sizeLabel)? Permanent deletion cannot be undone.',
    actions: [
      GlassDialogAction(
        label: 'Cancel',
        onPressed: () => Navigator.of(context).pop(false),
      ),
      GlassDialogAction(
        label: 'Delete',
        isDestructive: true,
        isPrimary: true,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
  if (confirmed != true || !context.mounted) return false;

  final report = await showIosOperationHud<CleanExecutionReport?>(
    context: context,
    appController: controller,
    activeTitle: 'Deleting...',
    initialTotal: 1,
    accentColor: c.destructiveRed,
    task: (hud) => cleaner.deleteSelected(
      [item],
      onProgress: (deletedSoFar, totalCount, _, _) {
        hud.updateProgress(deletedSoFar, totalCount);
      },
    ),
    onResult: (rep, hud) {
      if (rep == null || rep.deletedCount == 0) {
        hud.markPartialError(
          title: 'Delete Failed',
          subtitle: rep?.errors.firstOrNull ?? 'Could not delete ${item.name}',
        );
      } else {
        hud.markCompleted(
          title: 'Cleaned',
          subtitle: 'Freed ${CleanerController.formatBytes(rep.reclaimedBytes)}',
        );
      }
    },
  );
  return report != null && report.deletedCount > 0;
}

class _MediaSideMenuButton extends StatelessWidget {
  const _MediaSideMenuButton({
    required this.isDark,
    required this.reduceTransparency,
    required this.onOpenWith,
    required this.onDetails,
    required this.onDelete,
    this.onCompress,
    this.onSmartRename,
  });

  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onOpenWith;
  final VoidCallback onDetails;
  final VoidCallback onDelete;
  final VoidCallback? onCompress;
  final VoidCallback? onSmartRename;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return GlassMenu(
      useRootOverlay: true,
      menuWidth: 210,
      menuBorderRadius: 18,
      menuPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      opaqueColor: c.menuOpaqueColor,
      border: BorderSide(color: c.overlayBorder, width: 1),
      selectionColor: c.accentBlue.withValues(alpha: isDark ? 0.24 : 0.14),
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
        if (onSmartRename != null)
          GlassMenuItem(
            title: 'Smart Rename',
            height: 44,
            icon: Icon(
              CupertinoIcons.wand_stars,
              size: 17,
              color: c.aiFg,
            ),
            titleStyle: _IosTypography.button(
              isDark,
              fontSize: 14.5,
              color: c.aiFg,
            ),
            onTap: () {
              HapticFeedback.selectionClick();
              onSmartRename!();
            },
          ),
        GlassMenuItem(
          title: 'Open With',
          height: 44,
          icon: Icon(
            CupertinoIcons.arrow_up_right_square,
            size: 17,
            color: c.iconMuted,
          ),
          titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
          onTap: () {
            HapticFeedback.selectionClick();
            onOpenWith();
          },
        ),
        if (onCompress != null)
          GlassMenuItem(
            title: 'Compress',
            height: 44,
            icon: Icon(
              CupertinoIcons.arrow_down_right_arrow_up_left,
              size: 17,
              color: c.iconMuted,
            ),
            titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
            onTap: () {
              HapticFeedback.selectionClick();
              onCompress!();
            },
          ),
        GlassMenuItem(
          title: 'Details',
          height: 44,
          icon: Icon(
            CupertinoIcons.info_circle,
            size: 17,
            color: c.iconMuted,
          ),
          titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
          onTap: () {
            HapticFeedback.selectionClick();
            onDetails();
          },
        ),
        GlassMenuDivider(
          height: 9,
          indent: 12,
          color: c.hairlineDivider,
        ),
        GlassMenuItem(
          title: 'Delete',
          height: 44,
          isDestructive: true,
          icon: Icon(
            CupertinoIcons.trash,
            size: 17,
            color: c.destructiveRed,
          ),
          iconColor: c.destructiveRed,
          titleStyle: _IosTypography.button(
            isDark,
            fontSize: 14.5,
            color: c.destructiveRed,
          ),
          onTap: () {
            HapticFeedback.selectionClick();
            onDelete();
          },
        ),
      ],
    );
  }
}

/// Compact `44x44` rounded thumbnail for image/video rows in Large Files,
/// Duplicate Files, and Folder Space Analyzer.
class _InlineMediaThumbTile extends StatefulWidget {
  const _InlineMediaThumbTile({
    required this.path,
    required this.cleaner,
    required this.isDark,
    required this.onTap,
  });

  final String path;
  final CleanerController cleaner;
  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_InlineMediaThumbTile> createState() => _InlineMediaThumbTileState();
}

class _InlineMediaThumbTileState extends State<_InlineMediaThumbTile> {
  VideoThumbnailResult? _videoThumb;
  bool _loadedVideo = false;

  bool get _isVideo => AppMediaScanner.isVideoPath(widget.path);

  @override
  void initState() {
    super.initState();
    if (_isVideo) {
      unawaited(_loadThumb());
    }
  }

  @override
  void didUpdateWidget(covariant _InlineMediaThumbTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _videoThumb = null;
      _loadedVideo = false;
      if (_isVideo) {
        unawaited(_loadThumb());
      }
    }
  }

  Future<void> _loadThumb() async {
    final res = await widget.cleaner.getVideoThumbnail(
      widget.path,
      maxSize: 160,
    );
    if (!mounted) return;
    setState(() {
      _videoThumb = res;
      _loadedVideo = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(widget.isDark);
    return GestureDetector(
      onTap: widget.onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 44,
          height: 44,
          color: c.inputFill,
          child: _isVideo
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_videoThumb != null)
                      Image.file(
                        File(_videoThumb!.thumbPath),
                        cacheWidth: 120,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.low,
                        errorBuilder: (_, _, _) => Center(
                          child: Icon(
                            CupertinoIcons.film_fill,
                            size: 18,
                            color: c.iconMuted,
                          ),
                        ),
                      )
                    else
                      Center(
                        child: Icon(
                          _loadedVideo
                              ? CupertinoIcons.film_fill
                              : CupertinoIcons.play_rectangle_fill,
                          size: 18,
                          color: c.iconMuted,
                        ),
                      ),
                    Center(
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.56),
                        ),
                        child: const Icon(
                          CupertinoIcons.play_fill,
                          size: 10,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                )
              : Image.file(
                  File(widget.path),
                  cacheWidth: 120,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.low,
                  errorBuilder: (_, _, _) => Center(
                    child: Icon(
                      CupertinoIcons.photo,
                      size: 18,
                      color: c.iconMuted,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Unified 3-column visual media grid matching Smart Screenshots styling for
/// images and videos (native video thumbs, duration pill, `40x40` top-right
/// selection hitbox with dark scrim, and bottom-left size badge).
class _UnifiedMediaGridSliver extends StatelessWidget {
  const _UnifiedMediaGridSliver({
    required this.items,
    required this.cleaner,
    required this.isDark,
    required this.isSelected,
    required this.onToggleSelect,
    required this.onOpenPreview,
  });

  final List<CleanableItem> items;
  final CleanerController cleaner;
  final bool isDark;
  final bool Function(String path) isSelected;
  final void Function(CleanableItem item) onToggleSelect;
  final void Function(int index) onOpenPreview;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final columns = screenW >= 900 ? 5 : (screenW >= 600 ? 4 : 3);
    return SliverGrid(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.85,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, idx) {
          final item = items[idx];
          return RepaintBoundary(
            child: _UnifiedMediaGridTile(
              item: item,
              cleaner: cleaner,
              selected: isSelected(item.path),
              isDark: isDark,
              onToggleSelect: () {
                HapticFeedback.selectionClick();
                onToggleSelect(item);
              },
              onPreview: () {
                HapticFeedback.selectionClick();
                onOpenPreview(idx);
              },
            ),
          );
        },
        childCount: items.length,
      ),
    );
  }
}

class _UnifiedMediaGridTile extends StatefulWidget {
  const _UnifiedMediaGridTile({
    required this.item,
    required this.cleaner,
    required this.selected,
    required this.isDark,
    required this.onToggleSelect,
    required this.onPreview,
  });

  final CleanableItem item;
  final CleanerController cleaner;
  final bool selected;
  final bool isDark;
  final VoidCallback onToggleSelect;
  final VoidCallback onPreview;

  @override
  State<_UnifiedMediaGridTile> createState() => _UnifiedMediaGridTileState();
}

class _UnifiedMediaGridTileState extends State<_UnifiedMediaGridTile> {
  VideoThumbnailResult? _videoThumb;
  bool _loadingThumb = false;

  bool get _isVideo => AppMediaScanner.isVideoPath(widget.item.path);

  @override
  void initState() {
    super.initState();
    if (_isVideo) {
      unawaited(_loadVideoThumb());
    }
  }

  @override
  void didUpdateWidget(covariant _UnifiedMediaGridTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.path != widget.item.path) {
      _videoThumb = null;
      _loadingThumb = false;
      if (_isVideo) {
        unawaited(_loadVideoThumb());
      }
    }
  }

  Future<void> _loadVideoThumb() async {
    _loadingThumb = true;
    final res = await widget.cleaner.getVideoThumbnail(
      widget.item.path,
      maxSize: widget.cleaner.gridCacheWidth,
    );
    if (!mounted) return;
    setState(() {
      _videoThumb = res;
      _loadingThumb = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(widget.isDark);
    return GestureDetector(
      onTap: widget.onPreview,
      onLongPress: () {
        HapticFeedback.mediumImpact();
        widget.onToggleSelect();
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: c.inputFill,
              child: _isVideo ? _buildVideoThumb(c) : _buildImageThumb(c),
            ),
            if (_isVideo)
              Center(
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.50),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                      width: 1,
                    ),
                  ),
                  child: const Icon(
                    CupertinoIcons.play_fill,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            if (widget.selected)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: c.accentBlue, width: 2.5),
                    borderRadius: BorderRadius.circular(12),
                    color: c.accentBlue.withValues(alpha: 0.14),
                  ),
                ),
              ),
            // Top-right 40x40dp hit target with 24dp ring + dark scrim
            Positioned(
              top: 0,
              right: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onToggleSelect,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.selected
                            ? c.accentBlue
                            : Colors.black.withValues(alpha: 0.38),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.90),
                          width: 1.5,
                        ),
                      ),
                      child: widget.selected
                          ? const Icon(
                              CupertinoIcons.check_mark,
                              size: 13,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            // Bottom-left size pill
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.58),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  CleanerController.formatBytes(widget.item.sizeBytes),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            // Bottom-right duration pill for videos
            if (_isVideo && (_videoThumb?.durationMs ?? 0) > 0)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    formatMediaDuration(_videoThumb!.durationMs),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      decoration: TextDecoration.none,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageThumb(_IosColors c) {
    return Image.file(
      File(widget.item.path),
      cacheWidth: widget.cleaner.gridCacheWidth,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, _, _) => Center(
        child: Icon(
          CupertinoIcons.photo,
          size: 28,
          color: c.iconMuted,
        ),
      ),
    );
  }

  Widget _buildVideoThumb(_IosColors c) {
    final thumb = _videoThumb;
    if (thumb != null) {
      return Image.file(
        File(thumb.thumbPath),
        cacheWidth: widget.cleaner.gridCacheWidth,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, _, _) => _videoPlaceholder(c),
      );
    }
    return _videoPlaceholder(c);
  }

  Widget _videoPlaceholder(_IosColors c) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c.inputFill,
            (widget.isDark ? const Color(0xFF282C38) : const Color(0xFFDCDFE8)),
          ],
        ),
      ),
      child: Center(
        child: _loadingThumb
            ? const CupertinoActivityIndicator(radius: 10)
            : Icon(
                CupertinoIcons.film,
                size: 26,
                color: c.iconMuted,
              ),
      ),
    );
  }
}
