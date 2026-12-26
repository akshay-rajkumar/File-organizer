part of 'ordo_mobile_app.dart';

enum IosHudStatus { active, completed, partialError }

class IosHudProgressController extends ChangeNotifier {
  IosHudProgressController({
    required String title,
    required int total,
    required this.accentColor,
  })  : _initialTitle = title,
        _initialTotal = total;

  final Color accentColor;
  final String _initialTitle;
  final int _initialTotal;
  IosHudStatus _status = IosHudStatus.active;
  late String _title = _initialTitle;
  int _processed = 0;
  late int _total = _initialTotal;
  String? _detailLabel;
  double? _explicitProgress;
  String? _terminalSubtitle;

  IosHudStatus get status => _status;
  String get title => _title;
  int get processed => _processed;
  int get total => _total;
  String? get terminalSubtitle => _terminalSubtitle;

  double? get progressValue {
    if (_explicitProgress != null) {
      return _explicitProgress!.clamp(0.0, 1.0);
    }
    if (_total <= 0) return null;
    return (_processed / _total).clamp(0.0, 1.0);
  }

  String get activeCounterLabel {
    if (_detailLabel != null && _detailLabel!.isNotEmpty) {
      return _detailLabel!;
    }
    if (_total <= 0) return 'Working...';
    return '$_processed of $_total item${_total == 1 ? '' : 's'}';
  }

  void updateProgress(int processedCount, int totalCount, {String? title}) {
    _processed = processedCount;
    _total = totalCount;
    _explicitProgress = null;
    _detailLabel = null;
    if (title != null) _title = title;
    notifyListeners();
  }

  void updateDetailedProgress({
    double? progress,
    String? title,
    String? detail,
  }) {
    if (progress != null) _explicitProgress = progress;
    if (title != null) _title = title;
    if (detail != null) _detailLabel = detail;
    notifyListeners();
  }

  void markCompleted({required String title, required String subtitle}) {
    _status = IosHudStatus.completed;
    _title = title;
    _processed = _total;
    _terminalSubtitle = subtitle;
    notifyListeners();
  }

  void markPartialError({required String title, required String subtitle}) {
    _status = IosHudStatus.partialError;
    _title = title;
    _terminalSubtitle = subtitle;
    notifyListeners();
  }
}

/// Shows a non-dismissible centered frosted iOS Liquid Glass Progress HUD,
/// enforces a minimum `550ms` active state, morphs into a drawn SF-style
/// checkmark (or amber warning with a `Done` button on partial failure), and
/// smoothly dismisses after `850ms`.
Future<T> showIosOperationHud<T>({
  required BuildContext context,
  required MobileController appController,
  required String activeTitle,
  required int initialTotal,
  required Color accentColor,
  required Future<T> Function(IosHudProgressController hud) task,
  required void Function(T result, IosHudProgressController hud) onResult,
  VoidCallback? onCancel,
}) async {
  final hudController = IosHudProgressController(
    title: activeTitle,
    total: initialTotal,
    accentColor: accentColor,
  );

  final result = await showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Progress HUD',
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (dialogCtx, _, _) => _IosGlassProgressHudOverlay<T>(
      appController: appController,
      hudController: hudController,
      task: task,
      onResult: onResult,
      onCancel: onCancel,
    ),
  );

  hudController.dispose();
  if (result == null && false is T) {
    return false as T;
  }
  return result as T;
}

class _IosGlassProgressHudOverlay<T> extends StatefulWidget {
  const _IosGlassProgressHudOverlay({
    required this.appController,
    required this.hudController,
    required this.task,
    required this.onResult,
    this.onCancel,
  });

  final MobileController appController;
  final IosHudProgressController hudController;
  final Future<T> Function(IosHudProgressController hud) task;
  final void Function(T result, IosHudProgressController hud) onResult;
  final VoidCallback? onCancel;

  @override
  State<_IosGlassProgressHudOverlay<T>> createState() =>
      _IosGlassProgressHudOverlayState<T>();
}

class _IosGlassProgressHudOverlayState<T>
    extends State<_IosGlassProgressHudOverlay<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _visibilityCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    reverseDuration: const Duration(milliseconds: 180),
  );

  bool _exiting = false;
  bool _cancelling = false;
  T? _taskResult;

  @override
  void initState() {
    super.initState();
    _visibilityCtrl.forward();
    unawaited(Future<void>.microtask(() {
      if (mounted) {
        return _executeTaskSequence();
      }
      return Future<void>.value();
    }));
  }

  @override
  void dispose() {
    _visibilityCtrl.dispose();
    super.dispose();
  }

  Future<void> _executeTaskSequence() async {
    final sw = Stopwatch()..start();
    T? result;
    Object? caughtError;
    try {
      result = await widget.task(widget.hudController);
      _taskResult = result;
    } catch (e) {
      caughtError = e;
    }

    // Prevent awkward 1-frame flickers on very small/fast batches.
    const minActiveDisplay = Duration(milliseconds: 550);
    if (sw.elapsed < minActiveDisplay) {
      await Future<void>.delayed(minActiveDisplay - sw.elapsed);
    }
    if (!mounted) return;

    if (caughtError != null) {
      widget.hudController.markPartialError(
        title: 'Operation Failed',
        subtitle: caughtError.toString(),
      );
    } else {
      widget.onResult(result as T, widget.hudController);
    }
    unawaited(HapticFeedback.mediumImpact());

    if (!mounted) return;
    if (widget.hudController.status == IosHudStatus.completed &&
        caughtError == null) {
      await Future<void>.delayed(const Duration(milliseconds: 850));
      if (!mounted) return;
      await _dismissWithExitAnimation(result as T);
    }
  }

  Future<void> _dismissWithExitAnimation(T? result) async {
    if (_exiting || !mounted) return;
    setState(() => _exiting = true);
    await _visibilityCtrl.reverse();
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.appController.isDarkMode;
    final reduceTransparency = widget.appController.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

    final opacityAnim = CurvedAnimation(
      parent: _visibilityCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeOutCubic,
    );

    return ListenableBuilder(
      listenable: widget.hudController,
      builder: (context, _) {
        final hud = widget.hudController;
        final isPartialError = hud.status == IosHudStatus.partialError;

        final cardScaleTween = Tween<double>(
          begin: _exiting ? 0.94 : 0.92,
          end: 1.0,
        ).animate(opacityAnim);

        final hudCardBody = _DirectionalSpecularRim(
          isDark: isDark,
          reduceTransparency: reduceTransparency,
          borderRadius: 26,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 44,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutBack,
                      switchOutCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: Tween<double>(begin: 0.6, end: 1.0)
                            .animate(anim),
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: switch (hud.status) {
                        IosHudStatus.active => CupertinoActivityIndicator(
                            key: const ValueKey('hud_spinner'),
                            radius: 16,
                            color: c.primaryText,
                          ),
                        IosHudStatus.completed => _AnimatedCheckmarkBadge(
                            key: const ValueKey('hud_check'),
                            isDark: isDark,
                          ),
                        IosHudStatus.partialError => Container(
                            key: const ValueKey('hud_warn'),
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.warningBg,
                            ),
                            child: Icon(
                              CupertinoIcons.exclamationmark_triangle_fill,
                              size: 20,
                              color: c.warningFg,
                            ),
                          ),
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  hud.title,
                  textAlign: TextAlign.center,
                  style: _IosTypography.title(isDark).copyWith(fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  hud.status == IosHudStatus.active
                      ? hud.activeCounterLabel
                      : (hud.terminalSubtitle ?? ''),
                  textAlign: TextAlign.center,
                  style: _IosTypography.secondary(isDark).copyWith(
                    fontSize: 13,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (hud.status == IosHudStatus.active) ...[
                  const SizedBox(height: 14),
                  _IosThinLinearProgressBar(
                    progress: hud.progressValue,
                    accentColor: hud.accentColor,
                    trackColor: c.hairlineDivider,
                  ),
                  if (widget.onCancel != null) ...[
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: _cancelling
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              setState(() => _cancelling = true);
                              widget.hudController.updateDetailedProgress(
                                detail: 'Cancelling...',
                              );
                              widget.onCancel!();
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        decoration: ShapeDecoration(
                          color: c.inputFill,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          _cancelling ? 'Cancelling...' : 'Cancel',
                          style: _IosTypography.button(
                            isDark,
                            fontSize: 12.5,
                            color: c.secondaryText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
                if (isPartialError) ...[
                  const SizedBox(height: 14),
                  GestureDetector(
                    onTap: () => _dismissWithExitAnimation(_taskResult),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      decoration: ShapeDecoration(
                        color: c.accentBlue,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        'Done',
                        style: _IosTypography.button(
                          isDark,
                          fontSize: 13.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );

        final hudCard = SizedBox(
          width: 224,
          child: reduceTransparency
              ? Container(
                  decoration: ShapeDecoration(
                    color: c.overlaySolidBg,
                    shape: ContinuousRectangleBorder(
                      borderRadius: BorderRadius.circular(52),
                    ),
                    shadows: [c.overlayShadow],
                  ),
                  child: hudCardBody,
                )
              : DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [c.overlayShadow],
                  ),
                  child: GlassContainer(
                    useOwnLayer: true,
                    quality: GlassQuality.premium,
                    settings: c.overlaySettings,
                    allowElevation: false,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 26),
                    clipBehavior: Clip.antiAlias,
                    child: hudCardBody,
                  ),
                ),
        );

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && isPartialError && _taskResult != null) {
              unawaited(_dismissWithExitAnimation(_taskResult as T));
            }
          },
          child: DefaultTextStyle(
            style: _IosTypography.base(isDark),
            child: Stack(
              fit: StackFit.expand,
              children: [
                FadeTransition(
                  opacity: opacityAnim,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.18),
                  ),
                ),
                Center(
                  child: FadeTransition(
                    opacity: opacityAnim,
                    child: ScaleTransition(
                      scale: cardScaleTween,
                      child: hudCard,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _IosThinLinearProgressBar extends StatelessWidget {
  const _IosThinLinearProgressBar({
    required this.progress,
    required this.accentColor,
    required this.trackColor,
  });

  final double? progress;
  final Color accentColor;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final target = (progress ?? 0.25).clamp(0.08, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Container(
        height: 3.0,
        width: double.infinity,
        color: trackColor,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.08, end: target),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value,
            child: ColoredBox(color: accentColor),
          ),
        ),
      ),
    );
  }
}

class _AnimatedCheckmarkBadge extends StatefulWidget {
  const _AnimatedCheckmarkBadge({super.key, required this.isDark});

  final bool isDark;

  @override
  State<_AnimatedCheckmarkBadge> createState() =>
      _AnimatedCheckmarkBadgeState();
}

class _AnimatedCheckmarkBadgeState extends State<_AnimatedCheckmarkBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _strokeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  )..forward();

  @override
  void dispose() {
    _strokeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final green = widget.isDark
        ? const Color(0xFF30D158)
        : const Color(0xFF34C759);

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: green,
        boxShadow: [
          BoxShadow(
            color: green.withValues(alpha: 0.38),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: AnimatedBuilder(
        animation: _strokeCtrl,
        builder: (context, _) => CustomPaint(
          painter: _CheckmarkStrokePainter(
            progress: Curves.easeOutCubic.transform(_strokeCtrl.value),
          ),
        ),
      ),
    );
  }
}

class _CheckmarkStrokePainter extends CustomPainter {
  const _CheckmarkStrokePainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.52)
      ..lineTo(size.width * 0.43, size.height * 0.68)
      ..lineTo(size.width * 0.74, size.height * 0.34);

    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress);

    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(drawn, paint);
  }

  @override
  bool shouldRepaint(_CheckmarkStrokePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Paints a crisp top-light directional specular highlight gradient around
/// floating Liquid Glass pills, docks, and HUD squircles.
class _DirectionalSpecularRim extends StatelessWidget {
  const _DirectionalSpecularRim({
    required this.isDark,
    required this.reduceTransparency,
    required this.borderRadius,
    required this.child,
  });

  final bool isDark;
  final bool reduceTransparency;
  final double borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _SpecularRimPainter(
        isDark: isDark,
        reduceTransparency: reduceTransparency,
        borderRadius: borderRadius,
      ),
      child: child,
    );
  }
}

class _SpecularRimPainter extends CustomPainter {
  const _SpecularRimPainter({
    required this.isDark,
    required this.reduceTransparency,
    required this.borderRadius,
  });

  final bool isDark;
  final bool reduceTransparency;
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(borderRadius),
    );

    final topColor = reduceTransparency
        ? (isDark
            ? Colors.white.withValues(alpha: 0.12)
            : Colors.black.withValues(alpha: 0.08))
        : (isDark
            ? Colors.white.withValues(alpha: 0.28)
            : Colors.white.withValues(alpha: 0.85));

    final bottomColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.08);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_SpecularRimPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.reduceTransparency != reduceTransparency ||
      oldDelegate.borderRadius != borderRadius;
}
