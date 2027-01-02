import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_android/ordo_android.dart';
import 'package:ordo_core/ordo_core.dart';

import 'package:video_player/video_player.dart';

import '../constants/privacy_policy.dart';
import '../controllers/cleaner_controller.dart';
import '../controllers/mobile_controller.dart';

part 'app_media_cleaner_sheet.dart';
part 'clean_tab.dart';
part 'file_details_sheet.dart';
part 'folder_space_analyzer_page.dart';
part 'ios_progress_hud.dart';
part 'media_compressor_sheet.dart';
part 'photo_quality_sheet.dart';
part 'redundant_archive_sheet.dart';
part 'rename_preferences_screen.dart';
part 'screenshot_cleaner_sheet.dart';
part 'smart_rename_review_screen.dart';
part 'smart_rename_sheet.dart';
part 'swipe_album_picker_sheet.dart';
part 'swipe_clean_screen.dart';
part 'swipe_trash_review_sheet.dart';
part 'unified_media_grid.dart';
part 'unified_media_lightbox.dart';

const List<String> _kUiFontFallback = [
  'Inter',
  'SF Pro Display',
  'SF Pro Text',
  'sans-serif',
];

const List<String> _kMonoFontFallback = [
  'JetBrains Mono',
  'monospace',
];

const Color _kIosBlueDark = Color(0xFF0A84FF);
const Color _kIosBlueLight = Color(0xFF007AFF);
const Color _kIosAmber = Color(0xFFFF9F0A);

class _IosColors {
  const _IosColors(this.isDark, {this.reduceTransparency = false});

  final bool isDark;
  final bool reduceTransparency;

  Color get accentBlue => isDark ? _kIosBlueDark : _kIosBlueLight;

  Color get primaryText =>
      isDark ? const Color(0xFFF5F5F7) : const Color(0xFF1D1D1F);

  Color get secondaryText => isDark
      ? Colors.white.withValues(alpha: 0.64)
      : const Color(0xFF6E6E73);

  Color get tertiaryText => isDark
      ? Colors.white.withValues(alpha: 0.46)
      : Colors.black.withValues(alpha: 0.45);

  Color get monoText =>
      isDark ? Colors.white.withValues(alpha: 0.86) : const Color(0xFF2C2C2E);

  Color get cardSurface => reduceTransparency
      ? (isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF))
      : (isDark ? const Color(0xD61C1C1E) : const Color(0xEBFFFFFF));

  Color get cardBorder => isDark
      ? Colors.white.withValues(alpha: 0.11)
      : Colors.black.withValues(alpha: 0.07);

  Color get specularHighlight => isDark
      ? Colors.white.withValues(alpha: 0.18)
      : Colors.white.withValues(alpha: 0.78);

  Color get hairlineDivider => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.07);

  Color get inputFill => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : const Color(0xFFEFEFF4);

  Color get iconPrimary =>
      isDark ? const Color(0xFFF5F5F7) : const Color(0xFF1D1D1F);

  Color get iconMuted => isDark
      ? Colors.white.withValues(alpha: 0.58)
      : const Color(0xFF5A5A5F);

  Color get iconButtonBg => isDark
      ? Colors.white.withValues(alpha: 0.09)
      : Colors.black.withValues(alpha: 0.06);

  Color get iconButtonBorder => isDark
      ? Colors.white.withValues(alpha: 0.09)
      : Colors.black.withValues(alpha: 0.08);

  Color get iconButtonFg => isDark
      ? Colors.white.withValues(alpha: 0.80)
      : const Color(0xFF3A3A3C);

  Color get destructiveRed =>
      isDark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30);

  Color get overlaySolidBg =>
      isDark ? const Color(0xFF2C2C2E) : const Color(0xFFFFFFFF);

  Color get appBarFrostTint =>
      isDark ? const Color(0xCC0D1017) : const Color(0xE0F3F5FA);

  Color get appBarSolidBg =>
      isDark ? const Color(0xFF14161B) : const Color(0xFFF6F7FA);

  Color get overlayFrostedGlassTint =>
      isDark ? const Color(0x781E212B) : const Color(0xDCFFFFFF);

  Color? get menuOpaqueColor => reduceTransparency ? overlaySolidBg : null;

  Color get solidButtonFill =>
      isDark ? const Color(0xFF2C2C2E) : Colors.white;

  GlassSurfaceStyle get floatingSurfaceStyle =>
      reduceTransparency ? GlassSurfaceStyle.solid : GlassSurfaceStyle.glass;

  Color get overlayBorder => isDark
      ? Colors.white.withValues(alpha: 0.14)
      : Colors.black.withValues(alpha: 0.09);

  BoxShadow get overlayShadow => BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
        blurRadius: 28,
        offset: const Offset(0, 10),
      );

  LiquidGlassSettings get overlaySettings => LiquidGlassSettings(
        glassColor:
            reduceTransparency ? overlaySolidBg : overlayFrostedGlassTint,
        blur: reduceTransparency ? 0 : 26,
        frost: reduceTransparency ? 0 : 0.35,
        shadow: [overlayShadow],
      );

  LiquidGlassSettings get tabBarSettings => LiquidGlassSettings(
        glassColor: reduceTransparency
            ? (isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF))
            : (isDark ? const Color(0x6B181C26) : const Color(0xCCFFFFFF)),
        blur: reduceTransparency ? 0 : 28,
        frost: reduceTransparency ? 0 : 0.35,
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.12),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      );

  Color get tabIndicatorColor => reduceTransparency
      ? (isDark ? const Color(0xFF34363D) : const Color(0xFFE6EAF2))
      : (isDark
          ? Colors.white.withValues(alpha: 0.16)
          : Colors.white.withValues(alpha: 0.90));

  Color get unselectedTabColor => isDark
      ? Colors.white.withValues(alpha: 0.56)
      : Colors.black.withValues(alpha: 0.52);

  Color get duplicateBg =>
      _kIosAmber.withValues(alpha: isDark ? 0.17 : 0.15);
  Color get duplicateFg =>
      isDark ? const Color(0xFFFFB340) : const Color(0xFF9A5B00);

  Color get categoryBg => (isDark ? const Color(0xFF30B0C7) : accentBlue)
      .withValues(alpha: isDark ? 0.16 : 0.11);
  Color get categoryFg =>
      isDark ? const Color(0xFF64D2FF) : const Color(0xFF0055B3);

  Color get archiveBg =>
      const Color(0xFF5E5CE6).withValues(alpha: isDark ? 0.18 : 0.12);
  Color get archiveFg =>
      isDark ? const Color(0xFFA5A3FF) : const Color(0xFF3634A3);

  Color get skipBg =>
      (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08);
  Color get skipFg => isDark
      ? Colors.white.withValues(alpha: 0.58)
      : const Color(0xFF58585D);

  Color get activeBg =>
      const Color(0xFF30D158).withValues(alpha: isDark ? 0.17 : 0.14);
  Color get activeFg =>
      isDark ? const Color(0xFF30D158) : const Color(0xFF196E2E);

  Color get offlineBg =>
      const Color(0xFFFF3B30).withValues(alpha: isDark ? 0.18 : 0.12);
  Color get offlineFg =>
      isDark ? const Color(0xFFFF6961) : const Color(0xFFC81E1E);

  Color get warningBg =>
      _kIosAmber.withValues(alpha: isDark ? 0.17 : 0.15);
  Color get warningFg =>
      isDark ? const Color(0xFFFFB340) : const Color(0xFF9A5B00);

  Color get aiBg =>
      const Color(0xFFBF5AF2).withValues(alpha: isDark ? 0.17 : 0.12);
  Color get aiFg =>
      isDark ? const Color(0xFFDA8FFF) : const Color(0xFF7B2CBF);
}

class _IosTypography {
  static TextStyle base(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.15,
        height: 1.35,
        color: _IosColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle largeTitle(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        height: 1.15,
        color: _IosColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle title(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.35,
        height: 1.25,
        color: _IosColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle body(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.15,
        height: 1.35,
        color: _IosColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle secondary(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.05,
        height: 1.35,
        color: _IosColors(isDark).secondaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle microLabel(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: _IosColors(isDark).tertiaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle button(bool isDark, {Color? color, double fontSize = 14}) =>
      TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? _IosColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle mono(bool isDark, {double fontSize = 12, Color? color}) =>
      TextStyle(
        fontFamily: 'JetBrains Mono',
        fontFamilyFallback: _kMonoFontFallback,
        fontSize: fontSize,
        fontWeight: FontWeight.w400,
        height: 1.35,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? _IosColors(isDark).monoText,
        decoration: TextDecoration.none,
      );
}

class OrdoMobileApp extends StatefulWidget {
  const OrdoMobileApp({super.key, required this.controller});

  final MobileController controller;

  @override
  State<OrdoMobileApp> createState() => _OrdoMobileAppState();
}

class _OrdoMobileAppState extends State<OrdoMobileApp> {
  late final ThemeData _lightTheme = _buildTheme(Brightness.light);
  late final ThemeData _darkTheme = _buildTheme(Brightness.dark);

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors = _IosColors(isDark);
    final baseText = _IosTypography.base(isDark);

    return ThemeData(
      brightness: brightness,
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.accentBlue,
        brightness: brightness,
      ),
      fontFamily: 'Inter',
      textTheme: TextTheme(
        bodyLarge: baseText,
        bodyMedium: baseText,
        bodySmall: _IosTypography.secondary(isDark),
        titleLarge: _IosTypography.title(isDark),
        titleMedium: _IosTypography.body(isDark),
        labelLarge: _IosTypography.button(isDark),
      ),
      iconTheme: IconThemeData(color: colors.iconPrimary, size: 18),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<({bool isDarkMode, bool reduceTransparency})>(
      valueListenable: widget.controller.appearanceListenable,
      builder: (context, appearance, _) {
        final isDark = appearance.isDarkMode;
        final reduceTransparency = appearance.reduceTransparency;
        return LiquidGlassWidgets.wrap(
          adaptiveQuality: true,
          brightnessResolver: Theme.maybeBrightnessOf,
          theme: widget.controller.glassThemeData,
          child: GlassAccessibilityScope(
            reduceTransparency: reduceTransparency,
            child: MaterialApp(
              title: 'Ordo',
              debugShowCheckedModeBanner: false,
              scrollBehavior: const _IosNoGlowScrollBehavior(),
              themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
              theme: _lightTheme,
              darkTheme: _darkTheme,
              builder: (context, child) {
                final activeIsDark =
                    Theme.of(context).brightness == Brightness.dark;
                return DefaultTextStyle(
                  style: _IosTypography.base(activeIsDark),
                  child: child ?? const SizedBox.shrink(),
                );
              },
              home: _OrdoMobileShell(controller: widget.controller),
            ),
          ),
        );
      },
    );
  }
}

class _OrdoMobileShell extends StatefulWidget {
  const _OrdoMobileShell({required this.controller});

  final MobileController controller;

  @override
  State<_OrdoMobileShell> createState() => _OrdoMobileShellState();
}

class _OrdoMobileShellState extends State<_OrdoMobileShell>
    with WidgetsBindingObserver {
  int _selectedTab = 0;
  late final List<GlassLargeTitleController> _titleControllers = [
    GlassLargeTitleController(),
    GlassLargeTitleController(),
    GlassLargeTitleController(),
    GlassLargeTitleController(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in _titleControllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.controller.handleAppResumed());
    }
  }

  @override
  void didHaveMemoryPressure() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    widget.controller.handleMemoryPressure();
  }

  void _switchTab(int index) {
    if (_selectedTab == index) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedTab = index);
  }

  String get _currentTitle => switch (_selectedTab) {
        0 => 'Organize',
        1 => 'Clean',
        2 => 'History',
        _ => 'Swipe',
      };

  Future<void> _openSettingsPage(
    BuildContext context,
    MobileController controller,
  ) {
    HapticFeedback.selectionClick();
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => _OrdoSettingsPage(controller: controller),
      ),
    );
  }

  Widget _buildTabAppBar(
    BuildContext context,
    _IosColors c,
    MobileController ctrl,
  ) {
    final activeTitleCtrl = _titleControllers[_selectedTab];
    return ListenableBuilder(
      listenable: activeTitleCtrl,
      builder: (context, _) {
        final progress = activeTitleCtrl.collapseProgress;
        final collapsed = progress >= 0.05;
        final barOpacity = ((progress - 0.05) / 0.35).clamp(0.0, 1.0);
        final bar = GlassAppBar(
          title: Text(
            _currentTitle,
            style: _IosTypography.title(c.isDark),
          ),
          largeTitleController: activeTitleCtrl,
          surfaceStyle: c.reduceTransparency
              ? GlassAppBarSurfaceStyle.transparent
              : GlassAppBarSurfaceStyle.fullBlur,
          automaticSurfaceVisibility: true,
          surfaceAppearanceExtent: 28.0,
          backdropBlurSigma: c.reduceTransparency ? 0.0 : 22.0,
          backdropTint: c.appBarFrostTint,
          backgroundColor: c.reduceTransparency && collapsed
              ? c.appBarSolidBg
              : Colors.transparent,
          bottomBorder: collapsed
              ? BorderSide(color: c.hairlineDivider, width: 0.5)
              : null,
          actions: collapsed
              ? [
                  Opacity(
                    opacity: barOpacity,
                    child: _SettingsHeaderButton(
                      isDark: c.isDark,
                      reduceTransparency: c.reduceTransparency,
                      onTap: () => _openSettingsPage(context, ctrl),
                    ),
                  ),
                ]
              : null,
        );
        if (!collapsed) {
          return IgnorePointer(ignoring: true, child: bar);
        }
        return bar;
      },
    );
  }

  Future<void> _confirmAndApply() async {
    final ctrl = widget.controller;
    final count = ctrl.selectedActionableCount;
    if (count == 0 || ctrl.isExecuting) return;
    final c = _IosColors(
      ctrl.isDarkMode,
      reduceTransparency: ctrl.reduceTransparency,
    );

    await GlassDialog.show<void>(
      context: context,
      quality: ctrl.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Apply Selected Moves?',
      message:
          'Organize $count selected file${count == 1 ? '' : 's'} in ${ctrl.activeFolderName}? Every batch can be undone anytime in History.',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Apply Moves',
          isPrimary: true,
          tintColor: c.accentBlue,
          onPressed: () async {
            Navigator.of(context).pop();
            final batch = await showIosOperationHud<BatchLog?>(
              context: context,
              appController: ctrl,
              activeTitle: 'Organizing...',
              initialTotal: count,
              accentColor: c.accentBlue,
              task: (_) => ctrl.executeSelected(),
              onResult: (batch, hud) {
                if (batch == null) {
                  hud.markPartialError(
                    title: 'Organize Failed',
                    subtitle: 'Could not move selected files',
                  );
                  return;
                }
                if (batch.failureCount == 0) {
                  hud.markCompleted(
                    title: 'Organized',
                    subtitle: 'Moved ${CleanerController.pluralize(batch.successCount, 'file')} safely',
                  );
                } else {
                  hud.markPartialError(
                    title: 'Partially Organized',
                    subtitle:
                        '${batch.successCount} moved · ${batch.failureCount} skipped',
                  );
                }
              },
            );
            if (!mounted || batch == null) return;
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return ListenableBuilder(
      listenable: ctrl,
      child: IndexedStack(
        index: _selectedTab,
        children: [
          _AnimatedTabSlot(
            active: _selectedTab == 0,
            child: _IosOrganizeTab(
              key: const ValueKey('tab_organize'),
              controller: ctrl,
              titleController: _titleControllers[0],
              onOpenSettings: () => _openSettingsPage(context, ctrl),
            ),
          ),
          _AnimatedTabSlot(
            active: _selectedTab == 1,
            child: _IosCleanTab(
              key: const ValueKey('tab_clean'),
              controller: ctrl,
              titleController: _titleControllers[1],
              onOpenSettings: () => _openSettingsPage(context, ctrl),
            ),
          ),
          _AnimatedTabSlot(
            active: _selectedTab == 2,
            child: _IosHistoryTab(
              key: const ValueKey('tab_history'),
              controller: ctrl,
              titleController: _titleControllers[2],
              onOpenSettings: () => _openSettingsPage(context, ctrl),
            ),
          ),
          _AnimatedTabSlot(
            active: _selectedTab == 3,
            child: _IosSwipeTab(
              key: const ValueKey('tab_swipe'),
              controller: ctrl,
              titleController: _titleControllers[3],
              isActive: _selectedTab == 3,
              onOpenSettings: () => _openSettingsPage(context, ctrl),
            ),
          ),
        ],
      ),
      builder: (context, tabsStack) {
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final showDisclosure =
            !ctrl.hasAllFilesAccess && !ctrl.disclosureDeferred;
        final actionableCount = ctrl.selectedActionableCount;
        final showApplyAccessory =
            ctrl.hasAllFilesAccess && _selectedTab == 0 && actionableCount > 0;
        final busyDeleting = ctrl.cleaner.isDeleting;

        return PopScope(
          canPop: !(ctrl.isExecuting || busyDeleting),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && (ctrl.isExecuting || busyDeleting)) {
              GlassToast.show(
                context,
                message: busyDeleting
                    ? 'Wait for active cleanup to finish.'
                    : 'Wait for active file organization to finish.',
                type: GlassToastType.warning,
              );
            }
          },
          child: GlassScaffold(
            edgeToEdge: true,
            background: RepaintBoundary(
              child: _IosAmbientBackground(
                isDark: isDark,
                reduceTransparency: reduceTransparency,
              ),
            ),
            appBar: showDisclosure ? null : _buildTabAppBar(context, c, ctrl),
            bottomBar: showDisclosure
                ? null
                : Center(
                    heightFactor: 1.0,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: RepaintBoundary(
                        child: GlassTabBar.bottom(
                          selectedIndex: _selectedTab,
                          onTabSelected: _switchTab,
                          horizontalPadding: 16,
                          verticalPadding: 12,
                          quality: reduceTransparency
                              ? GlassQuality.minimal
                              : null,
                          settings: c.tabBarSettings,
                          indicatorColor: c.tabIndicatorColor,
                          selectedIconColor: c.accentBlue,
                          unselectedIconColor: c.unselectedTabColor,
                          selectedLabelColor: c.accentBlue,
                          unselectedLabelColor: c.unselectedTabColor,
                          bottomAccessoryEnabled: showApplyAccessory,
                          bottomAccessoryHeight: 58,
                          bottomAccessory: showApplyAccessory
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: _DirectionalSpecularRim(
                                    isDark: isDark,
                                    reduceTransparency: reduceTransparency,
                                    borderRadius: 16,
                                    child: _IosPrimarySquircleButton(
                                      label: 'Apply Selected ($actionableCount)',
                                      height: 50,
                                      isDark: isDark,
                                      reduceTransparency: reduceTransparency,
                                      enabled: !ctrl.isExecuting,
                                      onTap: _confirmAndApply,
                                    ),
                                  ),
                                )
                              : null,
                          tabs: const [
                            GlassTab(
                              icon: Icon(CupertinoIcons.folder),
                              activeIcon: Icon(CupertinoIcons.folder_fill),
                              label: 'Organize',
                            ),
                            GlassTab(
                              icon: Icon(CupertinoIcons.paintbrush),
                              activeIcon: Icon(CupertinoIcons.paintbrush_fill),
                              label: 'Clean',
                            ),
                            GlassTab(
                              icon: Icon(CupertinoIcons.clock),
                              activeIcon: Icon(CupertinoIcons.clock_fill),
                              label: 'History',
                            ),
                            GlassTab(
                              icon: Icon(CupertinoIcons.rectangle_stack),
                              activeIcon: Icon(
                                CupertinoIcons.rectangle_stack_fill,
                              ),
                              label: 'Swipe',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            body: showDisclosure
                ? _ProminentDisclosureScreen(controller: ctrl)
                : tabsStack!,
          ),
        );
      },
    );
  }
}

class _IosNoGlowScrollBehavior extends ScrollBehavior {
  const _IosNoGlowScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}

class _AnimatedTabSlot extends StatefulWidget {
  const _AnimatedTabSlot({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_AnimatedTabSlot> createState() => _AnimatedTabSlotState();
}

class _AnimatedTabSlotState extends State<_AnimatedTabSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enterCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: widget.active ? 1.0 : 0.0,
  );

  @override
  void didUpdateWidget(_AnimatedTabSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _enterCtrl
        ..value = 0.0
        ..forward();
    }
  }

  @override
  void dispose() {
    _enterCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: _enterCtrl,
      curve: Curves.easeOutCubic,
    );
    return RepaintBoundary(
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.012),
            end: Offset.zero,
          ).animate(curved),
          child: widget.child,
        ),
      ),
    );
  }
}

class _IosAmbientBackground extends StatelessWidget {
  const _IosAmbientBackground({
    required this.isDark,
    required this.reduceTransparency,
  });

  final bool isDark;
  final bool reduceTransparency;

  @override
  Widget build(BuildContext context) {
    if (reduceTransparency) {
      return ColoredBox(
        color: isDark ? const Color(0xFF111214) : const Color(0xFFF2F2F7),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF06080D) : const Color(0xFFEFF2F7),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -120,
            left: -80,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    (isDark
                            ? const Color(0xFF123066)
                            : const Color(0xFF8EC5FF))
                        .withValues(alpha: isDark ? 0.42 : 0.36),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -110,
            right: -80,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    (isDark
                            ? const Color(0xFF1D1B3F)
                            : const Color(0xFFC7C2FF))
                        .withValues(alpha: isDark ? 0.42 : 0.32),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tactile iOS 27 squircle primary CTA button (`52dp` height,
/// `LiquidRoundedSuperellipse(borderRadius: 16)` — never a collapsed oval/almond).
class _IosPrimarySquircleButton extends StatefulWidget {
  const _IosPrimarySquircleButton({
    required this.label,
    required this.isDark,
    required this.reduceTransparency,
    required this.onTap,
    this.icon,
    this.height = 52,
    this.enabled = true,
    this.backgroundColor,
    this.insideSolidCard = false,
  });

  final String label;
  final IconData? icon;
  final double height;
  final bool isDark;
  final bool reduceTransparency;
  final bool enabled;
  final VoidCallback onTap;
  final Color? backgroundColor;
  final bool insideSolidCard;

  @override
  State<_IosPrimarySquircleButton> createState() =>
      _IosPrimarySquircleButtonState();
}

class _IosPrimarySquircleButtonState extends State<_IosPrimarySquircleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(
      widget.isDark,
      reduceTransparency: widget.reduceTransparency,
    );

    return Listener(
      onPointerDown: (_) {
        if (widget.enabled) setState(() => _pressed = true);
      },
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: ContinuousRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: widget.enabled ? 0.22 : 0.06),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.35],
              ),
            ),
            child: GlassButton.custom(
              onTap: widget.onTap,
              enabled: widget.enabled,
              width: double.infinity,
              height: widget.height,
              shape: const LiquidRoundedSuperellipse(borderRadius: 16),
              useOwnLayer: !widget.reduceTransparency && !widget.insideSolidCard,
              surfaceStyle: widget.insideSolidCard
                  ? GlassSurfaceStyle.solid
                  : c.floatingSurfaceStyle,
              style: GlassButtonStyle.prominent,
              tintColor: widget.backgroundColor ?? c.accentBlue,
              color: (widget.reduceTransparency || widget.insideSolidCard)
                  ? (widget.backgroundColor ?? c.accentBlue)
                  : null,
              stretch: 0.0,
              interactionScale: 1.0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: 17,
                      color: widget.enabled ? Colors.white : c.tertiaryText,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      overflow: TextOverflow.ellipsis,
                      style: _IosTypography.button(
                        widget.isDark,
                        fontSize: 16,
                        color: widget.enabled ? Colors.white : c.tertiaryText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IosGroupedCard extends StatelessWidget {
  const _IosGroupedCard({
    required this.isDark,
    required this.reduceTransparency,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final bool isDark;
  final bool reduceTransparency;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: c.cardSurface,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: c.cardBorder, width: 0.75),
        ),
      ),
      padding: padding,
      child: child,
    );
  }
}

class _MutedPill extends StatelessWidget {
  const _MutedPill({
    required this.label,
    required this.bgColor,
    required this.fgColor,
  });

  final String label;
  final Color bgColor;
  final Color fgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: _kUiFontFallback,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fgColor,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _IosCircleIconButton extends StatelessWidget {
  const _IosCircleIconButton({
    required this.icon,
    required this.isDark,
    required this.onPressed,
    this.isDestructive = false,
  });

  final IconData icon;
  final bool isDark;
  final VoidCallback onPressed;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.iconButtonBg,
              border: Border.all(color: c.iconButtonBorder, width: 1),
            ),
            child: Icon(
              icon,
              size: 15,
              color: isDestructive ? c.destructiveRed : c.iconButtonFg,
            ),
          ),
        ),
      ),
    );
  }
}

class _PullDownOption<T> {
  const _PullDownOption({required this.value, required this.label, this.icon});
  final T value;
  final String label;
  final IconData? icon;
}

class _IosPullDownButton<T> extends StatelessWidget {
  const _IosPullDownButton({
    required this.isDark,
    required this.reduceTransparency,
    required this.label,
    required this.icon,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
    this.insideSolidCard = false,
    this.menuWidth = 220,
  });

  final bool isDark;
  final bool reduceTransparency;
  final String label;
  final IconData icon;
  final List<_PullDownOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onSelected;
  final bool insideSolidCard;
  final double menuWidth;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final useSolid = insideSolidCard || reduceTransparency;
    return GlassMenu(
      useRootOverlay: true,
      menuWidth: menuWidth,
      menuBorderRadius: 18,
      menuPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      opaqueColor: c.menuOpaqueColor,
      border: BorderSide(color: c.overlayBorder, width: 1),
      selectionColor: c.accentBlue.withValues(alpha: isDark ? 0.24 : 0.14),
      settings: c.overlaySettings,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      triggerBuilder: (ctx, toggleMenu) => GlassButton.custom(
        onTap: () {
          HapticFeedback.selectionClick();
          toggleMenu();
        },
        useOwnLayer: !useSolid,
        surfaceStyle:
            useSolid ? GlassSurfaceStyle.solid : GlassSurfaceStyle.glass,
        color: insideSolidCard
            ? c.inputFill
            : (reduceTransparency ? c.solidButtonFill : null),
        size: GlassButtonSize.small,
        shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
        stretch: 0.08,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: c.iconMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: _IosTypography.button(isDark, fontSize: 13),
              ),
            ),
            const SizedBox(width: 4),
            Icon(CupertinoIcons.chevron_down, size: 11, color: c.iconMuted),
          ],
        ),
      ),
      items: [
        for (final opt in options)
          GlassMenuItem(
            title: opt.label,
            height: 45,
            isSelected: opt.value == selectedValue,
            semanticsSelected: opt.value == selectedValue,
            icon: opt.icon != null
                ? Icon(
                    opt.icon,
                    size: 17,
                    color: opt.value == selectedValue
                        ? c.accentBlue
                        : c.iconMuted,
                  )
                : null,
            titleStyle: _IosTypography.button(
              isDark,
              fontSize: 14.5,
              color: opt.value == selectedValue
                  ? (isDark ? const Color(0xFFF5F5F7) : const Color(0xFF0055B3))
                  : c.primaryText,
            ),
            trailing: opt.value == selectedValue
                ? Icon(
                    CupertinoIcons.check_mark,
                    size: 15,
                    color: c.accentBlue,
                  )
                : null,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelected(opt.value);
            },
          ),
      ],
    );
  }
}

/// Play Store Prominent Disclosure gate shown cleanly before redirecting the
/// user to Android's "All Files Access" settings page.
class _ProminentDisclosureScreen extends StatelessWidget {
  const _ProminentDisclosureScreen({required this.controller});

  final MobileController controller;

  @override
  Widget build(BuildContext context) {
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 82,
                  height: 82,
                  clipBehavior: Clip.antiAlias,
                  decoration: ShapeDecoration(
                    color: const Color(0xFF0E1A2A),
                    shape: ContinuousRectangleBorder(
                      borderRadius: BorderRadius.circular(42),
                      side: BorderSide(
                        color: const Color(0xFF5ED8FF)
                            .withValues(alpha: isDark ? 0.35 : 0.45),
                        width: 1,
                      ),
                    ),
                    shadows: [
                      BoxShadow(
                        color: const Color(0xFF2EC4B6)
                            .withValues(alpha: isDark ? 0.38 : 0.28),
                        blurRadius: 30,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(6),
                  child: Image.asset(
                    'assets/branding/ordo_icon.png',
                    fit: BoxFit.contain,
                    cacheWidth: 180,
                    cacheHeight: 180,
                    semanticLabel: 'Ordo emblem',
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'Allow File Access',
                  textAlign: TextAlign.center,
                  style: _IosTypography.largeTitle(isDark).copyWith(fontSize: 27),
                ),
                const SizedBox(height: 10),
                Text(
                  kAllFilesDisclosureText,
                  textAlign: TextAlign.center,
                  style: _IosTypography.secondary(isDark).copyWith(
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 22),
                _IosGroupedCard(
                  isDark: isDark,
                  reduceTransparency: reduceTransparency,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _DisclosureRow(
                        icon: CupertinoIcons.folder_fill,
                        title: 'Direct Downloads Sorting',
                        subtitle:
                            'Organize Downloads, Documents, and shared folders instantly.',
                        isDark: isDark,
                      ),
                      Divider(height: 22, color: c.hairlineDivider),
                      _DisclosureRow(
                        icon: CupertinoIcons.arrow_uturn_left_circle_fill,
                        title: 'Safe Undo History',
                        subtitle:
                            'Restore moved files back and clean empty folders anytime.',
                        isDark: isDark,
                      ),
                      Divider(height: 22, color: c.hairlineDivider),
                      _DisclosureRow(
                        icon: CupertinoIcons.lock_shield_fill,
                        title: '100% On-Device Privacy',
                        subtitle:
                            'Protected Android app folders stay untouched; zero tracking.',
                        isDark: isDark,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _IosPrimarySquircleButton(
                  label: controller.grantStorageAccessLabel,
                  icon: CupertinoIcons.arrow_right_circle_fill,
                  height: 52,
                  isDark: isDark,
                  reduceTransparency: reduceTransparency,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    controller.requestAllFilesAccess();
                  },
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    controller.deferDisclosure();
                  },
                  child: SizedBox(
                    height: 44,
                    child: Center(
                      child: Text(
                        'Not Now',
                        style: _IosTypography.button(
                          isDark,
                          color: c.secondaryText,
                        ),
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
  }
}

class _DisclosureRow extends StatelessWidget {
  const _DisclosureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: c.accentBlue.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: c.accentBlue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _IosTypography.body(isDark)),
              const SizedBox(height: 2),
              Text(subtitle, style: _IosTypography.secondary(isDark)),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsHeaderButton extends StatelessWidget {
  const _SettingsHeaderButton({
    required this.isDark,
    required this.reduceTransparency,
    required this.onTap,
  });

  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return Semantics(
      button: true,
      label: 'Settings',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: _DirectionalSpecularRim(
            isDark: isDark,
            reduceTransparency: reduceTransparency,
            borderRadius: 1000,
            child: GlassButton(
              icon: Icon(CupertinoIcons.gear, size: 18, color: c.iconPrimary),
              width: 36,
              height: 36,
              iconSize: 18,
              excludeFromSemantics: true,
              useOwnLayer: !reduceTransparency,
              surfaceStyle: c.floatingSurfaceStyle,
              color: reduceTransparency ? c.solidButtonFill : null,
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsBackButton extends StatelessWidget {
  const _SettingsBackButton({
    required this.isDark,
    required this.reduceTransparency,
    required this.onTap,
  });

  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return Semantics(
      button: true,
      label: 'Back',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: _DirectionalSpecularRim(
            isDark: isDark,
            reduceTransparency: reduceTransparency,
            borderRadius: 1000,
            child: GlassButton(
              icon: Icon(
                CupertinoIcons.chevron_back,
                size: 18,
                color: c.iconPrimary,
              ),
              width: 36,
              height: 36,
              iconSize: 18,
              excludeFromSemantics: true,
              useOwnLayer: !reduceTransparency,
              surfaceStyle: c.floatingSurfaceStyle,
              color: reduceTransparency ? c.solidButtonFill : null,
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _OrdoSettingsPage extends StatefulWidget {
  const _OrdoSettingsPage({required this.controller});

  final MobileController controller;

  @override
  State<_OrdoSettingsPage> createState() => _OrdoSettingsPageState();
}

class _OrdoSettingsPageState extends State<_OrdoSettingsPage> {
  final GlassLargeTitleController _titleController =
      GlassLargeTitleController();

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final bottomPad = MediaQuery.paddingOf(context).bottom + 28.0;

        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: _IosAmbientBackground(
                  isDark: isDark,
                  reduceTransparency: reduceTransparency,
                ),
              ),
            ),
            GlassScaffold(
              appBar: ListenableBuilder(
                listenable: _titleController,
                builder: (context, _) {
                  final collapsed = _titleController.collapseProgress >= 0.05;
                  return GlassAppBar(
                    leading: _SettingsBackButton(
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    title: Text(
                      'Rules & AI',
                      style: _IosTypography.title(isDark),
                    ),
                    largeTitleController: _titleController,
                    surfaceStyle: reduceTransparency
                        ? GlassAppBarSurfaceStyle.transparent
                        : GlassAppBarSurfaceStyle.fullBlur,
                    automaticSurfaceVisibility: true,
                    surfaceAppearanceExtent: 28.0,
                    backdropBlurSigma: reduceTransparency ? 0.0 : 22.0,
                    backdropTint: c.appBarFrostTint,
                    backgroundColor: reduceTransparency && collapsed
                        ? c.appBarSolidBg
                        : Colors.transparent,
                    bottomBorder: collapsed
                        ? BorderSide(color: c.hairlineDivider, width: 0.5)
                        : null,
                  );
                },
              ),
              body: _IosSettingsTab(
                controller: ctrl,
                titleController: _titleController,
                bottomPadding: bottomPad,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _IosOrganizeTab extends StatefulWidget {
  const _IosOrganizeTab({
    super.key,
    required this.controller,
    required this.titleController,
    this.onOpenSettings,
  });

  final MobileController controller;
  final GlassLargeTitleController titleController;
  final VoidCallback? onOpenSettings;

  @override
  State<_IosOrganizeTab> createState() => _IosOrganizeTabState();
}

class _IosOrganizeTabState extends State<_IosOrganizeTab> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openFolderBrowserSheet() {
    final ctrl = widget.controller;
    final isDark = ctrl.isDarkMode;
    final reduceTransparency = ctrl.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    var currentPath = ctrl.targetDirectory;
    Future<List<BrowserFolderEntry>> foldersFuture =
        ctrl.browseSubdirectories(currentPath);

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
          child: StatefulBuilder(
            builder: (sheetCtx, setSheetState) {
              final canGoUp = currentPath != ctrl.rootStoragePath &&
                  p.dirname(currentPath) != currentPath;

              void navigateTo(String nextPath) {
                HapticFeedback.selectionClick();
                setSheetState(() {
                  currentPath = nextPath;
                  foldersFuture = ctrl.browseSubdirectories(nextPath);
                });
              }

              Future<void> promptNewFolder() async {
                final nameCtrl = TextEditingController();
                await GlassDialog.show<void>(
                  context: sheetCtx,
                  quality: reduceTransparency ? GlassQuality.minimal : null,
                  settings: c.overlaySettings,
                  title: 'New Subfolder',
                  content: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: GlassTextField(
                      controller: nameCtrl,
                      placeholder: 'Folder name',
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      textStyle: _IosTypography.body(isDark),
                      placeholderStyle: _IosTypography.secondary(isDark),
                    ),
                  ),
                  actions: [
                    GlassDialogAction(
                      label: 'Cancel',
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                    GlassDialogAction(
                      label: 'Create',
                      isPrimary: true,
                      tintColor: c.accentBlue,
                      onPressed: () async {
                        final ok = await ctrl.createSubfolder(
                          currentPath,
                          nameCtrl.text,
                        );
                        if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        if (ok) {
                          setSheetState(() {
                            foldersFuture =
                                ctrl.browseSubdirectories(currentPath);
                          });
                        }
                      },
                    ),
                  ],
                );
                nameCtrl.dispose();
              }

              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (canGoUp) ...[
                          _IosCircleIconButton(
                            icon: CupertinoIcons.chevron_back,
                            isDark: isDark,
                            onPressed: () =>
                                navigateTo(p.dirname(currentPath)),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Browse Storage',
                                style: _IosTypography.title(isDark),
                              ),
                              Text(
                                currentPath,
                                overflow: TextOverflow.ellipsis,
                                style: _IosTypography.mono(
                                  isDark,
                                  fontSize: 11.5,
                                  color: c.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _IosCircleIconButton(
                          icon: CupertinoIcons.folder_badge_plus,
                          isDark: isDark,
                          onPressed: promptNewFolder,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: FutureBuilder<List<BrowserFolderEntry>>(
                        future: foldersFuture,
                        builder: (_, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const SizedBox(
                              height: 120,
                              child: Center(
                                child: CupertinoActivityIndicator(),
                              ),
                            );
                          }
                          final folders = snapshot.data ?? const [];
                          if (folders.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(
                                  'No subfolders here',
                                  style: _IosTypography.secondary(isDark),
                                ),
                              ),
                            );
                          }
                          return ListView.separated(
                            shrinkWrap: true,
                            physics: const BouncingScrollPhysics(),
                            itemCount: folders.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              color: c.hairlineDivider,
                            ),
                            itemBuilder: (_, idx) {
                              final f = folders[idx];
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => navigateTo(f.path),
                                child: SizedBox(
                                  height: 50,
                                  child: Row(
                                    children: [
                                      Icon(
                                        CupertinoIcons.folder_fill,
                                        size: 18,
                                        color: c.accentBlue,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          f.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: _IosTypography.body(isDark),
                                        ),
                                      ),
                                      Text(
                                        '${f.fileCount} files',
                                        style: _IosTypography.secondary(isDark),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        CupertinoIcons.chevron_forward,
                                        size: 14,
                                        color: c.iconMuted,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    _IosPrimarySquircleButton(
                      label: 'Select This Folder',
                      height: 50,
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(sheetCtx).pop();
                        ctrl.selectTargetDirectory(currentPath);
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final plan = ctrl.currentPlan;
        final filteredOps = ctrl.filteredOperations;
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final bottomReserve = 156 + (ctrl.selectedActionableCount > 0 ? 40 : 0);
        final hasPreviewRows = plan != null && filteredOps.isNotEmpty;

    final coldArchiveLabel = ctrl.coldArchiveDays == null
        ? 'Archive: Off'
        : 'Archive: ${ctrl.coldArchiveDays}d';

    final dotColor = ctrl.checkingAi
        ? CupertinoColors.systemYellow
        : switch (ctrl.effectiveConnectionState) {
            AiConnectionState.connected => CupertinoColors.systemGreen,
            AiConnectionState.missingKey ||
            AiConnectionState.rateLimited =>
              CupertinoColors.systemOrange,
            AiConnectionState.invalidKey ||
            AiConnectionState.offline =>
              CupertinoColors.systemRed,
          };

    return CustomScrollView(
      controller: widget.titleController.scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: MediaQuery.paddingOf(context).top + 14.0,
          ),
        ),
        GlassLargeTitle(
          text: 'Organize',
          controller: widget.titleController,
          fontSize: 32,
          letterSpacing: -0.8,
          padding: const EdgeInsetsDirectional.fromSTEB(18, 2, 18, 10),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ctrl.hasAllFilesAccess) ...[
                GlassMenu(
                  useRootOverlay: true,
                  menuWidth: 244,
                  menuBorderRadius: 18,
                  menuPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  opaqueColor: c.menuOpaqueColor,
                  border: BorderSide(color: c.overlayBorder, width: 1),
                  selectionColor:
                      c.accentBlue.withValues(alpha: isDark ? 0.24 : 0.14),
                  settings: c.overlaySettings,
                  quality: reduceTransparency ? GlassQuality.minimal : null,
                  triggerBuilder: (ctx, toggleMenu) => _DirectionalSpecularRim(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    borderRadius: 1000,
                    child: GlassButton.custom(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        toggleMenu();
                      },
                      useOwnLayer: !reduceTransparency,
                      surfaceStyle: c.floatingSurfaceStyle,
                      color: reduceTransparency ? c.solidButtonFill : null,
                      size: GlassButtonSize.small,
                      shape: const LiquidRoundedSuperellipse(
                        borderRadius: 1000,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: dotColor,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            ctrl.useAi ? 'AI On' : 'AI',
                            style: _IosTypography.button(
                              isDark,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  items: [
                    GlassMenuItem(
                      title: ctrl.aiBadgeLabel,
                      height: 45,
                      icon: Icon(
                        CupertinoIcons.circle_fill,
                        size: 10,
                        color: dotColor,
                      ),
                      titleStyle: _IosTypography.secondary(isDark).copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ctrl.testAiConnection();
                      },
                    ),
                    GlassMenuItem(
                      title: 'AI Smart Sort',
                      height: 45,
                      isSelected: ctrl.useAi,
                      semanticsSelected: ctrl.useAi,
                      icon: Icon(
                        CupertinoIcons.bolt_fill,
                        size: 17,
                        color: ctrl.useAi ? c.accentBlue : c.iconMuted,
                      ),
                      titleStyle: _IosTypography.button(
                        isDark,
                        fontSize: 14.5,
                        color: ctrl.useAi
                            ? (isDark
                                ? const Color(0xFFF5F5F7)
                                : const Color(0xFF0055B3))
                            : c.primaryText,
                      ),
                      trailing: ctrl.useAi
                          ? Icon(
                              CupertinoIcons.check_mark,
                              size: 15,
                              color: c.accentBlue,
                            )
                          : null,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ctrl.setAiEnabled(!ctrl.useAi);
                      },
                    ),
                    GlassMenuItem(
                      title: 'AI Auto-Rename',
                      height: 45,
                      enabled: ctrl.useAi,
                      isSelected: ctrl.allowAutoRename,
                      semanticsSelected: ctrl.allowAutoRename,
                      icon: Icon(
                        CupertinoIcons.pencil,
                        size: 17,
                        color: ctrl.useAi
                            ? (ctrl.allowAutoRename
                                ? c.accentBlue
                                : c.iconMuted)
                            : c.tertiaryText,
                      ),
                      titleStyle: _IosTypography.button(
                        isDark,
                        fontSize: 14.5,
                        color: !ctrl.useAi
                            ? c.tertiaryText
                            : (ctrl.allowAutoRename
                                ? (isDark
                                    ? const Color(0xFFF5F5F7)
                                    : const Color(0xFF0055B3))
                                : c.primaryText),
                      ),
                      trailing: ctrl.allowAutoRename
                          ? Icon(
                              CupertinoIcons.check_mark,
                              size: 15,
                              color: ctrl.useAi ? c.accentBlue : c.tertiaryText,
                            )
                          : null,
                      onTap: () {
                        if (!ctrl.useAi) return;
                        HapticFeedback.selectionClick();
                        ctrl.setAllowAutoRename(!ctrl.allowAutoRename);
                      },
                    ),
                    GlassMenuItem(
                      title: 'Configure AI Settings',
                      height: 45,
                      icon: Icon(
                        CupertinoIcons.slider_horizontal_3,
                        size: 17,
                        color: c.iconMuted,
                      ),
                      titleStyle: _IosTypography.button(
                        isDark,
                        fontSize: 14.5,
                        color: c.primaryText,
                      ),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onOpenSettings?.call();
                      },
                    ),
                  ],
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
            padding: EdgeInsets.fromLTRB(16, 4, 16, bottomReserve.toDouble()),
            sliver: SliverToBoxAdapter(
              child: _IosGroupedCard(
                isDark: isDark,
                reduceTransparency: reduceTransparency,
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    Icon(
                      CupertinoIcons.lock_shield_fill,
                      size: 32,
                      color: c.accentBlue,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'All Files Access Required',
                      style: _IosTypography.title(isDark),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Grant access in Android Settings to organize Downloads and shared storage directly on-device.',
                      textAlign: TextAlign.center,
                      style: _IosTypography.secondary(isDark),
                    ),
                    const SizedBox(height: 18),
                    _IosPrimarySquircleButton(
                      label: ctrl.grantStorageAccessLabel,
                      height: 48,
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      onTap: () => ctrl.requestAllFilesAccess(),
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...[
          // Quick Folder Selector Strip
          SliverToBoxAdapter(
            child: SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final preset
                      in ctrl.standardDirectories.where((d) => d.id != 'root')) ...[
                    _QuickFolderChip(
                      label: preset.name,
                      icon: CupertinoIcons.folder_fill,
                      selected: ctrl.targetDirectory == preset.path,
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ctrl.selectTargetDirectory(preset.path);
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  _QuickFolderChip(
                    label: 'Browse...',
                    icon: CupertinoIcons.ellipsis_circle,
                    selected: !ctrl.standardDirectories.any(
                      (d) => d.path == ctrl.targetDirectory,
                    ),
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: _openFolderBrowserSheet,
                  ),
                ],
              ),
            ),
          ),

          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              hasPreviewRows ? 0 : bottomReserve.toDouble(),
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Active Folder Summary Card
                RepaintBoundary(
                  child: _IosGroupedCard(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: ShapeDecoration(
                                color: c.accentBlue.withValues(alpha: 0.15),
                                shape: ContinuousRectangleBorder(
                                  borderRadius: BorderRadius.circular(22),
                                ),
                              ),
                              child: Icon(
                                CupertinoIcons.folder_fill,
                                size: 20,
                                color: c.accentBlue,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ctrl.activeFolderName,
                                    overflow: TextOverflow.ellipsis,
                                    style: _IosTypography.title(isDark),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    ctrl.loadingSummary
                                        ? 'Counting files...'
                                        : '${ctrl.activeSummary.fileCount} files · ${ctrl.activeSummary.formattedSize}',
                                    style: _IosTypography.mono(
                                      isDark,
                                      fontSize: 12,
                                      color: c.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          ctrl.targetDirectory,
                          overflow: TextOverflow.ellipsis,
                          style: _IosTypography.mono(
                            isDark,
                            fontSize: 11.5,
                            color: c.tertiaryText,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _IosPrimarySquircleButton(
                                label: ctrl.isScanning
                                    ? 'Scanning...'
                                    : 'Scan & Preview',
                                icon: ctrl.isScanning
                                    ? CupertinoIcons.hourglass
                                    : CupertinoIcons.search,
                                height: 48,
                                isDark: isDark,
                                reduceTransparency: reduceTransparency,
                                insideSolidCard: true,
                                enabled: !ctrl.isScanning,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  ctrl.scan();
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            _IosPullDownButton<int?>(
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              insideSolidCard: true,
                              icon: CupertinoIcons.archivebox,
                              label: coldArchiveLabel,
                              menuWidth: 190,
                              selectedValue: ctrl.coldArchiveDays,
                              onSelected: ctrl.setColdArchiveDays,
                              options: const [
                                _PullDownOption(
                                  value: null,
                                  label: 'Off',
                                  icon: CupertinoIcons.xmark_circle,
                                ),
                                _PullDownOption(
                                  value: 30,
                                  label: '30d',
                                  icon: CupertinoIcons.clock,
                                ),
                                _PullDownOption(
                                  value: 60,
                                  label: '60d',
                                  icon: CupertinoIcons.clock,
                                ),
                                _PullDownOption(
                                  value: 90,
                                  label: '90d',
                                  icon: CupertinoIcons.calendar,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Smart Rename Discovery Suggestion Banner
                ListenableBuilder(
                  listenable: ctrl.smartRename,
                  builder: (context, _) {
                    final sr = ctrl.smartRename;
                    if (!sr.showDiscoveryBanner) {
                      return const SizedBox.shrink();
                    }
                    final discovery = sr.discoveryResult!;
                    final count = discovery.candidates.length;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _IosGroupedCard(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: ShapeDecoration(
                                color: c.aiBg,
                                shape: ContinuousRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              child: Icon(
                                CupertinoIcons.wand_stars,
                                size: 18,
                                color: c.aiFg,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${CleanerController.pluralize(count, 'file')} could use better names',
                                    style: _IosTypography.body(isDark),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Clean descriptive names analyzed locally',
                                    style: _IosTypography.secondary(isDark),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => openSmartRenameReviewForPaths(
                                context: context,
                                controller: ctrl,
                                directoryTitle: ctrl.activeFolderName,
                                directoryPath: discovery.scannedDirectory,
                                paths: discovery.candidates
                                    .map((e) => e.path)
                                    .toList(),
                              ),
                              child: _MutedPill(
                                label: 'Review',
                                bgColor: c.accentBlue,
                                fgColor: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 4),
                            _IosCircleIconButton(
                              icon: CupertinoIcons.xmark,
                              isDark: isDark,
                              onPressed: sr.dismissDiscoveryBanner,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

                // Scan Results / Preview List
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      ...previousChildren,
                      ?currentChild,
                    ],
                  ),
                  child: plan == null
                      ? const SizedBox.shrink()
                      : Column(
                          key: ValueKey('plan_${plan.planId}'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            GlassSegmentedControl(
                              useOwnLayer: !reduceTransparency,
                              quality: reduceTransparency
                                  ? GlassQuality.minimal
                                  : null,
                              backgroundColor: reduceTransparency
                                  ? (isDark
                                      ? const Color(0xFF1C1C1E)
                                      : const Color(0xFFE5E5EA))
                                  : null,
                              indicatorColor: reduceTransparency
                                  ? (isDark
                                      ? const Color(0xFF3A3A3C)
                                      : Colors.white)
                                  : null,
                              selectedIndex: ctrl.filterSegmentIndex,
                              onSegmentSelected: (i) {
                                HapticFeedback.selectionClick();
                                ctrl.setFilterSegmentIndex(i);
                              },
                              selectedTextStyle: _IosTypography.button(
                                isDark,
                                fontSize: 12,
                              ),
                              unselectedTextStyle: _IosTypography.button(
                                isDark,
                                fontSize: 12,
                                color: c.secondaryText,
                              ),
                              segments: [
                                GlassSegment(
                                  label: 'All (${plan.operations.length})',
                                ),
                                GlassSegment(
                                  label: 'Moves (${plan.moveCount})',
                                ),
                                GlassSegment(
                                  label: 'Dups (${plan.duplicateCount})',
                                ),
                                GlassSegment(
                                  label: 'Skip (${plan.skipCount})',
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            GlassTextField(
                              controller: _searchController,
                              placeholder: 'Filter files...',
                              prefixIcon: Icon(
                                CupertinoIcons.search,
                                size: 16,
                                color: c.iconMuted,
                              ),
                              surfaceStyle: GlassSurfaceStyle.solid,
                              color: c.cardSurface,
                              textStyle: _IosTypography.body(isDark),
                              placeholderStyle:
                                  _IosTypography.secondary(isDark),
                              onChanged: ctrl.setSearchQuery,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Text(
                                  'PROPOSED (${filteredOps.length})',
                                  style: _IosTypography.microLabel(isDark),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        GestureDetector(
                                          onTap: () {
                                            final paths = plan
                                                .actionableOperations
                                                .map((e) => e.sourcePath)
                                                .where(
                                                  (pth) => SmartRenameRuleCatalog
                                                      .isSupportedExtension(
                                                    p.extension(pth),
                                                  ),
                                                )
                                                .toList();
                                            if (paths.isEmpty) {
                                              GlassToast.show(
                                                context,
                                                message:
                                                    'No supported PDF, image, or text files to rename.',
                                                type: GlassToastType.info,
                                              );
                                              return;
                                            }
                                            openSmartRenameReviewForPaths(
                                              context: context,
                                              controller: ctrl,
                                              directoryTitle:
                                                  ctrl.activeFolderName,
                                              directoryPath:
                                                  plan.targetDirectory,
                                              paths: paths,
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 4,
                                            ),
                                            child: Text(
                                              'Smart Rename',
                                              style: _IosTypography.secondary(
                                                      isDark)
                                                  .copyWith(color: c.aiFg),
                                            ),
                                          ),
                                        ),
                                        Text('·',
                                            style: _IosTypography.secondary(
                                                isDark)),
                                        GestureDetector(
                                          onTap: ctrl.selectAllActionable,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 4,
                                            ),
                                            child: Text(
                                              'Select All',
                                              style: _IosTypography.secondary(
                                                      isDark)
                                                  .copyWith(color: c.accentBlue),
                                            ),
                                          ),
                                        ),
                                        Text('·',
                                            style: _IosTypography.secondary(
                                                isDark)),
                                        GestureDetector(
                                          onTap: ctrl.deselectAll,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 4,
                                            ),
                                            child: Text(
                                              'None',
                                              style: _IosTypography.secondary(
                                                  isDark),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (filteredOps.isEmpty)
                              _IosGroupedCard(
                                isDark: isDark,
                                reduceTransparency: reduceTransparency,
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    'No files match this filter.',
                                    style: _IosTypography.secondary(isDark),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ]),
            ),
          ),
          if (hasPreviewRows)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                bottomReserve.toDouble(),
              ),
              sliver: SliverList.builder(
                itemCount: filteredOps.length,
                addAutomaticKeepAlives: false,
                addRepaintBoundaries: false,
                itemBuilder: (context, i) {
                  final op = filteredOps[i];
                  final isFirst = i == 0;
                  final isLast = i == filteredOps.length - 1;
                  return RepaintBoundary(
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: isFirst
                            ? const Radius.circular(18)
                            : Radius.zero,
                        bottom: isLast
                            ? const Radius.circular(18)
                            : Radius.zero,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.cardSurface,
                          border: Border(
                            left: BorderSide(color: c.cardBorder, width: 0.75),
                            right: BorderSide(color: c.cardBorder, width: 0.75),
                            top: isFirst
                                ? BorderSide(color: c.cardBorder, width: 0.75)
                                : BorderSide.none,
                            bottom: isLast
                                ? BorderSide(color: c.cardBorder, width: 0.75)
                                : BorderSide.none,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _IosFilePreviewRow(
                              operation: op,
                              targetDirectory: plan.targetDirectory,
                              isSelected: ctrl.selectedSourcePaths
                                  .contains(op.sourcePath),
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              onToggleSelected: (val) => ctrl
                                  .toggleOperationSelected(op.sourcePath, val),
                              onExclude: () =>
                                  ctrl.excludeFromBatch(op.sourcePath),
                              onOverrideCategory: (cat) =>
                                  ctrl.overrideOperationCategory(
                                op.sourcePath,
                                cat,
                              ),
                              onDetails: () => _showFileDetailsSheet(
                                context: context,
                                controller: ctrl,
                                operation: op,
                                targetDirectory: plan.targetDirectory,
                              ),
                              onDelete: () => _confirmAndDeleteProposedFile(
                                context: context,
                                controller: ctrl,
                                operation: op,
                              ),
                              onSmartRename: SmartRenameRuleCatalog
                                      .isSupportedExtension(
                                          p.extension(op.sourcePath))
                                  ? () => showSmartRenameSheet(
                                        context: context,
                                        controller: ctrl,
                                        sourcePath: op.sourcePath,
                                      )
                                  : null,
                            ),
                            if (!isLast)
                              Divider(
                                height: 1,
                                thickness: 0.75,
                                indent: 54,
                                color: c.hairlineDivider,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ],
    );
      },
    );
  }
}

class _QuickFolderChip extends StatelessWidget {
  const _QuickFolderChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isDark,
    required this.reduceTransparency,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return GlassButton.custom(
      onTap: onTap,
      height: 38,
      useOwnLayer: false,
      surfaceStyle: GlassSurfaceStyle.solid,
      style: selected ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
      tintColor: selected ? c.accentBlue : c.cardSurface,
      color: selected ? c.accentBlue : c.cardSurface,
      size: GlassButtonSize.small,
      shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
      stretch: 0.08,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: selected ? Colors.white : c.iconMuted,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: _IosTypography.button(
              isDark,
              fontSize: 13,
              color: selected ? Colors.white : c.primaryText,
            ),
          ),
        ],
      ),
    );
  }
}

class _IosFilePreviewRow extends StatelessWidget {
  const _IosFilePreviewRow({
    required this.operation,
    required this.targetDirectory,
    required this.isSelected,
    required this.isDark,
    required this.reduceTransparency,
    required this.onToggleSelected,
    required this.onExclude,
    required this.onOverrideCategory,
    required this.onDetails,
    required this.onDelete,
    this.onSmartRename,
  });

  final MoveOperation operation;
  final String targetDirectory;
  final bool isSelected;
  final bool isDark;
  final bool reduceTransparency;
  final ValueChanged<bool> onToggleSelected;
  final VoidCallback onExclude;
  final ValueChanged<String> onOverrideCategory;
  final VoidCallback onDetails;
  final VoidCallback onDelete;
  final VoidCallback? onSmartRename;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final isSkip = operation.action == OperationAction.skip;
    final isDup = operation.action == OperationAction.moveDuplicate;
    final isArchive = operation.action == OperationAction.archive;
    final fileName = p.basename(operation.sourcePath);
    final relDest = p.relative(operation.destinationPath, from: targetDirectory);
    final destText = isSkip ? operation.reason : relDest;

    final pillLabel = isDup
        ? 'Duplicate'
        : (isArchive ? 'Archive' : (isSkip ? 'Skipped' : operation.category));
    final (pillBg, pillFg) = isDup
        ? (c.duplicateBg, c.duplicateFg)
        : isArchive
            ? (c.archiveBg, c.archiveFg)
            : isSkip
                ? (c.skipBg, c.skipFg)
                : (c.categoryBg, c.categoryFg);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 58),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: isSkip
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      onToggleSelected(!isSelected);
                    },
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSkip
                          ? c.skipBg
                          : (isSelected ? c.accentBlue : Colors.transparent),
                      border: Border.all(
                        color: isSkip
                            ? c.cardBorder
                            : (isSelected ? c.accentBlue : c.iconMuted),
                        width: 1.5,
                      ),
                    ),
                    child: isSelected && !isSkip
                        ? const Icon(
                            CupertinoIcons.check_mark,
                            size: 12,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    overflow: TextOverflow.ellipsis,
                    style: _IosTypography.body(isDark),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isSkip ? destText : '→ $destText',
                    overflow: TextOverflow.ellipsis,
                    style: _IosTypography.mono(
                      isDark,
                      fontSize: 11.5,
                      color: c.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    children: [
                      _MutedPill(
                        label: pillLabel,
                        bgColor: pillBg,
                        fgColor: pillFg,
                      ),
                      if (operation.usedAi)
                        _MutedPill(
                          label: 'AI',
                          bgColor: c.aiBg,
                          fgColor: c.aiFg,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (!isSkip)
              GlassMenu(
                useRootOverlay: true,
                menuWidth: 244,
                menuBorderRadius: 18,
                menuPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                opaqueColor: c.menuOpaqueColor,
                border: BorderSide(color: c.overlayBorder, width: 1),
                selectionColor:
                    c.accentBlue.withValues(alpha: isDark ? 0.24 : 0.14),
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
                      height: 45,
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
                    title: 'Exclude from batch',
                    height: 45,
                    icon: Icon(
                      CupertinoIcons.eye_slash,
                      size: 17,
                      color: c.iconMuted,
                    ),
                    titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onExclude();
                    },
                  ),
                  GlassMenuItem(
                    title: 'Move to Finance',
                    height: 45,
                    icon: Icon(
                      CupertinoIcons.folder,
                      size: 17,
                      color: c.iconMuted,
                    ),
                    titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onOverrideCategory('Finance');
                    },
                  ),
                  GlassMenuItem(
                    title: 'Move to Documents',
                    height: 45,
                    icon: Icon(
                      CupertinoIcons.doc_text,
                      size: 17,
                      color: c.iconMuted,
                    ),
                    titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onOverrideCategory('Documents');
                    },
                  ),
                  GlassMenuItem(
                    title: 'Details',
                    height: 45,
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
                    height: 45,
                    isDestructive: true,
                    icon: Icon(
                      CupertinoIcons.trash,
                      size: 17,
                      color: c.destructiveRed,
                    ),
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
              ),
          ],
        ),
      ),
    );
  }
}

class _IosHistoryTab extends StatelessWidget {
  const _IosHistoryTab({
    super.key,
    required this.controller,
    required this.titleController,
    this.onOpenSettings,
  });

  final MobileController controller;
  final GlassLargeTitleController titleController;
  final VoidCallback? onOpenSettings;

  Future<void> _confirmUndo(BuildContext context, {String? batchId}) async {
    final ctrl = controller;
    final c = _IosColors(
      ctrl.isDarkMode,
      reduceTransparency: ctrl.reduceTransparency,
    );
    await GlassDialog.show<void>(
      context: context,
      quality: ctrl.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: batchId == null ? 'Undo Last Batch?' : 'Undo Batch?',
      message: 'Restore moved files back to their original folder locations?',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Undo Batch',
          isDestructive: true,
          isPrimary: true,
          onPressed: () async {
            Navigator.of(context).pop();
            await showIosOperationHud<BatchLog?>(
              context: context,
              appController: ctrl,
              activeTitle: 'Restoring...',
              initialTotal: 0,
              accentColor: c.accentBlue,
              task: (_) => batchId == null
                  ? ctrl.undoLast()
                  : ctrl.undoBatch(batchId),
              onResult: (log, hud) {
                if (log == null) {
                  hud.markCompleted(
                    title: 'Nothing to Undo',
                    subtitle: 'No active batch found',
                  );
                } else if (log.failureCount == 0) {
                  hud.markCompleted(
                    title: 'Restored',
                    subtitle: 'Restored ${CleanerController.pluralize(log.successCount, 'file')}',
                  );
                } else {
                  hud.markPartialError(
                    title: 'Partially Restored',
                    subtitle:
                        '${log.successCount} restored · ${log.failureCount} skipped',
                  );
                }
              },
            );
          },
        ),
      ],
    );
  }

  void _openBatchDiffSheet(BuildContext context, HistoryIndexEntry entry) {
    final ctrl = controller;
    final isDark = ctrl.isDarkMode;
    final c = _IosColors(isDark, reduceTransparency: ctrl.reduceTransparency);
    final batchFuture = ctrl.loadBatchDetails(entry.batchId);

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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: FutureBuilder<BatchLog?>(
              future: batchFuture,
              initialData: ctrl.getBatchDetails(entry.batchId),
              builder: (_, snapshot) {
                final batch = snapshot.data;
                final loading =
                    snapshot.connectionState == ConnectionState.waiting &&
                        batch == null;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Batch ${entry.batchId.substring(0, 8)}',
                      style: _IosTypography.title(isDark),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${ctrl.friendlyDirectoryLabel(entry.targetDirectory)} · ${CleanerController.pluralize(entry.moveCount, 'file')}',
                      style: _IosTypography.secondary(isDark),
                    ),
                    const SizedBox(height: 14),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: CupertinoActivityIndicator()),
                      )
                    else if (batch == null || batch.moves.isEmpty)
                      Text(
                        'No move records found.',
                        style: _IosTypography.secondary(isDark),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 300),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const BouncingScrollPhysics(),
                          itemCount: batch.moves.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, color: c.hairlineDivider),
                          itemBuilder: (_, idx) {
                            final move = batch.moves[idx];
                            final src = p.basename(move.sourcePath);
                            final dst = p.relative(
                              move.destinationPath,
                              from: batch.targetDirectory,
                            );
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(src, style: _IosTypography.body(isDark)),
                                  Text(
                                    '→ $dst',
                                    style: _IosTypography.mono(
                                      isDark,
                                      fontSize: 11.5,
                                      color: c.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        GlassButton.custom(
                          onTap: () => Navigator.of(sheetCtx).pop(),
                          surfaceStyle: GlassSurfaceStyle.solid,
                          color: c.inputFill,
                          size: GlassButtonSize.medium,
                          shape:
                              const LiquidRoundedSuperellipse(borderRadius: 14),
                          child:
                              Text('Close', style: _IosTypography.button(isDark)),
                        ),
                        if (!entry.undone) ...[
                          const SizedBox(width: 10),
                          GlassButton.custom(
                            onTap: () {
                              Navigator.of(sheetCtx).pop();
                              _confirmUndo(context, batchId: entry.batchId);
                            },
                            surfaceStyle: GlassSurfaceStyle.solid,
                            color: c.destructiveRed,
                            style: GlassButtonStyle.prominent,
                            tintColor: c.destructiveRed,
                            size: GlassButtonSize.medium,
                            shape:
                                const LiquidRoundedSuperellipse(borderRadius: 14),
                            child: Text(
                              'Undo Batch',
                              style: _IosTypography.button(
                                isDark,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isDark = controller.isDarkMode;
        final reduceTransparency = controller.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final entries = controller.historyEntries;
        final hasUndoable = entries.any((e) => !e.undone);

        return CustomScrollView(
      controller: titleController.scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: MediaQuery.paddingOf(context).top + 48.0,
          ),
        ),
        GlassLargeTitle(
          text: 'History',
          controller: titleController,
          fontSize: 32,
          letterSpacing: -0.8,
          padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 10),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasUndoable) ...[
                GlassButton.custom(
                  onTap: () => _confirmUndo(context),
                  useOwnLayer: !reduceTransparency,
                  surfaceStyle: c.floatingSurfaceStyle,
                  style: GlassButtonStyle.prominent,
                  tintColor: c.accentBlue,
                  color: reduceTransparency ? c.accentBlue : null,
                  size: GlassButtonSize.small,
                  shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
                  child: Text(
                    'Undo Last Batch',
                    style: _IosTypography.button(
                      isDark,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              _SettingsHeaderButton(
                isDark: isDark,
                reduceTransparency: reduceTransparency,
                onTap: () => onOpenSettings?.call(),
              ),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListenableBuilder(
                  listenable: controller.smartRename,
                  builder: (ctx, _) {
                    final sr = controller.smartRename;
                    final renameCount = sr.historyBatches.length;
                    final hasInterrupted = sr.recoveredBatches.isNotEmpty;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _IosGroupedCard(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  CupertinoIcons.wand_stars,
                                  size: 18,
                                  color: c.aiFg,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Smart Rename History ($renameCount)',
                                    style: _IosTypography.body(isDark),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => showRenameHistorySheet(
                                    context: context,
                                    controller: controller,
                                  ),
                                  child: _MutedPill(
                                    label: 'View & Undo',
                                    bgColor: c.aiBg,
                                    fgColor: c.aiFg,
                                  ),
                                ),
                              ],
                            ),
                            if (hasInterrupted) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Recovered interrupted rename batch after restart.',
                                style: _IosTypography.secondary(isDark)
                                    .copyWith(color: c.warningFg),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (entries.isEmpty)
                  _IosGroupedCard(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        Text(
                          'No History Yet',
                          style: _IosTypography.title(isDark),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Executed file batches appear here so you can inspect or undo them anytime.',
                          textAlign: TextAlign.center,
                          style: _IosTypography.secondary(isDark),
                        ),
                      ],
                    ),
                  )
                else
                  _IosGroupedCard(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    child: Column(
                      children: [
                        for (var i = 0; i < entries.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              indent: 16,
                              color: c.hairlineDivider,
                            ),
                          RepaintBoundary(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  _openBatchDiffSheet(context, entries[i]),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 62),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        entries[i].undone
                                            ? CupertinoIcons
                                                .arrow_uturn_left_circle
                                            : CupertinoIcons
                                                .checkmark_seal_fill,
                                        size: 20,
                                        color: entries[i].undone
                                            ? c.tertiaryText
                                            : CupertinoColors.systemGreen,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${CleanerController.pluralize(entries[i].moveCount, 'file')} · ${controller.friendlyDirectoryLabel(entries[i].targetDirectory)}',
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  _IosTypography.body(isDark),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              entries[i]
                                                  .executedAt
                                                  .toLocal()
                                                  .toString()
                                                  .split('.')
                                                  .first,
                                              style: _IosTypography.secondary(
                                                isDark,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      _MutedPill(
                                        label: entries[i].undone
                                            ? 'Undone'
                                            : 'Active',
                                        bgColor: entries[i].undone
                                            ? c.skipBg
                                            : c.activeBg,
                                        fgColor: entries[i].undone
                                            ? c.skipFg
                                            : c.activeFg,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
      },
    );
  }
}

class _IosSettingsTab extends StatefulWidget {
  const _IosSettingsTab({
    required this.controller,
    required this.titleController,
    this.bottomPadding = 112.0,
  });

  final MobileController controller;
  final GlassLargeTitleController titleController;
  final double bottomPadding;

  @override
  State<_IosSettingsTab> createState() => _IosSettingsTabState();
}

class _IosSettingsTabState extends State<_IosSettingsTab> {
  final TextEditingController _endpointController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _timeoutController = TextEditingController();
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    _syncFields();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadApiKey());
    });
  }

  void _syncFields() {
    _endpointController.text = widget.controller.aiEndpoint;
    _modelController.text = widget.controller.aiModel;
    _timeoutController.text = widget.controller.aiTimeoutMs.toString();
  }

  Future<void> _loadApiKey() async {
    final key = await widget.controller.refreshStoredApiKeyState();
    if (!mounted) return;
    _apiKeyController.text = key ?? '';
  }

  @override
  void dispose() {
    _endpointController.dispose();
    _modelController.dispose();
    _apiKeyController.dispose();
    _timeoutController.dispose();
    super.dispose();
  }

  Future<void> _onSelectProvider(AiProvider provider) async {
    await widget.controller.setAiProvider(provider);
    if (!mounted) return;
    _syncFields();
    await _loadApiKey();
  }

  Future<void> _saveApiKey() async {
    final raw = _apiKeyController.text.trim();
    if (raw.isEmpty) {
      GlassToast.show(
        context,
        message: 'Enter an API key first.',
        type: GlassToastType.warning,
      );
      return;
    }
    final ok = await widget.controller.saveApiKey(raw);
    HapticFeedback.selectionClick();
    if (!mounted) return;
    GlassToast.show(
      context,
      message: ok
          ? 'Saved ${widget.controller.aiProvider.shortLabel} key in KeyStore.'
          : (widget.controller.secretStoreWarning ?? 'Failed to save key.'),
      type: ok ? GlassToastType.success : GlassToastType.error,
    );
  }

  Future<void> _deleteApiKey() async {
    final ok = await widget.controller.deleteApiKey();
    if (!mounted) return;
    if (ok) _apiKeyController.clear();
    GlassToast.show(
      context,
      message: ok
          ? 'Cleared API key.'
          : (widget.controller.secretStoreWarning ?? 'Failed to clear key.'),
      type: ok ? GlassToastType.info : GlassToastType.error,
    );
  }

  Future<void> _testConnection() async {
    final entered = _apiKeyController.text.trim();
    final status = await widget.controller.testAiConnection(
      endpointOverride: _endpointController.text,
      modelOverride: _modelController.text,
      timeoutMsOverride: int.tryParse(_timeoutController.text.trim()),
      apiKeyOverride: entered.isNotEmpty ? entered : null,
    );
    if (!mounted) return;
    GlassToast.show(
      context,
      message: status.message,
      type: status.isConnected
          ? GlassToastType.success
          : (status.state == AiConnectionState.missingKey ||
                  status.state == AiConnectionState.rateLimited
              ? GlassToastType.warning
              : GlassToastType.error),
    );
  }

  Future<void> _saveConfig() async {
    final ctrl = widget.controller;
    ctrl.updateAiSettings(
      endpoint: _endpointController.text,
      model: _modelController.text,
      timeoutMs: int.tryParse(_timeoutController.text.trim()),
    );
    if (ctrl.endpointValidationError != null) {
      GlassToast.show(
        context,
        message: ctrl.endpointValidationError!,
        type: GlassToastType.error,
      );
      return;
    }
    final ok = await ctrl.persistCurrentConfig();
    if (!mounted) return;
    GlassToast.show(
      context,
      message: ok ? 'Saved configuration.' : (ctrl.errorMessage ?? 'Save failed'),
      type: ok ? GlassToastType.success : GlassToastType.error,
    );
  }

  void _openAddRuleSheet(GlassMorphAnchor anchor) {
    final categoryCtrl = TextEditingController();
    final patternCtrl = TextEditingController();
    final priorityCtrl = TextEditingController(text: '90');
    final extsCtrl = TextEditingController();
    var ruleKind = 0;
    final isDark = widget.controller.isDarkMode;
    final c = _IosColors(isDark);

    GlassModalSheet.show<void>(
      context: context,
      morphFrom: anchor,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: StatefulBuilder(
            builder: (sheetCtx, setSheetState) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Add Rule', style: _IosTypography.title(isDark)),
                  const SizedBox(height: 12),
                  GlassSegmentedControl(
                    selectedIndex: ruleKind,
                    onSegmentSelected: (i) => setSheetState(() => ruleKind = i),
                    selectedTextStyle: _IosTypography.button(isDark),
                    unselectedTextStyle: _IosTypography.button(
                      isDark,
                      color: c.secondaryText,
                    ),
                    segments: const [
                      GlassSegment(label: 'Keyword Regex'),
                      GlassSegment(label: 'Extension'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GlassTextField(
                    controller: categoryCtrl,
                    placeholder: 'Target Category (e.g. Finance)',
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.inputFill,
                    textStyle: _IosTypography.body(isDark),
                    placeholderStyle: _IosTypography.secondary(isDark),
                  ),
                  const SizedBox(height: 10),
                  if (ruleKind == 0) ...[
                    GlassTextField(
                      controller: patternCtrl,
                      placeholder: 'Regex Pattern (e.g. invoice|tax)',
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      textStyle: _IosTypography.mono(isDark),
                      placeholderStyle: _IosTypography.secondary(isDark),
                    ),
                    const SizedBox(height: 10),
                    GlassTextField(
                      controller: priorityCtrl,
                      placeholder: 'Priority (e.g. 90)',
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      textStyle: _IosTypography.body(isDark),
                      placeholderStyle: _IosTypography.secondary(isDark),
                    ),
                  ] else
                    GlassTextField(
                      controller: extsCtrl,
                      placeholder:
                          'Extensions comma-separated (e.g. epub, mobi)',
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      textStyle: _IosTypography.mono(isDark),
                      placeholderStyle: _IosTypography.secondary(isDark),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GlassButton.custom(
                        onTap: () => Navigator.of(sheetCtx).pop(),
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.inputFill,
                        size: GlassButtonSize.medium,
                        shape:
                            const LiquidRoundedSuperellipse(borderRadius: 14),
                        child: Text(
                          'Cancel',
                          style: _IosTypography.button(isDark),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GlassButton.custom(
                        onTap: () async {
                          final cat = categoryCtrl.text.trim();
                          if (cat.isEmpty) return;
                          if (ruleKind == 0) {
                            final pat = patternCtrl.text.trim();
                            if (pat.isEmpty) return;
                            widget.controller.addKeywordRule(
                              KeywordRule(
                                pattern: pat,
                                targetCategory: cat,
                                priority:
                                    int.tryParse(priorityCtrl.text.trim()) ??
                                        90,
                              ),
                            );
                          } else {
                            widget.controller.upsertExtensionCategory(
                              cat,
                              extsCtrl.text.split(','),
                            );
                          }
                          await widget.controller.persistCurrentConfig();
                          if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        },
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.accentBlue,
                        style: GlassButtonStyle.prominent,
                        tintColor: c.accentBlue,
                        size: GlassButtonSize.medium,
                        shape:
                            const LiquidRoundedSuperellipse(borderRadius: 14),
                        child: Text(
                          'Save Rule',
                          style: _IosTypography.button(
                            isDark,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      categoryCtrl.dispose();
      patternCtrl.dispose();
      priorityCtrl.dispose();
      extsCtrl.dispose();
    });
  }

  void _openPrivacyPolicySheet() {
    final isDark = widget.controller.isDarkMode;
    final c = _IosColors(isDark);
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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Privacy Policy', style: _IosTypography.title(isDark)),
                const SizedBox(height: 6),
                Text(
                  'Policy URL: $kPrivacyPolicyUrl',
                  style: _IosTypography.mono(
                    isDark,
                    fontSize: 11.5,
                    color: c.secondaryText,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Text(
                      kPrivacyPolicyBody,
                      style: _IosTypography.secondary(isDark),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                GlassButton.custom(
                  onTap: () => Navigator.of(sheetCtx).pop(),
                  surfaceStyle: GlassSurfaceStyle.solid,
                  color: c.inputFill,
                  size: GlassButtonSize.medium,
                  shape: const LiquidRoundedSuperellipse(borderRadius: 14),
                  child: Text('Close', style: _IosTypography.button(isDark)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cfg = ctrl.config;
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

        final (statusBg, statusFg) = switch (ctrl.effectiveConnectionState) {
          AiConnectionState.connected => (c.activeBg, c.activeFg),
          AiConnectionState.missingKey ||
          AiConnectionState.rateLimited =>
            (c.warningBg, c.warningFg),
          AiConnectionState.invalidKey ||
          AiConnectionState.offline =>
            (c.offlineBg, c.offlineFg),
        };

        return CustomScrollView(
      controller: widget.titleController.scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: MediaQuery.paddingOf(context).top + 48.0,
          ),
        ),
        GlassLargeTitle(
          text: 'Rules & AI',
          controller: widget.titleController,
          fontSize: 32,
          letterSpacing: -0.8,
          padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 10),
          trailing: GlassMorphTrigger(
            builder: (ctx, anchor) => GlassButton.custom(
              onTap: () => _openAddRuleSheet(anchor),
              useOwnLayer: !reduceTransparency,
              surfaceStyle: c.floatingSurfaceStyle,
              style: GlassButtonStyle.prominent,
              tintColor: c.accentBlue,
              color: reduceTransparency ? c.accentBlue : null,
              size: GlassButtonSize.small,
              shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
              child: Text(
                'Add Rule',
                style: _IosTypography.button(
                  isDark,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, widget.bottomPadding),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Text('APPEARANCE', style: _IosTypography.microLabel(isDark)),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.moon_stars_fill,
                      color: c.iconMuted,
                    ),
                    title: Text('Dark Mode', style: _IosTypography.body(isDark)),
                    trailing: GlassSwitch(
                      value: ctrl.isDarkMode,
                      onChanged: (v) {
                        HapticFeedback.selectionClick();
                        ctrl.setDarkMode(v);
                      },
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.circle_lefthalf_fill,
                      color: c.iconMuted,
                    ),
                    title: Text(
                      'Reduce Transparency',
                      style: _IosTypography.body(isDark),
                    ),
                    subtitle: Text(
                      'Use solid opaque surfaces instead of frosted glass',
                      style: _IosTypography.secondary(isDark),
                    ),
                    trailing: GlassSwitch(
                      value: ctrl.reduceTransparency,
                      onChanged: (v) {
                        HapticFeedback.selectionClick();
                        ctrl.setReduceTransparency(v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              Text('STORAGE ACCESS', style: _IosTypography.microLabel(isDark)),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.folder_fill,
                      color: ctrl.hasAllFilesAccess ? c.activeFg : c.warningFg,
                    ),
                    title: Text(
                      'All Files Access',
                      style: _IosTypography.body(isDark),
                    ),
                    subtitle: Text(
                      ctrl.hasAllFilesAccess
                          ? 'Granted · Direct access to Downloads & shared storage'
                          : 'Not granted · Tap Manage to allow access',
                      style: _IosTypography.secondary(isDark),
                    ),
                    trailing: GlassButton.custom(
                      onTap: () => ctrl.requestAllFilesAccess(),
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      size: GlassButtonSize.small,
                      shape:
                          const LiquidRoundedSuperellipse(borderRadius: 1000),
                      child: Text(
                        'Manage',
                        style: _IosTypography.button(isDark, fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              Text('SMART RENAME', style: _IosTypography.microLabel(isDark)),
              const SizedBox(height: 8),
              ListenableBuilder(
                listenable: ctrl.smartRename,
                builder: (ctx, _) {
                  final sr = ctrl.smartRename;
                  return GlassGroupedSection(
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.cardSurface,
                    margin: EdgeInsets.zero,
                    children: [
                      GlassListTile(
                        leading: Icon(
                          CupertinoIcons.wand_stars,
                          color: c.aiFg,
                        ),
                        title: Text(
                          'Naming Preferences',
                          style: _IosTypography.body(isDark),
                        ),
                        subtitle: Text(
                          '${sr.preferences.namingStyle.label} · ${sr.previewExample()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _IosTypography.secondary(isDark),
                        ),
                        trailing: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 15,
                          color: c.tertiaryText,
                        ),
                        onTap: () => openRenamePreferencesScreen(
                          context: context,
                          controller: ctrl,
                        ),
                      ),
                      GlassListTile(
                        leading: Icon(
                          CupertinoIcons.clock,
                          color: c.iconMuted,
                        ),
                        title: Text(
                          'Rename History & Undo',
                          style: _IosTypography.body(isDark),
                        ),
                        subtitle: Text(
                          '${sr.historyBatches.length} recorded rename batch(es)',
                          style: _IosTypography.secondary(isDark),
                        ),
                        trailing: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 15,
                          color: c.tertiaryText,
                        ),
                        onTap: () => showRenameHistorySheet(
                          context: context,
                          controller: ctrl,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),

              Text(
                'AI ASSISTANT (BYOK HTTPS)',
                style: _IosTypography.microLabel(isDark),
              ),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  GlassListTile(
                    leading: Icon(CupertinoIcons.bolt_fill, color: c.iconMuted),
                    title: Text('Provider', style: _IosTypography.body(isDark)),
                    trailing: _IosPullDownButton<AiProvider>(
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      insideSolidCard: true,
                      icon: CupertinoIcons.bolt_fill,
                      label: ctrl.aiProvider.displayName,
                      selectedValue: ctrl.aiProvider,
                      onSelected: _onSelectProvider,
                      options: [
                        for (final pr
                            in MobileController.supportedMobileProviders)
                          _PullDownOption(
                            value: pr,
                            label: pr.displayName,
                            icon: CupertinoIcons.cloud,
                          ),
                      ],
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(CupertinoIcons.link, color: c.iconMuted),
                    title: Text(
                      'HTTPS Endpoint URL',
                      style: _IosTypography.body(isDark),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 6),
                        GlassTextField(
                          controller: _endpointController,
                          placeholder: ctrl.aiProvider.defaultEndpoint,
                          color: c.inputFill,
                          textStyle: _IosTypography.mono(isDark),
                          placeholderStyle: _IosTypography.secondary(isDark),
                          onChanged: ctrl.validateAndSetEndpoint,
                        ),
                        if (ctrl.endpointValidationError != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            ctrl.endpointValidationError!,
                            style: _IosTypography.secondary(isDark)
                                .copyWith(color: c.offlineFg),
                          ),
                        ],
                      ],
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(CupertinoIcons.cube_box, color: c.iconMuted),
                    title: Text('Model', style: _IosTypography.body(isDark)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: GlassTextField(
                        controller: _modelController,
                        placeholder: ctrl.aiProvider.defaultModel,
                        color: c.inputFill,
                        textStyle: _IosTypography.mono(isDark),
                        placeholderStyle: _IosTypography.secondary(isDark),
                      ),
                    ),
                    trailing: _IosPullDownButton<String>(
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      insideSolidCard: true,
                      icon: CupertinoIcons.cube_box,
                      label: 'Preset',
                      menuWidth: 220,
                      selectedValue: ctrl.aiModel,
                      onSelected: (model) {
                        _modelController.text = model;
                        ctrl.updateAiSettings(model: model);
                        ctrl.persistCurrentConfig();
                      },
                      options: [
                        for (final m in ctrl.aiProvider.presetModels)
                          _PullDownOption(
                            value: m,
                            label: m,
                            icon: CupertinoIcons.cube,
                          ),
                      ],
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.lock_shield_fill,
                      color: c.iconMuted,
                    ),
                    title: Row(
                      children: [
                        Text('API Key', style: _IosTypography.body(isDark)),
                        const SizedBox(width: 8),
                        _MutedPill(
                          label: ctrl.hasStoredApiKey ? 'Saved' : 'Not Set',
                          bgColor:
                              ctrl.hasStoredApiKey ? c.activeBg : c.warningBg,
                          fgColor:
                              ctrl.hasStoredApiKey ? c.activeFg : c.warningFg,
                        ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 6),
                        GlassTextField(
                          controller: _apiKeyController,
                          obscureText: _obscureApiKey,
                          placeholder:
                              'Enter ${ctrl.aiProvider.shortLabel} API key',
                          suffixIcon: Icon(
                            _obscureApiKey
                                ? CupertinoIcons.eye
                                : CupertinoIcons.eye_slash,
                            size: 16,
                            color: c.iconMuted,
                          ),
                          onSuffixTap: () => setState(
                            () => _obscureApiKey = !_obscureApiKey,
                          ),
                          color: c.inputFill,
                          textStyle: _IosTypography.mono(isDark),
                          placeholderStyle: _IosTypography.secondary(isDark),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Stored securely in Android KeyStore — never saved in rules.yaml',
                          style: _IosTypography.secondary(isDark),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            GlassButton.custom(
                              onTap: _saveApiKey,
                              surfaceStyle: GlassSurfaceStyle.solid,
                              color: c.inputFill,
                              size: GlassButtonSize.small,
                              shape: const LiquidRoundedSuperellipse(
                                borderRadius: 1000,
                              ),
                              child: Text(
                                'Save Key',
                                style: _IosTypography.button(
                                  isDark,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _IosCircleIconButton(
                              icon: CupertinoIcons.trash,
                              isDark: isDark,
                              isDestructive: true,
                              onPressed: _deleteApiKey,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.shield_lefthalf_fill,
                      color: c.iconMuted,
                    ),
                    title: Text(
                      'Send text snippets to cloud AI',
                      style: _IosTypography.body(isDark),
                    ),
                    subtitle: Text(
                      'When off, only filenames and extensions are sent',
                      style: _IosTypography.secondary(isDark),
                    ),
                    trailing: GlassSwitch(
                      value: ctrl.sendFileSnippetsToCloud,
                      onChanged: (v) async {
                        HapticFeedback.selectionClick();
                        ctrl.setSendFileSnippetsToCloud(v);
                        await ctrl.persistCurrentConfig();
                      },
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(CupertinoIcons.timer, color: c.iconMuted),
                    title: Text(
                      'Request Timeout (ms)',
                      style: _IosTypography.body(isDark),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: GlassTextField(
                        controller: _timeoutController,
                        placeholder: '10000',
                        color: c.inputFill,
                        textStyle: _IosTypography.mono(isDark),
                        placeholderStyle: _IosTypography.secondary(isDark),
                      ),
                    ),
                  ),
                  GlassListTile(
                    title: Row(
                      children: [
                        Text('Status', style: _IosTypography.body(isDark)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: _MutedPill(
                            label: ctrl.aiDetailedStatusText,
                            bgColor: statusBg,
                            fgColor: statusFg,
                          ),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          GlassButton.custom(
                            onTap: _testConnection,
                            enabled: !ctrl.checkingAi,
                            surfaceStyle: GlassSurfaceStyle.solid,
                            color: c.inputFill,
                            size: GlassButtonSize.small,
                            shape: const LiquidRoundedSuperellipse(
                              borderRadius: 1000,
                            ),
                            child: Text(
                              ctrl.checkingAi
                                  ? 'Testing...'
                                  : 'Test Connection',
                              style: _IosTypography.button(
                                isDark,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          GlassButton.custom(
                            onTap: _saveConfig,
                            surfaceStyle: GlassSurfaceStyle.solid,
                            color: c.accentBlue,
                            style: GlassButtonStyle.prominent,
                            tintColor: c.accentBlue,
                            size: GlassButtonSize.small,
                            shape: const LiquidRoundedSuperellipse(
                              borderRadius: 1000,
                            ),
                            child: Text(
                              'Save',
                              style: _IosTypography.button(
                                isDark,
                                fontSize: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      'KEYWORD REGEX RULES (${cfg.keywordRules.length})',
                      overflow: TextOverflow.ellipsis,
                      style: _IosTypography.microLabel(isDark),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => ctrl.resetRulesToDefaults(),
                    child: Text(
                      'Reset Defaults',
                      style: _IosTypography.secondary(isDark)
                          .copyWith(color: c.destructiveRed),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < cfg.keywordRules.length; i++)
                    GlassListTile(
                      leading: Icon(CupertinoIcons.tag_fill, color: c.iconMuted),
                      title: Text(
                        cfg.keywordRules[i].targetCategory,
                        style: _IosTypography.body(isDark),
                      ),
                      subtitle: Text(
                        cfg.keywordRules[i].pattern,
                        style: _IosTypography.mono(
                          isDark,
                          fontSize: 11.5,
                          color: c.secondaryText,
                        ),
                      ),
                      trailing: _IosCircleIconButton(
                        icon: CupertinoIcons.trash,
                        isDark: isDark,
                        isDestructive: true,
                        onPressed: () async {
                          ctrl.removeKeywordRuleAt(i);
                          await ctrl.persistCurrentConfig();
                        },
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),

              Text('ABOUT & PRIVACY', style: _IosTypography.microLabel(isDark)),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.shield_fill,
                      color: c.iconMuted,
                    ),
                    title: Text(
                      'Privacy Policy',
                      style: _IosTypography.body(isDark),
                    ),
                    subtitle: Text(
                      kPrivacyPolicyUrl,
                      style: _IosTypography.mono(
                        isDark,
                        fontSize: 11.5,
                        color: c.secondaryText,
                      ),
                    ),
                    onTap: _openPrivacyPolicySheet,
                  ),
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.doc_plaintext,
                      color: c.iconMuted,
                    ),
                    title: Text(
                      'Open-Source Licenses',
                      style: _IosTypography.body(isDark),
                    ),
                    subtitle: Text(
                      'Ordo — Smart File & Storage Cleaner · v1.1.2',
                      style: _IosTypography.secondary(isDark),
                    ),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Ordo',
                      applicationVersion: '1.1.2',
                    ),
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
}
