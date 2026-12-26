part of 'ordo_app.dart';

enum DesktopHudStatus { active, completed, partialError }

class DesktopHudProgressController extends ChangeNotifier {
  DesktopHudProgressController({
    required String title,
    required int total,
    required this.accentColor,
  })  : _initialTitle = title,
        _initialTotal = total;

  final Color accentColor;
  final String _initialTitle;
  final int _initialTotal;
  DesktopHudStatus _status = DesktopHudStatus.active;
  late String _title = _initialTitle;
  int _processed = 0;
  late int _total = _initialTotal;
  String? _terminalSubtitle;

  DesktopHudStatus get status => _status;
  String get title => _title;
  int get processed => _processed;
  int get total => _total;
  String? get terminalSubtitle => _terminalSubtitle;

  double? get progressValue {
    if (_total <= 0) return null;
    return (_processed / _total).clamp(0.0, 1.0);
  }

  String get activeCounterLabel {
    if (_total <= 0) return 'Working...';
    return '$_processed of $_total item${_total == 1 ? '' : 's'}';
  }

  void updateProgress(int processedCount, int totalCount, {String? title}) {
    _processed = processedCount;
    _total = totalCount;
    if (title != null) _title = title;
    notifyListeners();
  }

  void markCompleted({required String title, required String subtitle}) {
    _status = DesktopHudStatus.completed;
    _title = title;
    _processed = _total;
    _terminalSubtitle = subtitle;
    notifyListeners();
  }

  void markPartialError({required String title, required String subtitle}) {
    _status = DesktopHudStatus.partialError;
    _title = title;
    _terminalSubtitle = subtitle;
    notifyListeners();
  }
}

/// Centered frosted Liquid Glass Progress HUD for Delete / Apply / Undo
/// operations on Linux Desktop (`550ms` minimum active state, smooth
/// checkmark completion, or amber partial failure summary).
Future<T> showDesktopOperationHud<T>({
  required BuildContext context,
  required OrdoController appController,
  required String activeTitle,
  required int initialTotal,
  required Color accentColor,
  required Future<T> Function(DesktopHudProgressController hud) task,
  required void Function(T result, DesktopHudProgressController hud) onResult,
}) async {
  final hudController = DesktopHudProgressController(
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
    pageBuilder: (dialogCtx, _, _) => _DesktopGlassProgressHudOverlay<T>(
      appController: appController,
      hudController: hudController,
      task: task,
      onResult: onResult,
    ),
  );

  hudController.dispose();
  return result as T;
}

class _DesktopGlassProgressHudOverlay<T> extends StatefulWidget {
  const _DesktopGlassProgressHudOverlay({
    required this.appController,
    required this.hudController,
    required this.task,
    required this.onResult,
  });

  final OrdoController appController;
  final DesktopHudProgressController hudController;
  final Future<T> Function(DesktopHudProgressController hud) task;
  final void Function(T result, DesktopHudProgressController hud) onResult;

  @override
  State<_DesktopGlassProgressHudOverlay<T>> createState() =>
      _DesktopGlassProgressHudOverlayState<T>();
}

class _DesktopGlassProgressHudOverlayState<T>
    extends State<_DesktopGlassProgressHudOverlay<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _visibilityCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    reverseDuration: const Duration(milliseconds: 180),
  );

  bool _exiting = false;
  T? _taskResult;

  @override
  void initState() {
    super.initState();
    _visibilityCtrl.forward();
    unawaited(Future<void>.microtask(() {
      if (mounted) return _executeTaskSequence();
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
    final result = await widget.task(widget.hudController);
    _taskResult = result;

    const minActiveDisplay = Duration(milliseconds: 550);
    if (sw.elapsed < minActiveDisplay) {
      await Future<void>.delayed(minActiveDisplay - sw.elapsed);
    }
    if (!mounted) return;

    widget.onResult(result, widget.hudController);
    if (!mounted) return;

    if (widget.hudController.status == DesktopHudStatus.completed) {
      await Future<void>.delayed(const Duration(milliseconds: 850));
      if (!mounted) return;
      await _dismissWithExitAnimation(result);
    }
  }

  Future<void> _dismissWithExitAnimation(T result) async {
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
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);

    final opacityAnim = CurvedAnimation(
      parent: _visibilityCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeOutCubic,
    );

    return ListenableBuilder(
      listenable: widget.hudController,
      builder: (context, _) {
        final hud = widget.hudController;
        final isPartialError = hud.status == DesktopHudStatus.partialError;
        final cardScale = Tween<double>(
          begin: _exiting ? 0.94 : 0.92,
          end: 1.0,
        ).animate(opacityAnim);

        final hudSurfaceFill = reduceTransparency
            ? c.overlaySolidBg
            : (isDark
                ? const Color(0xBD181A22)
                : const Color(0xE8FFFFFF));

        final inner = Container(
          decoration: BoxDecoration(
            color: hudSurfaceFill,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.overlayBorder, width: 1),
            boxShadow: [c.overlayShadow],
          ),
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 44,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeOutCubic,
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale:
                          Tween<double>(begin: 0.65, end: 1.0).animate(anim),
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: switch (hud.status) {
                      DesktopHudStatus.active => CupertinoActivityIndicator(
                          key: const ValueKey('desk_hud_spinner'),
                          radius: 15,
                          color: c.primaryText,
                        ),
                      DesktopHudStatus.completed => Container(
                          key: const ValueKey('desk_hud_check'),
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.activeBg,
                          ),
                          child: Icon(
                            CupertinoIcons.check_mark,
                            size: 20,
                            color: c.activeFg,
                          ),
                        ),
                      DesktopHudStatus.partialError => Container(
                          key: const ValueKey('desk_hud_warn'),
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
                style: _MacTypography.title(isDark).copyWith(fontSize: 16),
              ),
              const SizedBox(height: 4),
              Text(
                hud.status == DesktopHudStatus.active
                    ? hud.activeCounterLabel
                    : (hud.terminalSubtitle ?? ''),
                textAlign: TextAlign.center,
                style: _MacTypography.secondary(isDark).copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (hud.status == DesktopHudStatus.active) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 4,
                    width: double.infinity,
                    child: LinearProgressIndicator(
                      value: hud.progressValue,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : Colors.black.withValues(alpha: 0.10),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        hud.accentColor,
                      ),
                    ),
                  ),
                ),
              ],
              if (isPartialError) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 38,
                  child: GlassButton.custom(
                    onTap: () {
                      final res = _taskResult;
                      if (res is T) {
                        unawaited(_dismissWithExitAnimation(res));
                      }
                    },
                    style: GlassButtonStyle.prominent,
                    tintColor: _kMacBlue,
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: _kMacBlue,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 11),
                    child: Text(
                      'Done',
                      style: _MacTypography.button(isDark, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

        final hudCard = reduceTransparency
            ? inner
            : ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: inner,
                ),
              );

        return PopScope(
          canPop: isPartialError,
          child: Material(
            type: MaterialType.transparency,
            child: DefaultTextStyle(
              style: _MacTypography.base(isDark),
              child: FadeTransition(
                opacity: opacityAnim,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black
                            .withValues(alpha: isDark ? 0.36 : 0.18),
                      ),
                    ),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: ScaleTransition(
                          scale: cardScale,
                          child: SizedBox(
                            width: 280,
                            child: hudCard,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
