part of 'ordo_mobile_app.dart';

ImageProvider _buildSwipeCardImageProvider(
  String path, {
  int maxDim = 1440,
}) =>
    ResizeImage(
      FileImage(File(path)),
      width: maxDim,
      height: maxDim,
      policy: ResizeImagePolicy.fit,
    );

Future<void> launchSwipeCleanSession({
  required BuildContext context,
  required MobileController controller,
  required CleanerController cleaner,
  required String title,
  required List<SwipePhotoItem> items,
  bool persistCheckpoints = true,
}) {
  // Custom non-swipe-back route so horizontal drags never compete with Cupertino edge-back.
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (_, _, _) => _SwipeCleanScreen(
        controller: controller,
        cleaner: cleaner,
        title: title,
        items: items,
        persistCheckpoints: persistCheckpoints,
      ),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class _ExitingCardEntry {
  const _ExitingCardEntry({
    required this.id,
    required this.item,
    required this.startOffset,
    required this.endOffset,
    required this.startAngle,
    required this.decision,
  });

  final int id;
  final SwipePhotoItem item;
  final Offset startOffset;
  final Offset endOffset;
  final double startAngle;
  final SwipeDecision decision;
}

class _SwipeCleanScreen extends StatefulWidget {
  const _SwipeCleanScreen({
    required this.controller,
    required this.cleaner,
    required this.title,
    required this.items,
    this.persistCheckpoints = true,
  });

  final MobileController controller;
  final CleanerController cleaner;
  final String title;
  final List<SwipePhotoItem> items;
  final bool persistCheckpoints;

  @override
  State<_SwipeCleanScreen> createState() => _SwipeCleanScreenState();
}

class _SwipeCleanScreenState extends State<_SwipeCleanScreen>
    with TickerProviderStateMixin {
  late final SwipeSessionController _session = SwipeSessionController(
    items: widget.items,
    onKeepCheckpoint: widget.persistCheckpoints
        ? widget.cleaner.markSwipePhotoReviewed
        : null,
    onUnkeepCheckpoint: widget.persistCheckpoints
        ? widget.cleaner.unmarkSwipePhotoReviewed
        : null,
  );

  late final AnimationController _snapCtrl =
      AnimationController.unbounded(vsync: this);
  late final AnimationController _rewindCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  final GlobalKey _cardStackKey = GlobalKey();
  final List<_ExitingCardEntry> _exitingCards = <_ExitingCardEntry>[];
  int _nextExitingId = 0;

  Offset _dragOffset = Offset.zero;
  Offset _snapStartOffset = Offset.zero;
  Offset _rewindStartOffset = Offset.zero;
  bool _crossedThreshold = false;
  bool _didPrecacheInitial = false;

  int? _activePointerId;
  Offset _pointerDownPos = Offset.zero;
  DateTime _pointerDownAt = DateTime.fromMillisecondsSinceEpoch(0);
  double _totalPointerTravel = 0.0;
  bool _trackingDrag = false;
  VelocityTracker? _velocityTracker;
  double _lastExclusionScreenW = -1;

  @override
  void initState() {
    super.initState();
    _snapCtrl.addListener(_onSnapTick);
    _rewindCtrl.addListener(_onRewindTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncGestureExclusionRects();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didPrecacheInitial) {
      _didPrecacheInitial = true;
      _precacheUpcomingCards();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncGestureExclusionRects();
    });
  }

  @override
  void dispose() {
    _snapCtrl.dispose();
    _rewindCtrl.dispose();
    unawaited(widget.cleaner.updateSwipeGestureExclusionRects(const []));
    super.dispose();
  }

  void _syncGestureExclusionRects() {
    if (!mounted) return;
    final screenW = MediaQuery.sizeOf(context).width;
    if ((screenW - _lastExclusionScreenW).abs() < 1.0) return;
    final renderBox =
        _cardStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;
    _lastExclusionScreenW = screenW;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final topLeft = renderBox.localToGlobal(Offset.zero);
    final size = renderBox.size;
    final leftBandW = (48.0 * dpr).round();
    final fullW = (screenW * dpr).round();
    final topPx = (topLeft.dy * dpr).round();
    final bottomPx = ((topLeft.dy + size.height) * dpr).round();
    unawaited(
      widget.cleaner.updateSwipeGestureExclusionRects([
        (left: 0, top: topPx, right: leftBandW, bottom: bottomPx),
        (
          left: (fullW - leftBandW).clamp(0, fullW),
          top: topPx,
          right: fullW,
          bottom: bottomPx,
        ),
      ]),
    );
  }

  void _precacheUpcomingCards() {
    if (!mounted) return;
    final deck = _session.deck;
    final idx = _session.currentIndex;
    final maxDim = widget.cleaner.swipeImageMaxDimension;
    for (var offset = 1; offset <= 2; offset++) {
      final targetIdx = idx + offset;
      if (targetIdx < deck.length) {
        final file = File(deck[targetIdx].path);
        if (!file.existsSync()) continue;
        final provider = _buildSwipeCardImageProvider(
          file.path,
          maxDim: maxDim,
        );
        unawaited(
          precacheImage(
            provider,
            context,
            onError: (_, _) {},
          ).catchError((_) {}),
        );
      }
    }
  }

  void _onSnapTick() {
    if (!mounted) return;
    final t = _snapCtrl.value;
    setState(() {
      _dragOffset = Offset.lerp(_snapStartOffset, Offset.zero, t)!;
    });
  }

  void _onRewindTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_rewindCtrl.value);
    setState(() {
      _dragOffset = Offset.lerp(_rewindStartOffset, Offset.zero, t)!;
    });
  }

  double get _commitThresholdPx {
    final w = MediaQuery.sizeOf(context).width;
    return w * 0.20;
  }

  void _onCardPointerDown(PointerDownEvent event) {
    if (_session.isFinished) return;
    _snapCtrl.stop();
    _rewindCtrl.stop();
    _activePointerId = event.pointer;
    _pointerDownPos = event.position;
    _pointerDownAt = DateTime.now();
    _totalPointerTravel = 0.0;
    _trackingDrag = false;
    _crossedThreshold = false;
    _velocityTracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  void _onCardPointerMove(PointerMoveEvent event) {
    if (_activePointerId != event.pointer || _session.isFinished) return;
    _totalPointerTravel += event.delta.distance;
    _velocityTracker?.addPosition(event.timeStamp, event.position);

    final dxFromDown = event.position.dx - _pointerDownPos.dx;
    final dyFromDown = event.position.dy - _pointerDownPos.dy;
    if (!_trackingDrag) {
      if (dxFromDown.abs() >= 4.0 ||
          (dxFromDown.abs() + dyFromDown.abs()) >= 6.0) {
        _trackingDrag = true;
      } else {
        return;
      }
    }

    final next = _dragOffset + event.delta;
    final nowCrossed = next.dx.abs() >= _commitThresholdPx;
    if (nowCrossed && !_crossedThreshold) {
      HapticFeedback.lightImpact();
    }
    _crossedThreshold = nowCrossed;
    setState(() {
      _dragOffset = next;
    });
  }

  void _onCardPointerUp(PointerUpEvent event, SwipePhotoItem currentItem) {
    if (_activePointerId != event.pointer) return;
    _activePointerId = null;
    _velocityTracker?.addPosition(event.timeStamp, event.position);
    final vx = _velocityTracker?.getVelocity().pixelsPerSecond.dx ?? 0.0;
    _velocityTracker = null;

    if (!_trackingDrag) {
      final elapsedMs = DateTime.now().difference(_pointerDownAt).inMilliseconds;
      if (_totalPointerTravel < 10.0 && elapsedMs < 280) {
        _dragOffset = Offset.zero;
        _openLightbox(currentItem);
      } else if (_dragOffset != Offset.zero) {
        _animateSnapBack(0);
      }
      return;
    }

    _trackingDrag = false;
    final threshold = _commitThresholdPx;
    if (_dragOffset.dx >= threshold || (vx >= 380 && _dragOffset.dx >= 18.0)) {
      _commitSwipeDecision(SwipeDecision.keep, velocityX: vx);
    } else if (_dragOffset.dx <= -threshold ||
        (vx <= -380 && _dragOffset.dx <= -18.0)) {
      _commitSwipeDecision(SwipeDecision.trash, velocityX: vx);
    } else {
      _animateSnapBack(vx);
    }
  }

  void _onCardPointerCancel(PointerCancelEvent event) {
    if (_activePointerId != event.pointer) return;
    _activePointerId = null;
    _trackingDrag = false;
    _crossedThreshold = false;
    _velocityTracker = null;
    _animateSnapBack(0);
  }

  void _animateSnapBack(double velocityX) {
    if (_dragOffset == Offset.zero) return;
    _snapStartOffset = _dragOffset;
    _crossedThreshold = false;
    final normVel = (velocityX / 1000.0).clamp(-4.0, 4.0);
    const spring = SpringDescription(mass: 1.0, stiffness: 460.0, damping: 30.0);
    final sim = SpringSimulation(spring, 0.0, 1.0, normVel);
    _snapCtrl.animateWith(sim);
  }

  void _commitSwipeDecision(SwipeDecision decision, {double velocityX = 0}) {
    if (_session.isFinished) return;
    final item = decision == SwipeDecision.keep
        ? _session.swipeRight()
        : _session.swipeLeft();
    if (item == null) return;

    final screenW = MediaQuery.sizeOf(context).width;
    final startOffset = _dragOffset;
    final startAngle = (startOffset.dx / screenW) * (12 * math.pi / 180);
    final extraDriftY = (velocityX.abs() / 30).clamp(16.0, 48.0);
    final endOffset = Offset(
      decision == SwipeDecision.keep ? screenW * 1.35 : -screenW * 1.35,
      startOffset.dy + extraDriftY,
    );

    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _exitingCards.add(
        _ExitingCardEntry(
          id: _nextExitingId++,
          item: item,
          startOffset: startOffset,
          endOffset: endOffset,
          startAngle: startAngle,
          decision: decision,
        ),
      );
      _dragOffset = Offset.zero;
      _crossedThreshold = false;
    });
    _precacheUpcomingCards();
  }

  void _handleRewind() {
    if (_session.undoStack.isEmpty) return;
    _snapCtrl.stop();
    _rewindCtrl.stop();
    HapticFeedback.selectionClick();
    final w = MediaQuery.sizeOf(context).width;

    final restored = _session.rewind();
    if (restored == null) return;

    _rewindStartOffset = Offset(
      restored.decision == SwipeDecision.keep ? w * 1.15 : -w * 1.15,
      -12,
    );
    setState(() {
      _dragOffset = _rewindStartOffset;
      _crossedThreshold = false;
    });
    _rewindCtrl.forward(from: 0.0);
  }

  Future<void> _openTrashReview() async {
    HapticFeedback.selectionClick();
    await showSwipeTrashReviewSheet(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      session: _session,
    );
    if (mounted) setState(() {});
  }

  void _openItemDetails(SwipePhotoItem item) {
    HapticFeedback.selectionClick();
    _showFileDetailsSheet(
      context: context,
      controller: widget.controller,
      operation: MoveOperation(
        sourcePath: item.path,
        destinationPath: item.path,
        category: item.albumName,
        action: OperationAction.skip,
        reason: 'Swipe Clean review (${item.albumName})',
        usedAi: false,
      ),
      targetDirectory: p.dirname(item.path),
      onDeleted: () {
        unawaited(widget.cleaner.recordExternalDeletedPaths({item.path}));
        if (!mounted) return;
        setState(() {
          _session.markDeleted({item.path});
        });
      },
    );
  }

  void _openLightbox(SwipePhotoItem item) {
    HapticFeedback.selectionClick();
    final pool =
        _session.deck.map((e) => e.toCleanableItem()).toList(growable: false);
    final idx = _session.deck.indexWhere((e) => e.path == item.path);
    showUnifiedMediaPreviewLightbox(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: pool,
      initialIndex: idx < 0 ? 0 : idx,
      isSelectedOverride: (path) =>
          _session.trashQueue.any((e) => e.path == path),
      onItemDeleted: (deletedItem) {
        if (!mounted) return;
        setState(() {
          _session.markDeleted({deletedItem.path});
        });
      },
    );
  }

  Future<void> _handleBackAttempt() async {
    if (_session.trashQueue.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final queuedCount = _session.trashQueue.length;
    final queuedSize = CleanerController.formatBytes(_session.trashQueueBytes);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Trash Queue Has ${CleanerController.pluralize(queuedCount, 'Photo')}',
      message:
          'You have ${CleanerController.pluralize(queuedCount, 'photo')} ($queuedSize) queued for deletion. Review & delete now or discard the queue?',
      actions: [
        GlassDialogAction(
          label: 'Keep Swiping',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Discard Queue & Exit',
          isDestructive: true,
          onPressed: () {
            Navigator.of(context).pop();
            if (mounted) Navigator.of(context).pop();
          },
        ),
        GlassDialogAction(
          label: 'Review & Delete',
          isPrimary: true,
          onPressed: () async {
            Navigator.of(context).pop();
            await _openTrashReview();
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
    final safePad = MediaQuery.paddingOf(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final currentItem = _session.currentItem;
    final deck = _session.deck;
    final curIdx = _session.currentIndex;

    final trashCount = _session.trashQueue.length;
    final trashBytes = _session.trashQueueBytes;
    final dragRatio = (_dragOffset.dx.abs() / (screenW * 0.20)).clamp(0.0, 1.0);

    return PopScope(
      canPop: _session.trashQueue.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_handleBackAttempt());
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: _IosAmbientBackground(
                isDark: isDark,
                reduceTransparency: reduceTransparency,
              ),
            ),
            Column(
              children: [
                // Top Floating Glass Bar
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    safePad.top + 8,
                    16,
                    10,
                  ),
                  child: Row(
                    children: [
                      _IosCircleIconButton(
                        icon: CupertinoIcons.chevron_back,
                        isDark: isDark,
                        onPressed: _handleBackAttempt,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _IosTypography.title(isDark)
                                  .copyWith(fontSize: 17),
                            ),
                            Text(
                              _session.isFinished
                                  ? '${deck.length} of ${deck.length} reviewed'
                                  : '${curIdx + 1} of ${deck.length}',
                              style: _IosTypography.secondary(isDark).copyWith(
                                fontSize: 12,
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
                        onTap: _openTrashReview,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: ShapeDecoration(
                            color: trashCount > 0
                                ? c.destructiveRed.withValues(alpha: 0.18)
                                : c.cardSurface,
                            shape: const StadiumBorder(),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.trash,
                                size: 15,
                                color: trashCount > 0
                                    ? c.destructiveRed
                                    : c.secondaryText,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                trashCount > 0
                                    ? '$trashCount · ${CleanerController.formatBytes(trashBytes)}'
                                    : '0',
                                style: _IosTypography.button(
                                  isDark,
                                  fontSize: 12.5,
                                  color: trashCount > 0
                                      ? c.destructiveRed
                                      : c.secondaryText,
                                ).copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Center Card Stack / Summary (responsive maxWidth for tablets/foldables)
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        key: _cardStackKey,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                        child: Stack(
                          fit: StackFit.expand,
                          alignment: Alignment.center,
                          children: [
                            if (_session.isFinished)
                              _SwipeCompletionCard(
                                keptCount: _session.keptPaths.length,
                                trashCount: trashCount,
                                trashBytes: trashBytes,
                                isDark: isDark,
                                reduceTransparency: reduceTransparency,
                                onReviewTrash: _openTrashReview,
                                onRewind: _session.undoStack.isNotEmpty
                                    ? _handleRewind
                                    : null,
                                onDone: () => Navigator.of(context).pop(),
                              )
                            else ...[
                              for (var layer = 2; layer >= 0; layer--)
                                if (curIdx + layer < deck.length)
                                  _buildStackCard(
                                    item: deck[curIdx + layer],
                                    layer: layer,
                                    dragRatio: dragRatio,
                                    screenW: screenW,
                                    isDark: isDark,
                                  ),
                            ],
                            for (final exiting in _exitingCards)
                              _ExitingCardOverlay(
                                key: ValueKey('exit_${exiting.id}'),
                                entry: exiting,
                                isDark: isDark,
                                imageMaxDim:
                                    widget.cleaner.swipeImageMaxDimension,
                                onCompleted: () {
                                  if (!mounted) return;
                                  setState(() {
                                    _exitingCards.removeWhere(
                                      (e) => e.id == exiting.id,
                                    );
                                  });
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Bottom Liquid Glass Action Dock
                if (!_session.isFinished && currentItem != null)
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          24,
                          4,
                          24,
                          safePad.bottom +
                              (MediaQuery.sizeOf(context).height < 580 ? 8 : 18),
                        ),
                        child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _SwipeActionCircleButton(
                          icon: CupertinoIcons.arrow_uturn_left,
                          size: 48,
                          iconSize: 20,
                          color: _session.undoStack.isEmpty
                              ? c.tertiaryText
                              : const Color(0xFFFF9F0A),
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          enabled: _session.undoStack.isNotEmpty,
                          semanticLabel: 'Rewind',
                          onTap: _handleRewind,
                        ),
                        _SwipeActionCircleButton(
                          icon: CupertinoIcons.xmark,
                          size: 62,
                          iconSize: 26,
                          color: c.destructiveRed,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          enabled: true,
                          semanticLabel: 'Trash photo',
                          onTap: () => _commitSwipeDecision(SwipeDecision.trash),
                        ),
                        _SwipeActionCircleButton(
                          icon: CupertinoIcons.info,
                          size: 48,
                          iconSize: 20,
                          color: c.primaryText,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          enabled: true,
                          semanticLabel: 'Details',
                          onTap: () => _openItemDetails(currentItem),
                        ),
                        _SwipeActionCircleButton(
                          icon: CupertinoIcons.checkmark,
                          size: 62,
                          iconSize: 26,
                          color: const Color(0xFF30D158),
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          enabled: true,
                          semanticLabel: 'Keep photo',
                          onTap: () => _commitSwipeDecision(SwipeDecision.keep),
                        ),
                      ],
                    ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStackCard({
    required SwipePhotoItem item,
    required int layer,
    required double dragRatio,
    required double screenW,
    required bool isDark,
  }) {
    final isTop = layer == 0;
    final scale = isTop
        ? 1.0
        : (layer == 1
            ? (0.94 + (0.06 * dragRatio))
            : (0.89 + (0.05 * dragRatio)));
    final verticalOffset = isTop
        ? 0.0
        : (layer == 1 ? (14.0 * (1.0 - dragRatio)) : (26.0 * (1.0 - dragRatio)));
    final angle = isTop
        ? (_dragOffset.dx / screenW) * (12 * math.pi / 180)
        : 0.0;

    final cardBody = RepaintBoundary(
      key: ValueKey(item.path),
      child: _SwipePhotoCard(
        item: item,
        isDark: isDark,
        dragDx: isTop ? _dragOffset.dx : 0.0,
        dragRatio: isTop ? dragRatio : 0.0,
        imageMaxDim: widget.cleaner.swipeImageMaxDimension,
      ),
    );

    if (!isTop) {
      return IgnorePointer(
        child: Transform.translate(
          offset: Offset(0, verticalOffset),
          child: Transform.scale(scale: scale, child: cardBody),
        ),
      );
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onCardPointerDown,
      onPointerMove: _onCardPointerMove,
      onPointerUp: (e) => _onCardPointerUp(e, item),
      onPointerCancel: _onCardPointerCancel,
      child: Transform.translate(
        offset: _dragOffset,
        child: Transform.rotate(
          angle: angle,
          child: cardBody,
        ),
      ),
    );
  }
}

class _ExitingCardOverlay extends StatefulWidget {
  const _ExitingCardOverlay({
    super.key,
    required this.entry,
    required this.isDark,
    required this.imageMaxDim,
    required this.onCompleted,
  });

  final _ExitingCardEntry entry;
  final bool isDark;
  final int imageMaxDim;
  final VoidCallback onCompleted;

  @override
  State<_ExitingCardOverlay> createState() => _ExitingCardOverlayState();
}

class _ExitingCardOverlayState extends State<_ExitingCardOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.forward().whenComplete(widget.onCompleted);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final endAngle =
        widget.entry.decision == SwipeDecision.keep ? 0.22 : -0.22;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) {
          final t = Curves.easeOutCubic.transform(_ctrl.value);
          final offset = Offset.lerp(
            widget.entry.startOffset,
            widget.entry.endOffset,
            t,
          )!;
          final angle =
              widget.entry.startAngle + (endAngle - widget.entry.startAngle) * t;
          return Opacity(
            opacity: (1.0 - (t * 0.15)).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: offset,
              child: Transform.rotate(angle: angle, child: child),
            ),
          );
        },
        child: _SwipePhotoCard(
          item: widget.entry.item,
          isDark: widget.isDark,
          dragDx: widget.entry.decision == SwipeDecision.keep ? 120.0 : -120.0,
          dragRatio: 1.0,
          imageMaxDim: widget.imageMaxDim,
        ),
      ),
    );
  }
}

class _SwipePhotoCard extends StatelessWidget {
  const _SwipePhotoCard({
    required this.item,
    required this.isDark,
    required this.dragDx,
    required this.dragRatio,
    this.imageMaxDim = 1440,
  });

  final SwipePhotoItem item;
  final bool isDark;
  final double dragDx;
  final double dragRatio;
  final int imageMaxDim;

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    final local = item.modifiedAt.toLocal();
    final dateStr = '${_months[(local.month - 1).clamp(0, 11)]} ${local.day}';
    final isRight = dragDx > 8;
    final isLeft = dragDx < -8;

    final canvasColor =
        isDark ? const Color(0xFF0C0F14) : const Color(0xFFE9EDF4);
    final footerBg =
        isDark ? const Color(0xFF131720) : const Color(0xFFF6F8FC);

    return Container(
        decoration: ShapeDecoration(
          color: canvasColor,
          shape: ContinuousRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.black.withValues(alpha: 0.08),
              width: 0.85,
            ),
          ),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Center(
                        child: Image(
                          image: _buildSwipeCardImageProvider(
                            item.path,
                            maxDim: imageMaxDim,
                          ),
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => Center(
                            child: Icon(
                              CupertinoIcons.photo,
                              size: 56,
                              color: c.iconMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: footerBg,
                      border: Border(
                        top: BorderSide(color: c.hairlineDivider, width: 0.75),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
                    child: Text(
                      '$dateStr · ${CleanerController.formatBytes(item.sizeBytes)} · ${item.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: c.primaryText,
                        decoration: TextDecoration.none,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),

              // Directional glow tint
              if ((isRight || isLeft) && dragRatio > 0.02)
                ColoredBox(
                  color: (isRight
                          ? const Color(0xFF30D158)
                          : const Color(0xFFFF453A))
                      .withValues(alpha: 0.22 * dragRatio),
                ),

              // KEEP / DELETE directional frosted stamps
              if (isRight && dragRatio > 0.06)
                Positioned(
                  top: 28,
                  left: 24,
                  child: Opacity(
                    opacity: dragRatio,
                    child: Transform.scale(
                      scale: 0.7 + (0.3 * dragRatio),
                      child: Transform.rotate(
                        angle: -0.22,
                        child: _SwipeStampBadge(
                          label: 'KEEP',
                          color: const Color(0xFF30D158),
                        ),
                      ),
                    ),
                  ),
                ),
              if (isLeft && dragRatio > 0.06)
                Positioned(
                  top: 28,
                  right: 24,
                  child: Opacity(
                    opacity: dragRatio,
                    child: Transform.scale(
                      scale: 0.7 + (0.3 * dragRatio),
                      child: Transform.rotate(
                        angle: 0.22,
                        child: _SwipeStampBadge(
                          label: 'DELETE',
                          color: const Color(0xFFFF453A),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
  }
}

class _SwipeStampBadge extends StatelessWidget {
  const _SwipeStampBadge({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 2.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
          color: color,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _SwipeActionCircleButton extends StatelessWidget {
  const _SwipeActionCircleButton({
    required this.icon,
    required this.size,
    required this.iconSize,
    required this.color,
    required this.isDark,
    required this.reduceTransparency,
    required this.enabled,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final double size;
  final double iconSize;
  final Color color;
  final bool isDark;
  final bool reduceTransparency;
  final bool enabled;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.cardSurface,
            border: Border.all(color: c.overlayBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.12),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(icon, size: iconSize, color: color),
        ),
      ),
    );
  }
}

class _SwipeCompletionCard extends StatelessWidget {
  const _SwipeCompletionCard({
    required this.keptCount,
    required this.trashCount,
    required this.trashBytes,
    required this.isDark,
    required this.reduceTransparency,
    required this.onReviewTrash,
    required this.onDone,
    this.onRewind,
  });

  final int keptCount;
  final int trashCount;
  final int trashBytes;
  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onReviewTrash;
  final VoidCallback? onRewind;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: ShapeDecoration(
          color: c.cardSurface,
          shape: ContinuousRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: BorderSide(color: c.overlayBorder, width: 1),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF30D158).withValues(alpha: 0.16),
              ),
              child: const Icon(
                CupertinoIcons.checkmark_alt,
                size: 28,
                color: Color(0xFF30D158),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'All Caught Up!',
              style: _IosTypography.title(isDark).copyWith(fontSize: 22),
            ),
            const SizedBox(height: 6),
            Text(
              'Kept $keptCount · Queued $trashCount (${CleanerController.formatBytes(trashBytes)})',
              style: _IosTypography.secondary(isDark).copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 22),
            if (trashCount > 0)
              _IosPrimarySquircleButton(
                label:
                    'Review & Delete $trashCount Photo${trashCount == 1 ? '' : 's'} (${CleanerController.formatBytes(trashBytes)})',
                icon: CupertinoIcons.trash_fill,
                height: 50,
                isDark: isDark,
                reduceTransparency: reduceTransparency,
                backgroundColor: c.destructiveRed,
                insideSolidCard: true,
                onTap: onReviewTrash,
              )
            else
              _IosPrimarySquircleButton(
                label: 'Back to Albums',
                height: 50,
                isDark: isDark,
                reduceTransparency: reduceTransparency,
                backgroundColor: c.accentBlue,
                insideSolidCard: true,
                onTap: onDone,
              ),
            if (onRewind != null) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: onRewind,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    'Rewind Last Card',
                    style: _IosTypography.button(
                      isDark,
                      color: c.accentBlue,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
