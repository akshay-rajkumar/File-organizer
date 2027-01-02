part of 'ordo_mobile_app.dart';

Future<void> showUnifiedMediaPreviewLightbox({
  required BuildContext context,
  required MobileController controller,
  required CleanerController cleaner,
  required List<CleanableItem> items,
  required int initialIndex,
  bool Function(String path)? isSelectedOverride,
  void Function(CleanableItem item)? onToggleSelectOverride,
  void Function(CleanableItem deletedItem)? onItemDeleted,
}) {
  if (items.isEmpty) return Future<void>.value();
  final safeIndex = initialIndex.clamp(0, items.length - 1);

  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
        child: child,
      ),
      pageBuilder: (routeCtx, _, _) => _UnifiedMediaPreviewLightbox(
        controller: controller,
        cleaner: cleaner,
        initialItems: items,
        initialIndex: safeIndex,
        isSelectedOverride: isSelectedOverride,
        onToggleSelectOverride: onToggleSelectOverride,
        onItemDeleted: onItemDeleted,
      ),
    ),
  );
}

class _UnifiedMediaPreviewLightbox extends StatefulWidget {
  const _UnifiedMediaPreviewLightbox({
    required this.controller,
    required this.cleaner,
    required this.initialItems,
    required this.initialIndex,
    this.isSelectedOverride,
    this.onToggleSelectOverride,
    this.onItemDeleted,
  });

  final MobileController controller;
  final CleanerController cleaner;
  final List<CleanableItem> initialItems;
  final int initialIndex;
  final bool Function(String path)? isSelectedOverride;
  final void Function(CleanableItem item)? onToggleSelectOverride;
  final void Function(CleanableItem deletedItem)? onItemDeleted;

  @override
  State<_UnifiedMediaPreviewLightbox> createState() =>
      _UnifiedMediaPreviewLightboxState();
}

class _UnifiedMediaPreviewLightboxState
    extends State<_UnifiedMediaPreviewLightbox> {
  late final PageController _pageController = PageController(
    initialPage: widget.initialIndex,
  );
  late final List<CleanableItem> _items =
      List<CleanableItem>.from(widget.initialItems);
  late int _currentIndex = widget.initialIndex;

  // Active video playback state strictly scoped to the current page.
  VideoPlayerController? _videoCtrl;
  String? _videoPath;
  bool _videoInitializing = false;
  bool _isTearingDownVideo = false;
  String? _videoError;
  bool _isMuted = false;

  @override
  void dispose() {
    _disposeVideoControllerSync();
    _pageController.dispose();
    super.dispose();
  }

  void _disposeVideoControllerSync() {
    final prev = _videoCtrl;
    _videoCtrl = null;
    _videoPath = null;
    _videoInitializing = false;
    _isTearingDownVideo = false;
    _videoError = null;
    if (prev != null) {
      prev.removeListener(_onVideoTick);
      unawaited(prev.pause().catchError((_) {}));
      unawaited(prev.dispose().catchError((_) {}));
    }
  }

  Future<void> _disposeVideoController() async {
    final prev = _videoCtrl;
    if (prev == null && _videoPath == null) return;
    _videoCtrl = null;
    _videoPath = null;
    _videoInitializing = false;
    _videoError = null;
    if (prev != null) {
      prev.removeListener(_onVideoTick);
      try {
        await prev.pause().timeout(const Duration(milliseconds: 120));
      } catch (_) {}
      if (mounted && !_isTearingDownVideo) {
        setState(() {
          _isTearingDownVideo = true;
        });
        await WidgetsBinding.instance.endOfFrame.timeout(
          const Duration(milliseconds: 48),
          onTimeout: () {},
        );
      }
      try {
        await prev.dispose().timeout(const Duration(milliseconds: 400));
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _isTearingDownVideo = false;
      });
    }
  }

  Future<void> _closeLightbox() async {
    HapticFeedback.selectionClick();
    await _disposeVideoController();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _playVideo(CleanableItem item) async {
    if (_videoInitializing && _videoPath == item.path) return;
    await _disposeVideoController();
    if (!mounted) return;

    setState(() {
      _videoPath = item.path;
      _videoInitializing = true;
      _videoError = null;
    });

    try {
      final ctrl = VideoPlayerController.file(
        File(item.path),
        viewType: VideoViewType.platformView,
      );
      await ctrl.initialize();
      await ctrl.setVolume(_isMuted ? 0.0 : 1.0);
      await ctrl.play();
      if (!mounted || _videoPath != item.path) {
        await ctrl.dispose();
        return;
      }
      ctrl.addListener(_onVideoTick);
      setState(() {
        _videoCtrl = ctrl;
        _videoInitializing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _videoInitializing = false;
        _videoError = 'Preview codec unsupported on this device';
      });
    }
  }

  void _onVideoTick() {
    if (mounted) setState(() {});
  }

  void _onPageChanged(int idx) {
    if (_currentIndex != idx) {
      unawaited(_disposeVideoController());
      setState(() {
        _currentIndex = idx;
      });
    }
  }

  bool _isItemSelected(CleanableItem item) {
    return widget.isSelectedOverride?.call(item.path) ??
        widget.cleaner.isSelected(item.path);
  }

  void _toggleSelect(CleanableItem item) {
    HapticFeedback.selectionClick();
    if (widget.onToggleSelectOverride != null) {
      widget.onToggleSelectOverride!(item);
      setState(() {});
    } else {
      widget.cleaner.toggleItemSelection(item.path);
    }
  }

  Future<void> _handleOpenWith(CleanableItem item) async {
    await _disposeVideoController();
    if (mounted) setState(() {});
    if (!mounted) return;
    await triggerOpenFileWith(
      context: context,
      cleaner: widget.cleaner,
      path: item.path,
    );
  }

  Future<void> _handleCompress(CleanableItem item) async {
    await _disposeVideoController();
    if (mounted) setState(() {});
    if (!mounted) return;
    await showCompressionOptionsSheet(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: [item],
    );
  }

  Future<void> _handleRename(CleanableItem item) async {
    await _disposeVideoController();
    if (!mounted) return;
    final renamed = await showSmartRenameSheet(
      context: context,
      controller: widget.controller,
      sourcePath: item.path,
    );
    if (!renamed || !mounted) return;
    await _closeLightbox();
  }

  void _handleDetails(CleanableItem item) {
    HapticFeedback.selectionClick();
    _showFileDetailsSheet(
      context: context,
      controller: widget.controller,
      operation: MoveOperation(
        sourcePath: item.path,
        destinationPath: item.path,
        category: 'Storage',
        action: OperationAction.skip,
        reason: item.reason,
        usedAi: false,
      ),
      targetDirectory: p.dirname(item.path),
      onDeleted: () => unawaited(_handleDeletedItemRemoval(item, callExternal: true)),
    );
  }

  Future<void> _handleDelete(CleanableItem item) async {
    await _disposeVideoController();
    if (!mounted) return;
    final deleted = await confirmAndDeleteSingleCleanableItem(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      item: item,
    );
    if (!deleted || !mounted) return;
    await _handleDeletedItemRemoval(item, callExternal: false);
  }

  Future<void> _handleDeletedItemRemoval(
    CleanableItem item, {
    required bool callExternal,
  }) async {
    if (callExternal) {
      await widget.cleaner.recordExternalDeletedPaths({item.path});
    }
    widget.onItemDeleted?.call(item);
    if (!mounted) return;

    setState(() {
      _items.removeWhere((e) => e.path == item.path);
      if (_items.isEmpty) return;
      if (_currentIndex >= _items.length) {
        _currentIndex = _items.length - 1;
      }
    });

    if (_items.isEmpty && mounted) {
      Navigator.of(context).pop();
    } else if (_pageController.hasClients) {
      _pageController.jumpToPage(_currentIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final current = _items[_currentIndex.clamp(0, _items.length - 1)];
    final local = current.modifiedAt.toLocal();
    final dateText =
        '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';

    return PopScope(
      canPop: _videoCtrl == null && !_isTearingDownVideo,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_closeLightbox());
        }
      },
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTextStyle(
          style: _IosTypography.base(true),
          child: ListenableBuilder(
            listenable: widget.cleaner,
            builder: (context, _) {
              final selected = _isItemSelected(current);
              return Stack(
                fit: StackFit.expand,
                children: [
                  // Horizontal swipeable content
                  PageView.builder(
                    controller: _pageController,
                    itemCount: _items.length,
                    onPageChanged: _onPageChanged,
                    itemBuilder: (_, idx) {
                      final item = _items[idx];
                      if (AppMediaScanner.isVideoPath(item.path)) {
                        return _LightboxVideoPage(
                          item: item,
                          cleaner: widget.cleaner,
                          activeController:
                              _videoPath == item.path && !_isTearingDownVideo
                                  ? _videoCtrl
                                  : null,
                          initializing:
                              _videoInitializing && _videoPath == item.path,
                          errorMessage:
                              _videoPath == item.path ? _videoError : null,
                          isMuted: _isMuted,
                          onPlayRequested: () => _playVideo(item),
                          onTogglePlayPause: () {
                            final vc = _videoCtrl;
                            if (vc == null) return;
                            if (vc.value.isPlaying) {
                              vc.pause();
                            } else {
                              vc.play();
                            }
                            setState(() {});
                          },
                          onToggleMute: () {
                            _isMuted = !_isMuted;
                            _videoCtrl?.setVolume(_isMuted ? 0.0 : 1.0);
                            setState(() {});
                          },
                          onOpenExternal: () => _handleOpenWith(item),
                        );
                      }
                      return _LightboxImagePage(item: item);
                    },
                  ),

                  // Top Frosted Glass Chrome
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _LightboxFrostedBar(
                      isDark: true,
                      reduceTransparency: reduceTransparency,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        MediaQuery.paddingOf(context).top + 10,
                        16,
                        12,
                      ),
                      child: Row(
                        children: [
                          _IosCircleIconButton(
                            icon: CupertinoIcons.xmark,
                            isDark: true,
                            onPressed: () => unawaited(_closeLightbox()),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  current.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _IosTypography.title(true),
                                ),
                                Text(
                                  '$dateText · ${CleanerController.formatBytes(current.sizeBytes)} · ${_currentIndex + 1}/${_items.length}',
                                  style: _IosTypography.secondary(true).copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _toggleSelect(current),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: ShapeDecoration(
                                color: selected
                                    ? c.accentBlue
                                    : Colors.white.withValues(alpha: 0.14),
                                shape: const StadiumBorder(),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    selected
                                        ? CupertinoIcons.checkmark_circle_fill
                                        : CupertinoIcons.circle,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    selected ? 'Selected' : 'Select',
                                    style: _IosTypography.button(
                                      true,
                                      fontSize: 12.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Floating Glass Action Dock
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: MediaQuery.paddingOf(context).bottom + 14,
                    child: _LightboxFloatingDock(
                      reduceTransparency: reduceTransparency,
                      selected: selected,
                      accentBlue: c.accentBlue,
                      destructiveRed: const Color(0xFFFF453A),
                      canSmartRename: SmartRenameRuleCatalog
                          .isSupportedExtension(p.extension(current.path)),
                      onToggleSelect: () => _toggleSelect(current),
                      onSmartRename: () => _handleRename(current),
                      onCompress: () => _handleCompress(current),
                      onOpenWith: () => _handleOpenWith(current),
                      onDetails: () => _handleDetails(current),
                      onDelete: () => _handleDelete(current),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LightboxImagePage extends StatefulWidget {
  const _LightboxImagePage({required this.item});

  final CleanableItem item;

  @override
  State<_LightboxImagePage> createState() => _LightboxImagePageState();
}

class _LightboxImagePageState extends State<_LightboxImagePage> {
  final TransformationController _txCtrl = TransformationController();
  TapDownDetails? _doubleTapDetails;

  @override
  void dispose() {
    _txCtrl.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_txCtrl.value != Matrix4.identity()) {
      _txCtrl.value = Matrix4.identity();
      return;
    }
    final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
    final zoomed = Matrix4.identity()
      ..translateByDouble(-pos.dx * 1.2, -pos.dy * 1.2, 0.0, 1.0)
      ..scaleByDouble(2.2, 2.2, 1.0, 1.0);
    _txCtrl.value = zoomed;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapDetails = details,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _txCtrl,
        minScale: 1.0,
        maxScale: 4.0,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 88),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                File(widget.item.path),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  CupertinoIcons.photo,
                  size: 64,
                  color: Colors.white54,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LightboxVideoPage extends StatefulWidget {
  const _LightboxVideoPage({
    required this.item,
    required this.cleaner,
    required this.activeController,
    required this.initializing,
    required this.errorMessage,
    required this.isMuted,
    required this.onPlayRequested,
    required this.onTogglePlayPause,
    required this.onToggleMute,
    required this.onOpenExternal,
  });

  final CleanableItem item;
  final CleanerController cleaner;
  final VideoPlayerController? activeController;
  final bool initializing;
  final String? errorMessage;
  final bool isMuted;
  final VoidCallback onPlayRequested;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onToggleMute;
  final VoidCallback onOpenExternal;

  @override
  State<_LightboxVideoPage> createState() => _LightboxVideoPageState();
}

class _LightboxVideoPageState extends State<_LightboxVideoPage> {
  VideoThumbnailResult? _thumb;

  @override
  void initState() {
    super.initState();
    unawaited(_loadThumb());
  }

  @override
  void didUpdateWidget(covariant _LightboxVideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.path != widget.item.path) {
      _thumb = null;
      unawaited(_loadThumb());
    }
  }

  Future<void> _loadThumb() async {
    final res = await widget.cleaner.getVideoThumbnail(
      widget.item.path,
      maxSize: 640,
    );
    if (!mounted) return;
    setState(() => _thumb = res);
  }

  double _resolveSafeAspectRatio(VideoPlayerController vc) {
    final ar = vc.value.aspectRatio;
    if (ar.isFinite && !ar.isNaN && ar > 0.05 && ar < 20.0) {
      return ar;
    }
    final sz = vc.value.size;
    if (sz.width.isFinite &&
        sz.height.isFinite &&
        sz.width > 0 &&
        sz.height > 0) {
      return sz.width / sz.height;
    }
    return 9 / 16;
  }

  @override
  Widget build(BuildContext context) {
    final vc = widget.activeController;
    final initialized = vc != null && vc.value.isInitialized;
    final safePad = MediaQuery.paddingOf(context);

    final Widget stageChild;
    if (widget.errorMessage != null) {
      stageChild = Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              CupertinoIcons.exclamationmark_triangle_fill,
              size: 36,
              color: Color(0xFFFF9F0A),
            ),
            const SizedBox(height: 10),
            Text(
              widget.errorMessage!,
              textAlign: TextAlign.center,
              style: _IosTypography.body(true),
            ),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: widget.onOpenExternal,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: const ShapeDecoration(
                  color: Color(0xFF0A84FF),
                  shape: StadiumBorder(),
                ),
                child: Text(
                  'Open With External Player',
                  style: _IosTypography.button(
                    true,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    } else if (initialized) {
      // Unclipped solid black backdrop for Android PlatformView SurfaceView
      stageChild = ColoredBox(
        color: Colors.black,
        child: Center(
          child: AspectRatio(
            aspectRatio: _resolveSafeAspectRatio(vc),
            child: Stack(
              alignment: Alignment.center,
              children: [
                VideoPlayer(vc, key: ValueKey(widget.item.path)),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTogglePlayPause,
                  child: AnimatedOpacity(
                    opacity: vc.value.isPlaying ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 160),
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.56),
                      ),
                      child: const Icon(
                        CupertinoIcons.play_fill,
                        size: 26,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      stageChild = ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          color: Colors.black.withValues(alpha: 0.55),
          child: AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_thumb != null)
                  Image.file(
                    File(_thumb!.thumbPath),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      CupertinoIcons.film,
                      size: 56,
                      color: Colors.white54,
                    ),
                  )
                else
                  const Center(
                    child: Icon(
                      CupertinoIcons.film,
                      size: 56,
                      color: Colors.white54,
                    ),
                  ),
                Center(
                  child: widget.initializing
                      ? const CupertinoActivityIndicator(
                          radius: 16,
                          color: Colors.white,
                        )
                      : GestureDetector(
                          onTap: widget.onPlayRequested,
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withValues(alpha: 0.55),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45),
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              CupertinoIcons.play_fill,
                              size: 28,
                              color: Colors.white,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        safePad.top + 76,
        12,
        safePad.bottom + 94,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(child: stageChild),

          if (initialized) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.56),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 0.8,
                ),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: widget.onTogglePlayPause,
                    child: Icon(
                      vc.value.isPlaying
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatMediaDuration(vc.value.position.inMilliseconds),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: Colors.white,
                      decoration: TextDecoration.none,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Expanded(
                    child: CupertinoSlider(
                      value: vc.value.duration.inMilliseconds > 0
                          ? (vc.value.position.inMilliseconds /
                                  vc.value.duration.inMilliseconds)
                              .clamp(0.0, 1.0)
                          : 0.0,
                      onChanged: (ratio) {
                        final targetMs =
                            (vc.value.duration.inMilliseconds * ratio).round();
                        vc.seekTo(Duration(milliseconds: targetMs));
                      },
                    ),
                  ),
                  Text(
                    formatMediaDuration(vc.value.duration.inMilliseconds),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: Colors.white70,
                      decoration: TextDecoration.none,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: widget.onToggleMute,
                    child: Icon(
                      widget.isMuted
                          ? CupertinoIcons.volume_off
                          : CupertinoIcons.volume_up,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LightboxFrostedBar extends StatelessWidget {
  const _LightboxFrostedBar({
    required this.isDark,
    required this.reduceTransparency,
    required this.padding,
    required this.child,
  });

  final bool isDark;
  final bool reduceTransparency;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: reduceTransparency
            ? const Color(0xFF1C1C1E)
            : const Color(0x9912151C),
        border: Border(
          bottom: BorderSide(
            color: Colors.white.withValues(alpha: 0.12),
            width: 0.8,
          ),
        ),
      ),
      child: child,
    );
    if (reduceTransparency) return surface;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: surface,
      ),
    );
  }
}

class _LightboxFloatingDock extends StatelessWidget {
  const _LightboxFloatingDock({
    required this.reduceTransparency,
    required this.selected,
    required this.accentBlue,
    required this.destructiveRed,
    required this.canSmartRename,
    required this.onToggleSelect,
    required this.onSmartRename,
    required this.onCompress,
    required this.onOpenWith,
    required this.onDetails,
    required this.onDelete,
  });

  final bool reduceTransparency;
  final bool selected;
  final Color accentBlue;
  final Color destructiveRed;
  final bool canSmartRename;
  final VoidCallback onToggleSelect;
  final VoidCallback onSmartRename;
  final VoidCallback onCompress;
  final VoidCallback onOpenWith;
  final VoidCallback onDetails;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: reduceTransparency
            ? const Color(0xFF22242A)
            : const Color(0xB3161922),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.9,
        ),
      ),
      child: Row(
        children: [
          _DockActionButton(
            icon: selected
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.circle,
            label: selected ? 'Selected' : 'Select',
            color: selected ? accentBlue : Colors.white,
            onTap: onToggleSelect,
          ),
          if (canSmartRename)
            _DockActionButton(
              icon: CupertinoIcons.wand_stars,
              label: 'Rename',
              color: Colors.white,
              onTap: onSmartRename,
            ),
          _DockActionButton(
            icon: CupertinoIcons.arrow_down_right_arrow_up_left,
            label: 'Compress',
            color: Colors.white,
            onTap: onCompress,
          ),
          _DockActionButton(
            icon: CupertinoIcons.arrow_up_right_square,
            label: 'Open With',
            color: Colors.white,
            onTap: onOpenWith,
          ),
          _DockActionButton(
            icon: CupertinoIcons.info_circle,
            label: 'Details',
            color: Colors.white,
            onTap: onDetails,
          ),
          _DockActionButton(
            icon: CupertinoIcons.trash_fill,
            label: 'Delete',
            color: destructiveRed,
            onTap: onDelete,
          ),
        ],
      ),
    );

    if (reduceTransparency) return body;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: body,
      ),
    );
  }
}

class _DockActionButton extends StatelessWidget {
  const _DockActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
