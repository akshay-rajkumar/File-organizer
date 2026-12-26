import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:ordo_core/ordo_core.dart';

import '../controllers/desktop_cleaner_controller.dart';
import '../controllers/ordo_controller.dart';

part 'desktop_clean_tab.dart';
part 'desktop_file_details_sheet.dart';
part 'desktop_progress_hud.dart';

const List<String> _kUiFontFallback = [
  'Inter',
  'SF Pro Display',
  'SF Pro Text',
  '-apple-system',
  'sans-serif',
];

const List<String> _kMonoFontFallback = [
  'JetBrains Mono',
  'SF Mono',
  'monospace',
];

const Color _kMacBlue = Color(0xFF0A84FF);
const Color _kMacAmber = Color(0xFFFF9F0A);

class _MacColors {
  const _MacColors(this.isDark, {this.reduceTransparency = false});

  final bool isDark;
  final bool reduceTransparency;

  Color get primaryText =>
      isDark ? const Color(0xFFF5F5F7) : const Color(0xFF1D1D1F);

  Color get secondaryText =>
      isDark ? Colors.white.withValues(alpha: 0.60) : const Color(0xFF6E6E73);

  Color get tertiaryText => isDark
      ? Colors.white.withValues(alpha: 0.45)
      : Colors.black.withValues(alpha: 0.45);

  Color get monoText =>
      isDark ? Colors.white.withValues(alpha: 0.86) : const Color(0xFF2C2C2E);

  Color get iconPrimary => primaryText;

  Color get iconMuted =>
      isDark ? Colors.white.withValues(alpha: 0.56) : const Color(0xFF6E6E73);

  Color get cardSurface => isDark ? const Color(0xFF1C1C1E) : Colors.white;

  Color get controlSurface => isDark
      ? const Color(0xFF2C2C2E).withValues(alpha: 0.82)
      : Colors.white.withValues(alpha: 0.90);

  Color get inputFill => isDark
      ? const Color(0xFF242427)
      : const Color(0xFFE9E9EE).withValues(alpha: 0.82);

  Color get cardBorder => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.09);

  Color get hairlineDivider => isDark
      ? Colors.white.withValues(alpha: 0.06)
      : Colors.black.withValues(alpha: 0.07);

  Color get rowHover => isDark
      ? Colors.white.withValues(alpha: 0.04)
      : Colors.black.withValues(alpha: 0.035);

  Color get iconButtonBg => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.06);

  Color get iconButtonHoverBg => isDark
      ? Colors.white.withValues(alpha: 0.14)
      : Colors.black.withValues(alpha: 0.10);

  Color get iconButtonFg =>
      isDark ? Colors.white.withValues(alpha: 0.72) : const Color(0xFF3A3A3C);

  Color get iconButtonBorder => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.08);

  Color get destructiveRed =>
      isDark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30);

  Color get disabledText => isDark
      ? Colors.white.withValues(alpha: 0.40)
      : Colors.black.withValues(alpha: 0.35);

  // Overlay surfaces: frosted glass when Reduce Transparency is OFF,
  // 100% solid opaque when Reduce Transparency is ON.
  Color get overlaySolidBg =>
      isDark ? const Color(0xFF2C2C2E) : const Color(0xFFFFFFFF);

  Color get overlayFrostedGlassTint =>
      isDark ? const Color(0x701E1F24) : const Color(0xD8FFFFFF);

  Color? get menuOpaqueColor => reduceTransparency ? overlaySolidBg : null;

  Color get popoverFill =>
      reduceTransparency ? overlaySolidBg : overlayFrostedGlassTint;

  Color get solidButtonFill =>
      isDark ? const Color(0xFF2C2C2E) : Colors.white;

  GlassSurfaceStyle get floatingSurfaceStyle =>
      reduceTransparency ? GlassSurfaceStyle.solid : GlassSurfaceStyle.glass;

  Color get overlayBorder => isDark
      ? Colors.white.withValues(alpha: 0.12)
      : Colors.black.withValues(alpha: 0.10);

  BoxShadow get overlayShadow => BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
        blurRadius: 24,
        offset: const Offset(0, 8),
      );

  LiquidGlassSettings get overlaySettings => LiquidGlassSettings(
        glassColor:
            reduceTransparency ? overlaySolidBg : overlayFrostedGlassTint,
        blur: reduceTransparency ? 0 : 24,
        frost: reduceTransparency ? 0 : 0.35,
        shadow: [overlayShadow],
      );

  // High-contrast semantic pill tokens
  Color get duplicateBg =>
      _kMacAmber.withValues(alpha: isDark ? 0.16 : 0.15);
  Color get duplicateFg =>
      isDark ? const Color(0xFFFFB340) : const Color(0xFF9A5B00);

  Color get categoryBg => (isDark ? const Color(0xFF30B0C7) : _kMacBlue)
      .withValues(alpha: isDark ? 0.15 : 0.11);
  Color get categoryFg =>
      isDark ? const Color(0xFF64D2FF) : const Color(0xFF0055B3);

  Color get archiveBg =>
      const Color(0xFF5E5CE6).withValues(alpha: isDark ? 0.18 : 0.12);
  Color get archiveFg =>
      isDark ? const Color(0xFFA5A3FF) : const Color(0xFF3634A3);

  Color get skipBg =>
      (isDark ? Colors.white : Colors.black).withValues(alpha: 0.07);
  Color get skipFg => isDark
      ? Colors.white.withValues(alpha: 0.56)
      : const Color(0xFF58585D);

  Color get activeBg =>
      const Color(0xFF30D158).withValues(alpha: isDark ? 0.16 : 0.14);
  Color get activeFg =>
      isDark ? const Color(0xFF30D158) : const Color(0xFF196E2E);

  Color get offlineBg =>
      const Color(0xFFFF3B30).withValues(alpha: isDark ? 0.18 : 0.12);
  Color get offlineFg =>
      isDark ? const Color(0xFFFF6961) : const Color(0xFFC81E1E);

  Color get warningBg =>
      _kMacAmber.withValues(alpha: isDark ? 0.16 : 0.15);
  Color get warningFg =>
      isDark ? const Color(0xFFFFB340) : const Color(0xFF9A5B00);

  Color get aiBg =>
      const Color(0xFFBF5AF2).withValues(alpha: isDark ? 0.16 : 0.12);
  Color get aiFg =>
      isDark ? const Color(0xFFDA8FFF) : const Color(0xFF7B2CBF);
}

class _MacTypography {
  static TextStyle base(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.15,
        height: 1.35,
        color: _MacColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle title(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.35,
        height: 1.25,
        color: _MacColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle body(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.15,
        height: 1.35,
        color: _MacColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle secondary(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.05,
        height: 1.35,
        color: _MacColors(isDark).secondaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle microLabel(bool isDark) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: _MacColors(isDark).tertiaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle button(bool isDark, {Color? color}) => TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _kUiFontFallback,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? _MacColors(isDark).primaryText,
        decoration: TextDecoration.none,
      );

  static TextStyle mono(bool isDark, {double fontSize = 12.5, Color? color}) =>
      TextStyle(
        fontFamily: 'JetBrains Mono',
        fontFamilyFallback: _kMonoFontFallback,
        fontSize: fontSize,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: color ?? _MacColors(isDark).monoText,
        decoration: TextDecoration.none,
      );
}

class OrdoApp extends StatelessWidget {
  const OrdoApp({super.key, this.controller});

  final OrdoController? controller;

  @override
  Widget build(BuildContext context) {
    final activeController = controller ?? OrdoController();

    return ListenableBuilder(
      listenable: activeController,
      builder: (context, _) {
        final isDark = activeController.isDarkMode;
        final reduceTransparency = activeController.reduceTransparency;

        return LiquidGlassWidgets.wrap(
          adaptiveQuality: true,
          brightnessResolver: Theme.maybeBrightnessOf,
          theme: activeController.glassThemeData,
          child: GlassAccessibilityScope(
            reduceTransparency: reduceTransparency,
            child: MaterialApp(
              title: 'Ordo',
              debugShowCheckedModeBanner: false,
              themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
              theme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.light,
                fontFamily: 'Inter',
                colorScheme: ColorScheme.fromSeed(
                  seedColor: _kMacBlue,
                  brightness: Brightness.light,
                ),
                textTheme: Typography.englishLike2021.apply(
                  fontFamily: 'Inter',
                  bodyColor: const Color(0xFF1D1D1F),
                  displayColor: const Color(0xFF1D1D1F),
                  decoration: TextDecoration.none,
                ),
              ),
              darkTheme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.dark,
                fontFamily: 'Inter',
                colorScheme: ColorScheme.fromSeed(
                  seedColor: _kMacBlue,
                  brightness: Brightness.dark,
                ),
                textTheme: Typography.englishLike2021.apply(
                  fontFamily: 'Inter',
                  bodyColor: const Color(0xFFF5F5F7),
                  displayColor: const Color(0xFFF5F5F7),
                  decoration: TextDecoration.none,
                ),
              ),
              builder: (context, child) {
                final resolvedDark =
                    Theme.of(context).brightness == Brightness.dark;
                final baseStyle = _MacTypography.base(resolvedDark);
                return CupertinoTheme(
                  data: CupertinoThemeData(
                    brightness:
                        resolvedDark ? Brightness.dark : Brightness.light,
                    primaryColor: _kMacBlue,
                    textTheme: CupertinoTextThemeData(
                      textStyle: baseStyle,
                      actionTextStyle: baseStyle.copyWith(color: _kMacBlue),
                      navTitleTextStyle: _MacTypography.title(resolvedDark),
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: DefaultTextStyle(
                      style: baseStyle,
                      child: child!,
                    ),
                  ),
                );
              },
              home: _OrdoShell(controller: activeController),
            ),
          ),
        );
      },
    );
  }
}

class _OrdoShell extends StatefulWidget {
  const _OrdoShell({required this.controller});

  final OrdoController controller;

  @override
  State<_OrdoShell> createState() => _OrdoShellState();
}

class _OrdoShellState extends State<_OrdoShell> {
  int _selectedTab = 0;

  void _selectTab(int index) {
    if (_selectedTab == index) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedTab = index);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
        final activeBatches =
            ctrl.historyEntries.where((e) => !e.undone).length;

        return GlassPage(
          background: RepaintBoundary(
            child: _MacAmbientBackground(
              isDark: isDark,
              reduceTransparency: reduceTransparency,
            ),
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: DefaultTextStyle(
              style: _MacTypography.base(isDark),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RepaintBoundary(
                    child: _MacSidebar(
                      selectedIndex: _selectedTab,
                      activeBatchCount: activeBatches,
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      onSelectTab: _selectTab,
                      onToggleTheme: () => ctrl.setDarkMode(!isDark),
                    ),
                  ),
                  Container(width: 1, color: c.cardBorder),
                  Expanded(
                    child: _TabEntranceAnimator(
                      activeIndex: _selectedTab,
                      child: IndexedStack(
                        index: _selectedTab,
                        children: [
                          RepaintBoundary(
                            child: _OrganizePage(
                              key: const ValueKey('tab_organize'),
                              controller: ctrl,
                              onConfigureAi: () => _selectTab(3),
                            ),
                          ),
                          RepaintBoundary(
                            child: _DesktopCleanTab(
                              key: const ValueKey('tab_clean'),
                              controller: ctrl,
                            ),
                          ),
                          RepaintBoundary(
                            child: _HistoryPage(
                              key: const ValueKey('tab_history'),
                              controller: ctrl,
                            ),
                          ),
                          RepaintBoundary(
                            child: _RulesPage(
                              key: const ValueKey('tab_rules'),
                              controller: ctrl,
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
        );
      },
    );
  }
}

class _TabEntranceAnimator extends StatefulWidget {
  const _TabEntranceAnimator({
    required this.activeIndex,
    required this.child,
  });

  final int activeIndex;
  final Widget child;

  @override
  State<_TabEntranceAnimator> createState() => _TabEntranceAnimatorState();
}

class _TabEntranceAnimatorState extends State<_TabEntranceAnimator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1.0,
  );

  late final Animation<double> _opacity = Tween<double>(
    begin: 0.90,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.008),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));

  @override
  void didUpdateWidget(covariant _TabEntranceAnimator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex) {
      _anim.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

class _MacSidebar extends StatelessWidget {
  const _MacSidebar({
    required this.selectedIndex,
    required this.activeBatchCount,
    required this.isDark,
    required this.reduceTransparency,
    required this.onSelectTab,
    required this.onToggleTheme,
  });

  final int selectedIndex;
  final int activeBatchCount;
  final bool isDark;
  final bool reduceTransparency;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final sidebarFill = reduceTransparency
        ? (isDark ? const Color(0xFF1C1C1E) : Colors.white)
        : (isDark
            ? const Color(0xFF18191E).withValues(alpha: 0.60)
            : const Color(0xFFF6F6FA).withValues(alpha: 0.66));

    final content = Container(
      width: 216,
      color: sidebarFill,
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 18),
      child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: _kMacBlue.withValues(alpha: 0.30),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/branding/ordo_icon.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Ordo',
                        overflow: TextOverflow.ellipsis,
                        style: _MacTypography.title(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('WORKSPACE', style: _MacTypography.microLabel(isDark)),
              ),
              const SizedBox(height: 8),
              _SidebarNavItem(
                icon: CupertinoIcons.folder_fill,
                label: 'Organize',
                selected: selectedIndex == 0,
                isDark: isDark,
                onTap: () => onSelectTab(0),
              ),
              const SizedBox(height: 4),
              _SidebarNavItem(
                icon: CupertinoIcons.sparkles,
                label: 'Clean',
                selected: selectedIndex == 1,
                isDark: isDark,
                onTap: () => onSelectTab(1),
              ),
              const SizedBox(height: 4),
              _SidebarNavItem(
                icon: CupertinoIcons.clock_fill,
                label: 'History & Undo',
                badgeCount: activeBatchCount,
                selected: selectedIndex == 2,
                isDark: isDark,
                onTap: () => onSelectTab(2),
              ),
              const SizedBox(height: 4),
              _SidebarNavItem(
                icon: CupertinoIcons.slider_horizontal_3,
                label: 'Rules & AI',
                selected: selectedIndex == 3,
                isDark: isDark,
                onTap: () => onSelectTab(3),
              ),
              const Spacer(),
              _SidebarThemeToggle(
                isDark: isDark,
                onTap: onToggleTheme,
              ),
            ],
          ),
    );

    if (reduceTransparency) {
      return content;
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: content,
      ),
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final c = _MacColors(isDark);
    final bgColor = widget.selected
        ? _kMacBlue.withValues(alpha: isDark ? 0.22 : 0.14)
        : (_hovered ? c.rowHover : Colors.transparent);

    final fgColor = widget.selected
        ? (isDark ? const Color(0xFFF5F5F7) : const Color(0xFF0055B3))
        : (isDark
            ? Colors.white.withValues(alpha: 0.80)
            : c.primaryText.withValues(alpha: 0.85));

    final iconColor = widget.selected ? _kMacBlue : c.iconMuted;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 16, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  style: _MacTypography.body(isDark).copyWith(
                    color: fgColor,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (widget.badgeCount > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: c.iconButtonBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${widget.badgeCount}',
                    style: _MacTypography.microLabel(isDark).copyWith(
                      letterSpacing: 0,
                      color: fgColor,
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

class _SidebarThemeToggle extends StatefulWidget {
  const _SidebarThemeToggle({required this.isDark, required this.onTap});

  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_SidebarThemeToggle> createState() => _SidebarThemeToggleState();
}

class _SidebarThemeToggleState extends State<_SidebarThemeToggle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final c = _MacColors(isDark);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? c.rowHover : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(
                isDark ? CupertinoIcons.moon_fill : CupertinoIcons.sun_max_fill,
                size: 15,
                color: c.iconMuted,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  isDark ? 'Dark Appearance' : 'Light Appearance',
                  overflow: TextOverflow.ellipsis,
                  style: _MacTypography.secondary(isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MacAmbientBackground extends StatelessWidget {
  const _MacAmbientBackground({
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [
                  Color(0xFF0D1117),
                  Color(0xFF121822),
                  Color(0xFF141720),
                ]
              : const [
                  Color(0xFFE7EFFA),
                  Color(0xFFF3F6FB),
                  Color(0xFFEAF0F8),
                ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -120,
            left: -40,
            child: Container(
              width: 520,
              height: 520,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _kMacBlue.withValues(alpha: isDark ? 0.14 : 0.16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -140,
            right: -60,
            child: Container(
              width: 460,
              height: 460,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF5E5CE6)
                        .withValues(alpha: isDark ? 0.11 : 0.12),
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

class _MacElevatedCard extends StatelessWidget {
  const _MacElevatedCard({
    super.key,
    required this.isDark,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final bool isDark;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(isDark);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.cardBorder, width: 1),
      ),
      padding: padding,
      child: child,
    );
  }
}

class _MacCircleIconButton extends StatefulWidget {
  const _MacCircleIconButton({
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
  State<_MacCircleIconButton> createState() => _MacCircleIconButtonState();
}

class _MacCircleIconButtonState extends State<_MacCircleIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(widget.isDark);
    final fg = (_hovered && widget.isDestructive)
        ? c.destructiveRed
        : c.iconButtonFg;
    final bg = _hovered
        ? (widget.isDestructive
            ? c.destructiveRed.withValues(alpha: widget.isDark ? 0.16 : 0.10)
            : c.iconButtonHoverBg)
        : c.iconButtonBg;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bg,
            border: Border.all(color: c.iconButtonBorder, width: 1),
          ),
          child: Icon(widget.icon, size: 14, color: fg),
        ),
      ),
    );
  }
}

class _MacPullDownOption<T> {
  const _MacPullDownOption({
    required this.value,
    required this.label,
  });

  final T value;
  final String label;
}

class _MacPullDownButton<T> extends StatelessWidget {
  const _MacPullDownButton({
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
  final List<_MacPullDownOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onSelected;
  final bool insideSolidCard;
  final double menuWidth;

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
    final useSolidTrigger = insideSolidCard || reduceTransparency;
    return GlassMenu(
      useRootOverlay: true,
      menuWidth: menuWidth,
      menuBorderRadius: 18,
      menuPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      opaqueColor: c.menuOpaqueColor,
      border: BorderSide(color: c.overlayBorder, width: 1),
      selectionColor: _kMacBlue.withValues(alpha: isDark ? 0.24 : 0.14),
      settings: c.overlaySettings,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      triggerBuilder: (ctx, toggleMenu) => GlassButton.custom(
        onTap: toggleMenu,
        useOwnLayer: !useSolidTrigger,
        surfaceStyle:
            useSolidTrigger ? GlassSurfaceStyle.solid : GlassSurfaceStyle.glass,
        color: insideSolidCard
            ? c.inputFill
            : (reduceTransparency ? c.solidButtonFill : null),
        size: GlassButtonSize.small,
        interactionScale: 0.985,
        stretch: 0.08,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: c.iconMuted),
            const SizedBox(width: 6),
            Text(label, style: _MacTypography.button(isDark)),
            const SizedBox(width: 5),
            Icon(CupertinoIcons.chevron_down, size: 11, color: c.iconMuted),
          ],
        ),
      ),
      items: [
        for (final opt in options)
          GlassMenuItem(
            title: opt.label,
            isSelected: opt.value == selectedValue,
            titleStyle: _MacTypography.button(
              isDark,
              color: opt.value == selectedValue
                  ? (isDark ? const Color(0xFFF5F5F7) : const Color(0xFF0055B3))
                  : c.primaryText,
            ),
            trailing: opt.value == selectedValue
                ? const Icon(
                    CupertinoIcons.check_mark,
                    size: 14,
                    color: _kMacBlue,
                  )
                : null,
            onTap: () => onSelected(opt.value),
          ),
      ],
    );
  }
}

class _OrganizePage extends StatefulWidget {
  const _OrganizePage({
    super.key,
    required this.controller,
    required this.onConfigureAi,
  });

  final OrdoController controller;
  final VoidCallback onConfigureAi;

  @override
  State<_OrganizePage> createState() => _OrganizePageState();
}

class _OrganizePageState extends State<_OrganizePage> {
  late final TextEditingController _dirController;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _dirController = TextEditingController(
      text: widget.controller.targetDirectory,
    );
    _searchController = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant _OrganizePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dirController.text != widget.controller.targetDirectory) {
      _dirController.text = widget.controller.targetDirectory;
    }
  }

  @override
  void dispose() {
    _dirController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    final selected = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select folder to organize',
      initialDirectory: widget.controller.targetDirectory,
    );
    if (selected != null && selected.isNotEmpty) {
      _dirController.text = selected;
      widget.controller.setTargetDirectory(selected);
    }
  }

  Future<void> _confirmAndApply() async {
    final ctrl = widget.controller;
    final count = ctrl.selectedActionableCount;
    if (count == 0 || ctrl.isExecuting) return;
    final c = _MacColors(
      ctrl.isDarkMode,
      reduceTransparency: ctrl.reduceTransparency,
    );

    await GlassDialog.show<void>(
      context: context,
      quality: ctrl.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Apply Selected Moves?',
      message:
          'Organize $count selected file${count == 1 ? '' : 's'} in ${ctrl.targetDirectory}? You can undo this batch anytime in History & Undo.',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Apply Moves',
          isPrimary: true,
          tintColor: _kMacBlue,
          onPressed: () async {
            Navigator.of(context).pop();
            final batch = await showDesktopOperationHud<BatchLog?>(
              context: context,
              appController: ctrl,
              activeTitle: 'Organizing...',
              initialTotal: count,
              accentColor: _kMacBlue,
              task: (_) => ctrl.executeSelected(),
              onResult: (res, hud) {
                if (res == null) {
                  hud.markPartialError(
                    title: 'Organize Failed',
                    subtitle: ctrl.errorMessage ?? 'Could not move files.',
                  );
                } else if (res.failureCount > 0) {
                  hud.markPartialError(
                    title: 'Partially Organized',
                    subtitle:
                        '${res.successCount} moved, ${res.failureCount} failed.',
                  );
                } else {
                  hud.markCompleted(
                    title: 'Organized',
                    subtitle: 'Moved ${res.successCount} file(s) safely',
                  );
                }
              },
            );
            if (!mounted || batch == null) return;
            GlassToast.show(
              context,
              message: batch.failureCount == 0
                  ? 'Organized ${batch.successCount} file(s) safely.'
                  : '${batch.successCount} moved, ${batch.failureCount} failed.',
              type: batch.failureCount == 0
                  ? GlassToastType.success
                  : GlassToastType.warning,
            );
          },
        ),
      ],
    );
  }

  Future<void> _copySourcePath(String path) async {
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    GlassToast.show(
      context,
      message: 'Copied $path',
      type: GlassToastType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final plan = ctrl.currentPlan;
    final isDark = ctrl.isDarkMode;
    final reduceTransparency = ctrl.reduceTransparency;
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);

    final coldArchiveLabel = ctrl.coldArchiveDays == null
        ? 'Cold Archive: Off'
        : 'Cold Archive: ${ctrl.coldArchiveDays}d';

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Header Row: Title + Folder Summary on left, `• AI` Pull-Down on right
              Row(
                children: [
                  Text(
                    'Organize',
                    style: _MacTypography.title(isDark).copyWith(fontSize: 22),
                  ),
                  if (ctrl.activeSummary != null) ...[
                    const SizedBox(width: 10),
                    _MutedPill(
                      label:
                          '${ctrl.activeSummary!.fileCount} files · ${DesktopCleanerController.formatBytes(ctrl.activeSummary!.totalBytes)}',
                      bgColor: c.skipBg,
                      fgColor: c.secondaryText,
                    ),
                  ],
                  const Spacer(),
                  _AiPullDownButton(
                    controller: ctrl,
                    onConfigureAi: widget.onConfigureAi,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Quick Folder Strip (Downloads, Documents, Pictures, Browse...)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final quick in ctrl.quickDirectories)
                    _QuickFolderChip(
                      label: quick.label,
                      selected: p.equals(ctrl.targetDirectory, quick.path),
                      isDark: isDark,
                      onTap: () {
                        _dirController.text = quick.path;
                        ctrl.setTargetDirectory(quick.path);
                      },
                    ),
                  _QuickFolderChip(
                    label: 'Browse...',
                    icon: CupertinoIcons.folder_open,
                    selected: false,
                    isDark: isDark,
                    onTap: _pickFolder,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Bar 1 (Unified Toolbar): Path pill with inline Browse + Scan + Apply
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.only(left: 12, right: 6),
                      decoration: BoxDecoration(
                        color: c.cardSurface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: c.cardBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.folder_fill,
                            size: 15,
                            color: c.iconMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: CupertinoTextField.borderless(
                              controller: _dirController,
                              placeholder: '/tmp/ordo_sandbox',
                              style: _MacTypography.mono(isDark, fontSize: 12.5),
                              placeholderStyle: _MacTypography.mono(
                                isDark,
                                fontSize: 12.5,
                                color: c.tertiaryText,
                              ),
                              padding: EdgeInsets.zero,
                              onChanged: ctrl.setTargetDirectory,
                              onSubmitted: ctrl.setTargetDirectory,
                            ),
                          ),
                          _InlineBrowseButton(
                            isDark: isDark,
                            onTap: _pickFolder,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GlassButton.custom(
                    onTap: () => ctrl.scan(),
                    enabled: !ctrl.isScanning,
                    useOwnLayer: !reduceTransparency,
                    surfaceStyle: c.floatingSurfaceStyle,
                    color: reduceTransparency ? c.solidButtonFill : null,
                    size: GlassButtonSize.medium,
                    interactionScale: 0.985,
                    stretch: 0.1,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          ctrl.isScanning
                              ? CupertinoIcons.hourglass
                              : CupertinoIcons.search,
                          size: 14,
                          color: c.iconPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          ctrl.isScanning ? 'Scanning...' : 'Scan',
                          style: _MacTypography.button(isDark),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassButton.custom(
                    onTap: () => _confirmAndApply(),
                    enabled:
                        !ctrl.isExecuting && ctrl.selectedActionableCount > 0,
                    useOwnLayer: !reduceTransparency,
                    surfaceStyle: c.floatingSurfaceStyle,
                    style: GlassButtonStyle.prominent,
                    tintColor: _kMacBlue,
                    color: reduceTransparency ? _kMacBlue : null,
                    size: GlassButtonSize.medium,
                    interactionScale: 0.985,
                    stretch: 0.1,
                    child: Text(
                      'Apply (${ctrl.selectedActionableCount})',
                      style: _MacTypography.button(
                        isDark,
                        color: ctrl.selectedActionableCount > 0
                            ? Colors.white
                            : c.disabledText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Bar 2 (Clean Filter & Options Strip)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 344,
                        child: GlassSegmentedControl(
                          useOwnLayer: !reduceTransparency,
                          quality:
                              reduceTransparency ? GlassQuality.minimal : null,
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
                          onSegmentSelected: ctrl.setFilterSegmentIndex,
                          selectedTextStyle: _MacTypography.button(isDark),
                          unselectedTextStyle: _MacTypography.button(
                            isDark,
                            color: c.secondaryText,
                          ),
                          segments: [
                            GlassSegment(
                              label: plan == null
                                  ? 'All'
                                  : 'All (${plan.operations.length})',
                            ),
                            GlassSegment(
                              label: plan == null
                                  ? 'Moves'
                                  : 'Moves (${plan.moveCount})',
                            ),
                            GlassSegment(
                              label: plan == null
                                  ? 'Duplicates'
                                  : 'Duplicates (${plan.duplicateCount})',
                            ),
                            GlassSegment(
                              label: plan == null
                                  ? 'Skipped'
                                  : 'Skipped (${plan.skipCount})',
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 190,
                        child: GlassTextField(
                          controller: _searchController,
                          placeholder: 'Filter files...',
                          prefixIcon: Icon(
                            CupertinoIcons.search,
                            size: 15,
                            color: c.iconMuted,
                          ),
                          surfaceStyle: GlassSurfaceStyle.solid,
                          color: c.cardSurface,
                          textStyle: _MacTypography.body(isDark)
                              .copyWith(fontSize: 12.5),
                          placeholderStyle: _MacTypography.secondary(isDark),
                          onChanged: ctrl.setSearchQuery,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _MacPullDownButton<int?>(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        icon: CupertinoIcons.archivebox,
                        label: coldArchiveLabel,
                        menuWidth: 200,
                        selectedValue: ctrl.coldArchiveDays,
                        onSelected: ctrl.setColdArchiveDays,
                        options: const [
                          _MacPullDownOption(value: null, label: 'Off'),
                          _MacPullDownOption(value: 30, label: '30d'),
                          _MacPullDownOption(value: 60, label: '60d'),
                          _MacPullDownOption(value: 90, label: '90d'),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 22),

              // Main Preview Area
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                child: plan == null
                    ? _MacElevatedCard(
                        key: const ValueKey('empty_preview'),
                        isDark: isDark,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 54,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: _kMacBlue.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: const Icon(
                                CupertinoIcons.folder_fill,
                                size: 24,
                                color: _kMacBlue,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Ready to Scan',
                              style: _MacTypography.title(isDark),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Click Scan to preview file moves, SHA-256 duplicates, and safety skips before anything changes.',
                              textAlign: TextAlign.center,
                              style: _MacTypography.secondary(isDark),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        key: ValueKey('plan_${plan.planId}'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              children: [
                                Text(
                                  'PROPOSED OPERATIONS (${ctrl.filteredOperations.length})',
                                  style: _MacTypography.microLabel(isDark),
                                ),
                                const Spacer(),
                                _SubtleTextLink(
                                  label: 'Select All',
                                  isDark: isDark,
                                  onTap: ctrl.selectAllActionable,
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  child: Text(
                                    '·',
                                    style: _MacTypography.secondary(isDark),
                                  ),
                                ),
                                _SubtleTextLink(
                                  label: 'Select None',
                                  isDark: isDark,
                                  onTap: ctrl.deselectAll,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (ctrl.filteredOperations.isEmpty)
                            _MacElevatedCard(
                              isDark: isDark,
                              padding: const EdgeInsets.all(32),
                              child: Center(
                                child: Text(
                                  'No files match this filter.',
                                  style: _MacTypography.secondary(isDark),
                                ),
                              ),
                            )
                          else
                            _MacElevatedCard(
                              isDark: isDark,
                              child: Column(
                                children: [
                                  for (var i = 0;
                                      i < ctrl.filteredOperations.length;
                                      i++) ...[
                                    if (i > 0)
                                      Divider(
                                        height: 1,
                                        thickness: 1,
                                        indent: 48,
                                        color: c.hairlineDivider,
                                      ),
                                    _FilePreviewRow(
                                      operation: ctrl.filteredOperations[i],
                                      targetDirectory: plan.targetDirectory,
                                      isSelected: ctrl.selectedSourcePaths
                                          .contains(ctrl
                                              .filteredOperations[i].sourcePath),
                                      isDark: isDark,
                                      reduceTransparency: reduceTransparency,
                                      categories: ctrl.availableCategories,
                                      onToggleSelected: (val) =>
                                          ctrl.toggleOperationSelected(
                                        ctrl.filteredOperations[i].sourcePath,
                                        val,
                                      ),
                                      onExclude: () => ctrl.excludeFromBatch(
                                        ctrl.filteredOperations[i].sourcePath,
                                      ),
                                      onOverrideCategory: (cat) =>
                                          ctrl.overrideOperationCategory(
                                        ctrl.filteredOperations[i].sourcePath,
                                        cat,
                                      ),
                                      onCopyPath: () => _copySourcePath(
                                        ctrl.filteredOperations[i].sourcePath,
                                      ),
                                      onReveal: () async {
                                        final ok = await ctrl.revealInFileManager(
                                          ctrl.filteredOperations[i].sourcePath,
                                        );
                                        if (!ok && context.mounted) {
                                          GlassToast.show(
                                            context,
                                            message:
                                                'Could not open file manager',
                                            type: GlassToastType.warning,
                                          );
                                        }
                                      },
                                      onDetails: () =>
                                          _showDesktopFileDetailsSheet(
                                        context: context,
                                        controller: ctrl,
                                        operation: ctrl.filteredOperations[i],
                                        targetDirectory: plan.targetDirectory,
                                      ),
                                      onDelete: () =>
                                          _confirmAndDeleteProposedFile(
                                        context: context,
                                        controller: ctrl,
                                        operation: ctrl.filteredOperations[i],
                                      ),
                                    ),
                                  ],
                                ],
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
  }
}

class _InlineBrowseButton extends StatefulWidget {
  const _InlineBrowseButton({required this.isDark, required this.onTap});

  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_InlineBrowseButton> createState() => _InlineBrowseButtonState();
}

class _InlineBrowseButtonState extends State<_InlineBrowseButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(widget.isDark);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _hovered ? c.iconButtonHoverBg : c.iconButtonBg,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            'Browse',
            style: _MacTypography.button(widget.isDark).copyWith(fontSize: 12),
          ),
        ),
      ),
    );
  }
}

class _SubtleTextLink extends StatefulWidget {
  const _SubtleTextLink({
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_SubtleTextLink> createState() => _SubtleTextLinkState();
}

class _SubtleTextLinkState extends State<_SubtleTextLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(widget.isDark);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Text(
          widget.label,
          style: _MacTypography.secondary(widget.isDark).copyWith(
            fontWeight: FontWeight.w500,
            color: _hovered ? _kMacBlue : c.secondaryText,
          ),
        ),
      ),
    );
  }
}

class _QuickFolderChip extends StatefulWidget {
  const _QuickFolderChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
    this.icon = CupertinoIcons.folder_fill,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;
  final IconData icon;

  @override
  State<_QuickFolderChip> createState() => _QuickFolderChipState();
}

class _QuickFolderChipState extends State<_QuickFolderChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = _MacColors(widget.isDark);
    final bg = widget.selected
        ? _kMacBlue.withValues(alpha: widget.isDark ? 0.22 : 0.14)
        : (_hovered ? c.iconButtonHoverBg : c.cardSurface);
    final border = widget.selected
        ? _kMacBlue.withValues(alpha: 0.45)
        : c.cardBorder;
    final fg = widget.selected
        ? (widget.isDark ? const Color(0xFFF5F5F7) : const Color(0xFF0055B3))
        : c.primaryText;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: border, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 13,
                color: widget.selected ? _kMacBlue : c.iconMuted,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: _MacTypography.button(widget.isDark, color: fg)
                    .copyWith(fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiPullDownButton extends StatelessWidget {
  const _AiPullDownButton({
    required this.controller,
    required this.onConfigureAi,
  });

  final OrdoController controller;
  final VoidCallback onConfigureAi;

  @override
  Widget build(BuildContext context) {
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
    final connState = controller.effectiveConnectionState;
    final checking = controller.checkingAi;
    final dotColor = checking
        ? CupertinoColors.systemYellow
        : switch (connState) {
            AiConnectionState.connected => CupertinoColors.systemGreen,
            AiConnectionState.missingKey ||
            AiConnectionState.rateLimited =>
              CupertinoColors.systemOrange,
            AiConnectionState.invalidKey ||
            AiConnectionState.offline =>
              CupertinoColors.systemRed,
          };

    return GlassMenu(
      useRootOverlay: true,
      menuWidth: 256,
      menuBorderRadius: 18,
      menuPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      opaqueColor: c.menuOpaqueColor,
      border: BorderSide(color: c.overlayBorder, width: 1),
      selectionColor: _kMacBlue.withValues(alpha: isDark ? 0.24 : 0.14),
      settings: c.overlaySettings,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      triggerBuilder: (ctx, toggleMenu) => GlassButton.custom(
        onTap: toggleMenu,
        useOwnLayer: !reduceTransparency,
        surfaceStyle: c.floatingSurfaceStyle,
        color: reduceTransparency ? c.solidButtonFill : null,
        size: GlassButtonSize.small,
        interactionScale: 0.985,
        stretch: 0.08,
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
            Text('AI', style: _MacTypography.button(isDark)),
            const SizedBox(width: 5),
            Icon(CupertinoIcons.chevron_down, size: 11, color: c.iconMuted),
          ],
        ),
      ),
      items: [
        GlassMenuItem(
          title: controller.aiBadgeLabel,
          subtitle: controller.aiModel,
          icon: Icon(
            CupertinoIcons.circle_fill,
            size: 10,
            color: dotColor,
          ),
          titleStyle: _MacTypography.button(isDark),
          subtitleStyle: _MacTypography.mono(
            isDark,
            fontSize: 11,
            color: c.secondaryText,
          ),
          trailing: Icon(
            CupertinoIcons.arrow_clockwise,
            size: 13,
            color: c.iconMuted,
          ),
          onTap: () => controller.testAiConnection(),
        ),
        GlassMenuDivider(
          height: 9,
          indent: 12,
          color: c.hairlineDivider,
        ),
        GlassMenuItem(
          title: 'AI Smart Sort',
          isSelected: controller.useAi,
          icon: const Icon(CupertinoIcons.sparkles),
          iconColor: controller.useAi ? _kMacBlue : c.iconMuted,
          titleStyle: _MacTypography.button(isDark),
          trailing: controller.useAi
              ? const Icon(
                  CupertinoIcons.check_mark,
                  size: 14,
                  color: _kMacBlue,
                )
              : null,
          onTap: () => controller.setAiEnabled(!controller.useAi),
        ),
        GlassMenuItem(
          title: 'AI Auto-Rename',
          enabled: controller.useAi,
          isSelected: controller.useAi && controller.allowAutoRename,
          icon: const Icon(CupertinoIcons.pencil),
          iconColor: controller.useAi && controller.allowAutoRename
              ? _kMacBlue
              : c.iconMuted,
          titleStyle: _MacTypography.button(
            isDark,
            color: controller.useAi ? c.primaryText : c.disabledText,
          ),
          trailing: controller.useAi && controller.allowAutoRename
              ? const Icon(
                  CupertinoIcons.check_mark,
                  size: 14,
                  color: _kMacBlue,
                )
              : null,
          onTap: () => controller.setAllowAutoRename(!controller.allowAutoRename),
        ),
        GlassMenuDivider(
          height: 9,
          indent: 12,
          color: c.hairlineDivider,
        ),
        GlassMenuItem(
          title: 'Configure AI Settings',
          icon: const Icon(CupertinoIcons.slider_horizontal_3),
          iconColor: c.iconMuted,
          titleStyle: _MacTypography.button(isDark),
          onTap: onConfigureAi,
        ),
      ],
    );
  }
}

class _FilePreviewRow extends StatefulWidget {
  const _FilePreviewRow({
    required this.operation,
    required this.targetDirectory,
    required this.isSelected,
    required this.isDark,
    required this.reduceTransparency,
    required this.categories,
    required this.onToggleSelected,
    required this.onExclude,
    required this.onOverrideCategory,
    required this.onCopyPath,
    required this.onReveal,
    required this.onDetails,
    required this.onDelete,
  });

  final MoveOperation operation;
  final String targetDirectory;
  final bool isSelected;
  final bool isDark;
  final bool reduceTransparency;
  final List<String> categories;
  final ValueChanged<bool> onToggleSelected;
  final VoidCallback onExclude;
  final ValueChanged<String> onOverrideCategory;
  final VoidCallback onCopyPath;
  final VoidCallback onReveal;
  final VoidCallback onDetails;
  final VoidCallback onDelete;

  @override
  State<_FilePreviewRow> createState() => _FilePreviewRowState();
}

class _FilePreviewRowState extends State<_FilePreviewRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final op = widget.operation;
    final isDark = widget.isDark;
    final reduceTransparency = widget.reduceTransparency;
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
    final isSkip = op.action == OperationAction.skip;
    final isDuplicate = op.action == OperationAction.moveDuplicate;
    final isArchive = op.action == OperationAction.archive;
    final sourceName = p.basename(op.sourcePath);
    final relDest = isSkip
        ? null
        : p.relative(op.destinationPath, from: widget.targetDirectory);

    final (pillLabel, pillBg, pillFg) = isDuplicate
        ? ('Duplicate', c.duplicateBg, c.duplicateFg)
        : isSkip
            ? ('Skipped', c.skipBg, c.skipFg)
            : isArchive
                ? (op.category, c.archiveBg, c.archiveFg)
                : (op.category, c.categoryBg, c.categoryFg);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        color: _hovered ? c.rowHover : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            _MacCircleCheck(
              checked: isSkip ? false : widget.isSelected,
              disabled: isSkip,
              isDark: isDark,
              onTap: isSkip
                  ? null
                  : () => widget.onToggleSelected(!widget.isSelected),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          sourceName,
                          overflow: TextOverflow.ellipsis,
                          style: _MacTypography.body(isDark),
                        ),
                      ),
                      if (relDest != null) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(
                            CupertinoIcons.arrow_right,
                            size: 12,
                            color: c.tertiaryText,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            relDest,
                            overflow: TextOverflow.ellipsis,
                            style: _MacTypography.mono(
                              isDark,
                              fontSize: 12,
                              color: c.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    op.reason,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _MacTypography.secondary(isDark),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (op.usedAi) ...[
              _MutedPill(
                label: 'AI',
                bgColor: c.aiBg,
                fgColor: c.aiFg,
              ),
              const SizedBox(width: 6),
            ],
            _MutedPill(label: pillLabel, bgColor: pillBg, fgColor: pillFg),
            const SizedBox(width: 8),
            GlassMenu(
              useRootOverlay: true,
              menuWidth: 220,
              menuBorderRadius: 18,
              opaqueColor: c.menuOpaqueColor,
              border: BorderSide(color: c.overlayBorder, width: 1),
              selectionColor: _kMacBlue.withValues(alpha: isDark ? 0.24 : 0.14),
              settings: c.overlaySettings,
              quality: reduceTransparency ? GlassQuality.minimal : null,
              triggerBuilder: (ctx, toggleMenu) => _MacCircleIconButton(
                icon: CupertinoIcons.ellipsis,
                isDark: isDark,
                onPressed: toggleMenu,
              ),
              items: [
                if (!isSkip)
                  GlassMenuItem(
                    title: 'Exclude from batch',
                    icon: const Icon(CupertinoIcons.minus_circle),
                    iconColor: c.iconPrimary,
                    titleStyle: _MacTypography.button(isDark),
                    onTap: widget.onExclude,
                  ),
                GlassMenuItem(
                  title: 'Reveal in File Manager',
                  icon: const Icon(CupertinoIcons.folder_open),
                  iconColor: c.iconPrimary,
                  titleStyle: _MacTypography.button(isDark),
                  onTap: widget.onReveal,
                ),
                GlassMenuItem(
                  title: 'Copy full path',
                  icon: const Icon(CupertinoIcons.doc_on_clipboard),
                  iconColor: c.iconPrimary,
                  titleStyle: _MacTypography.button(isDark),
                  onTap: widget.onCopyPath,
                ),
                GlassMenuItem(
                  title: 'Details',
                  icon: const Icon(CupertinoIcons.info_circle),
                  iconColor: c.iconPrimary,
                  titleStyle: _MacTypography.button(isDark),
                  onTap: widget.onDetails,
                ),
                if (!isSkip)
                  GlassMenuItem(
                    title: 'Override category',
                    icon: const Icon(CupertinoIcons.folder_badge_plus),
                    iconColor: c.iconPrimary,
                    titleStyle: _MacTypography.button(isDark),
                    onTap: () {},
                    submenu: [
                      for (final cat in widget.categories)
                        GlassMenuItem(
                          title: cat,
                          isSelected: cat == op.category,
                          titleStyle: _MacTypography.button(
                            isDark,
                            color: cat == op.category
                                ? (isDark
                                    ? const Color(0xFFF5F5F7)
                                    : const Color(0xFF0055B3))
                                : c.primaryText,
                          ),
                          trailing: cat == op.category
                              ? const Icon(
                                  CupertinoIcons.check_mark,
                                  size: 14,
                                  color: _kMacBlue,
                                )
                              : null,
                          onTap: () => widget.onOverrideCategory(cat),
                        ),
                    ],
                  ),
                GlassMenuDivider(
                  height: 9,
                  indent: 12,
                  color: c.hairlineDivider,
                ),
                GlassMenuItem(
                  title: 'Delete',
                  isDestructive: true,
                  icon: Icon(
                    CupertinoIcons.trash,
                    size: 17,
                    color: c.destructiveRed,
                  ),
                  iconColor: c.destructiveRed,
                  titleStyle: _MacTypography.button(
                    isDark,
                    color: c.destructiveRed,
                  ),
                  onTap: widget.onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MacCircleCheck extends StatelessWidget {
  const _MacCircleCheck({
    required this.checked,
    required this.disabled,
    required this.isDark,
    this.onTap,
  });

  final bool checked;
  final bool disabled;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = disabled
        ? (isDark
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.black.withValues(alpha: 0.14))
        : (checked
            ? _kMacBlue
            : (isDark
                ? Colors.white.withValues(alpha: 0.30)
                : Colors.black.withValues(alpha: 0.28)));

    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: disabled ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: checked ? _kMacBlue : Colors.transparent,
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: checked
              ? const Icon(
                  CupertinoIcons.check_mark,
                  size: 11,
                  color: Colors.white,
                )
              : null,
        ),
      ),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: _kUiFontFallback,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.05,
          color: fgColor,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class _HistoryPage extends StatelessWidget {
  const _HistoryPage({super.key, required this.controller});

  final OrdoController controller;

  Future<void> _confirmUndo(
    BuildContext context, {
    String? batchId,
  }) async {
    final c = _MacColors(
      controller.isDarkMode,
      reduceTransparency: controller.reduceTransparency,
    );
    await GlassDialog.show<void>(
      context: context,
      quality: controller.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: batchId == null ? 'Undo Latest Batch?' : 'Undo Batch?',
      message:
          'Restore all moved files back to their original paths and remove any newly created empty folders?',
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
            final result = await showDesktopOperationHud<BatchLog?>(
              context: context,
              appController: controller,
              activeTitle: 'Restoring...',
              initialTotal: 1,
              accentColor: _kMacBlue,
              task: (_) => batchId == null
                  ? controller.undoLast()
                  : controller.undoBatch(batchId),
              onResult: (res, hud) {
                if (res == null) {
                  hud.markPartialError(
                    title: 'Undo Failed',
                    subtitle: controller.errorMessage ?? 'Could not undo batch.',
                  );
                } else if (res.failureCount > 0) {
                  hud.markPartialError(
                    title: 'Partially Restored',
                    subtitle:
                        '${res.successCount} restored, ${res.failureCount} failed.',
                  );
                } else {
                  hud.markCompleted(
                    title: 'Restored',
                    subtitle: 'Restored ${res.successCount} file(s)',
                  );
                }
              },
            );
            if (!context.mounted || result == null) return;
            GlassToast.show(
              context,
              message:
                  'Restored ${result.successCount} file(s)${result.failureCount > 0 ? ', ${result.failureCount} failed' : ''}.',
              type: result.failureCount == 0
                  ? GlassToastType.info
                  : GlassToastType.warning,
            );
          },
        ),
      ],
    );
  }

  void _openBatchDiffSheet(
    BuildContext context,
    GlassMorphAnchor anchor,
    HistoryIndexEntry entry,
  ) {
    final details = controller.getBatchDetails(entry.batchId);
    final isDark = controller.isDarkMode;
    final c = _MacColors(isDark);

    GlassModalSheet.show<void>(
      context: context,
      morphFrom: anchor,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      builder: (sheetCtx) {
        final scrollProvider = ScrollControllerProvider.of(sheetCtx);
        return DefaultTextStyle(
          style: _MacTypography.base(isDark),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Batch ${entry.batchId.substring(0, 8)} (${entry.moveCount} moves)',
                          style: _MacTypography.title(isDark).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (!entry.undone)
                        GlassButton.custom(
                          onTap: () {
                            Navigator.of(sheetCtx).pop();
                            _confirmUndo(context, batchId: entry.batchId);
                          },
                          style: GlassButtonStyle.prominent,
                          tintColor: _kMacBlue,
                          size: GlassButtonSize.small,
                          child: Text(
                            'Undo Batch',
                            style: _MacTypography.button(
                              isDark,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${entry.targetDirectory} • ${entry.executedAt.toLocal().toString().split('.').first}',
                    style: _MacTypography.mono(
                      isDark,
                      fontSize: 12,
                      color: c.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (details == null || details.moves.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'No move details available.',
                        style: _MacTypography.secondary(isDark),
                      ),
                    )
                  else
                    Flexible(
                      child: SingleChildScrollView(
                        controller: scrollProvider?.controller,
                        physics: scrollProvider?.physics,
                        child: _MacElevatedCard(
                          isDark: isDark,
                          child: Column(
                            children: [
                              for (var i = 0; i < details.moves.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    thickness: 1,
                                    indent: 42,
                                    color: c.hairlineDivider,
                                  ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        details.moves[i].succeeded
                                            ? CupertinoIcons
                                                .checkmark_circle_fill
                                            : CupertinoIcons
                                                .exclamationmark_triangle_fill,
                                        size: 16,
                                        color: details.moves[i].succeeded
                                            ? CupertinoColors.systemGreen
                                            : CupertinoColors.systemRed,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          '${p.basename(details.moves[i].sourcePath)} → ${p.relative(details.moves[i].destinationPath, from: details.targetDirectory)}',
                                          style: _MacTypography.mono(
                                            isDark,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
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

  @override
  Widget build(BuildContext context) {
    final entries = controller.historyEntries;
    final hasActive = entries.any((e) => !e.undone);
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);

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
                  Text('History & Undo', style: _MacTypography.title(isDark)),
                  const Spacer(),
                  GlassButton.custom(
                    onTap: () => controller.refreshHistory(),
                    useOwnLayer: !reduceTransparency,
                    surfaceStyle: c.floatingSurfaceStyle,
                    color: reduceTransparency ? c.solidButtonFill : null,
                    size: GlassButtonSize.medium,
                    interactionScale: 0.985,
                    stretch: 0.1,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.refresh,
                          size: 14,
                          color: c.iconPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text('Refresh', style: _MacTypography.button(isDark)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassButton.custom(
                    onTap: () => _confirmUndo(context),
                    enabled: hasActive,
                    useOwnLayer: !reduceTransparency,
                    surfaceStyle: c.floatingSurfaceStyle,
                    style: GlassButtonStyle.prominent,
                    tintColor: _kMacBlue,
                    color: reduceTransparency ? _kMacBlue : null,
                    size: GlassButtonSize.medium,
                    interactionScale: 0.985,
                    stretch: 0.1,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.arrow_uturn_left,
                          size: 14,
                          color: hasActive ? Colors.white : c.disabledText,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Undo Last Batch',
                          style: _MacTypography.button(
                            isDark,
                            color: hasActive ? Colors.white : c.disabledText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (entries.isEmpty)
                _MacElevatedCard(
                  isDark: isDark,
                  padding: const EdgeInsets.all(42),
                  child: Center(
                    child: Text(
                      'No batch history recorded yet.',
                      style: _MacTypography.secondary(isDark),
                    ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'RECORDED BATCHES (${entries.length})',
                    style: _MacTypography.microLabel(isDark),
                  ),
                ),
                const SizedBox(height: 8),
                _MacElevatedCard(
                  isDark: isDark,
                  child: Column(
                    children: [
                      for (var i = 0; i < entries.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            thickness: 1,
                            indent: 48,
                            color: c.hairlineDivider,
                          ),
                        GlassMorphTrigger(
                          builder: (ctx, anchor) => _HistoryRow(
                            entry: entries[i],
                            isDark: isDark,
                            onTap: () =>
                                _openBatchDiffSheet(context, anchor, entries[i]),
                            onUndo: () => _confirmUndo(
                              context,
                              batchId: entries[i].batchId,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryRow extends StatefulWidget {
  const _HistoryRow({
    required this.entry,
    required this.isDark,
    required this.onTap,
    required this.onUndo,
  });

  final HistoryIndexEntry entry;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onUndo;

  @override
  State<_HistoryRow> createState() => _HistoryRowState();
}

class _HistoryRowState extends State<_HistoryRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final isDark = widget.isDark;
    final c = _MacColors(isDark);
    final ts = entry.executedAt.toLocal().toString().split('.').first;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          color: _hovered ? c.rowHover : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(
                entry.undone
                    ? CupertinoIcons.arrow_uturn_left_circle
                    : CupertinoIcons.checkmark_seal_fill,
                size: 18,
                color: entry.undone
                    ? c.tertiaryText
                    : CupertinoColors.systemGreen,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${entry.moveCount} file(s)',
                          style: _MacTypography.body(isDark).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.targetDirectory,
                            overflow: TextOverflow.ellipsis,
                            style: _MacTypography.mono(
                              isDark,
                              fontSize: 12,
                              color: c.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$ts  •  ${entry.batchId.substring(0, 8)}',
                      style: _MacTypography.secondary(isDark).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _MutedPill(
                label: entry.undone ? 'Undone' : 'Active',
                bgColor: entry.undone ? c.skipBg : c.activeBg,
                fgColor: entry.undone ? c.skipFg : c.activeFg,
              ),
              if (!entry.undone) ...[
                const SizedBox(width: 10),
                GlassButton.custom(
                  onTap: widget.onUndo,
                  surfaceStyle: GlassSurfaceStyle.solid,
                  color: c.inputFill,
                  size: GlassButtonSize.mini,
                  child: Text(
                    'Undo',
                    style: _MacTypography.button(isDark).copyWith(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RulesPage extends StatefulWidget {
  const _RulesPage({super.key, required this.controller});

  final OrdoController controller;

  @override
  State<_RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<_RulesPage> {
  final TextEditingController _endpointController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _timeoutController = TextEditingController();
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    _syncAiFields();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadApiKeyIntoField());
    });
  }

  void _syncAiFields() {
    _endpointController.text = widget.controller.aiEndpoint;
    _modelController.text = widget.controller.aiModel;
    _timeoutController.text = widget.controller.aiTimeoutMs.toString();
  }

  Future<void> _loadApiKeyIntoField() async {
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

  Future<void> _confirmResetDefaults() async {
    final ctrl = widget.controller;
    final c = _MacColors(
      ctrl.isDarkMode,
      reduceTransparency: ctrl.reduceTransparency,
    );
    await GlassDialog.show<void>(
      context: context,
      quality: ctrl.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Reset Rules to Defaults?',
      message:
          'This restores default category mappings, keyword rules, and AI settings in rules.yaml.',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Reset Defaults',
          isDestructive: true,
          isPrimary: true,
          onPressed: () async {
            Navigator.of(context).pop();
            await widget.controller.resetRulesToDefaults();
            _syncAiFields();
            _apiKeyController.clear();
            if (!mounted) return;
            GlassToast.show(
              context,
              message: 'Restored default rules.',
              type: GlassToastType.info,
            );
          },
        ),
      ],
    );
  }

  Future<void> _onSelectProvider(AiProvider provider) async {
    final ctrl = widget.controller;
    await ctrl.setAiProvider(provider);
    if (!mounted) return;
    _syncAiFields();
    await _loadApiKeyIntoField();
  }

  Future<void> _saveApiKey() async {
    final ctrl = widget.controller;
    final rawKey = _apiKeyController.text.trim();
    if (rawKey.isEmpty) {
      GlassToast.show(
        context,
        message: 'Enter an API key first, or click Trash to clear.',
        type: GlassToastType.warning,
      );
      return;
    }
    final ok = await ctrl.saveApiKey(rawKey);
    if (!mounted) return;
    GlassToast.show(
      context,
      message: ok
          ? 'Saved ${ctrl.aiProvider.shortLabel} API key in system keyring.'
          : (ctrl.secretStoreWarning ?? 'Failed to save API key.'),
      type: ok ? GlassToastType.success : GlassToastType.error,
    );
  }

  Future<void> _deleteApiKey() async {
    final ctrl = widget.controller;
    final ok = await ctrl.deleteApiKey();
    if (!mounted) return;
    if (ok) {
      _apiKeyController.clear();
    }
    GlassToast.show(
      context,
      message: ok
          ? 'Cleared ${ctrl.aiProvider.shortLabel} API key from keyring.'
          : (ctrl.secretStoreWarning ?? 'Failed to clear API key.'),
      type: ok ? GlassToastType.info : GlassToastType.error,
    );
  }

  Future<void> _testAiConnection() async {
    final ctrl = widget.controller;
    ctrl.updateAiSettings(
      endpoint: _endpointController.text,
      model: _modelController.text,
      timeoutMs: int.tryParse(_timeoutController.text.trim()),
    );
    final enteredKey = _apiKeyController.text.trim();
    final status = await ctrl.testAiConnection(
      apiKeyOverride:
          (ctrl.aiProvider.requiresApiKey && enteredKey.isNotEmpty)
              ? enteredKey
              : null,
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

  Future<void> _saveAiConfiguration() async {
    final ctrl = widget.controller;
    ctrl.updateAiSettings(
      endpoint: _endpointController.text,
      model: _modelController.text,
      timeoutMs: int.tryParse(_timeoutController.text.trim()),
    );
    final saved = await ctrl.persistCurrentConfig();
    if (!mounted) return;
    GlassToast.show(
      context,
      message: saved
          ? 'Saved AI & Rules configuration.'
          : (ctrl.errorMessage ?? 'Save failed'),
      type: saved ? GlassToastType.success : GlassToastType.error,
    );
  }

  void _openAddRuleSheet(GlassMorphAnchor anchor) {
    final patternCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();
    final priorityCtrl = TextEditingController(text: '90');
    final extsCtrl = TextEditingController();
    var ruleKind = 0;
    final isDark = widget.controller.isDarkMode;
    final c = _MacColors(isDark);

    GlassModalSheet.show<void>(
      context: context,
      morphFrom: anchor,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      builder: (sheetCtx) => DefaultTextStyle(
        style: _MacTypography.base(isDark),
        child: StatefulBuilder(
          builder: (sheetCtx, setSheetState) => Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Add Rule', style: _MacTypography.title(isDark)),
                const SizedBox(height: 14),
                GlassSegmentedControl(
                  selectedIndex: ruleKind,
                  onSegmentSelected: (i) => setSheetState(() => ruleKind = i),
                  selectedTextStyle: _MacTypography.button(isDark),
                  unselectedTextStyle: _MacTypography.button(
                    isDark,
                    color: c.secondaryText,
                  ),
                  segments: const [
                    GlassSegment(label: 'Keyword Regex'),
                    GlassSegment(label: 'Extension Category'),
                  ],
                ),
                const SizedBox(height: 14),
                GlassTextField(
                  controller: categoryCtrl,
                  placeholder: 'Target Category (e.g. Finance, Design)',
                  surfaceStyle: GlassSurfaceStyle.solid,
                  color: c.inputFill,
                  textStyle: _MacTypography.body(isDark),
                  placeholderStyle: _MacTypography.secondary(isDark),
                ),
                const SizedBox(height: 10),
                if (ruleKind == 0) ...[
                  GlassTextField(
                    controller: patternCtrl,
                    placeholder: 'Regex Pattern (e.g. (invoice|tax|receipt))',
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.inputFill,
                    textStyle: _MacTypography.mono(isDark, fontSize: 12.5),
                    placeholderStyle: _MacTypography.secondary(isDark),
                  ),
                  const SizedBox(height: 10),
                  GlassTextField(
                    controller: priorityCtrl,
                    placeholder: 'Priority (e.g. 90)',
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.inputFill,
                    textStyle: _MacTypography.body(isDark),
                    placeholderStyle: _MacTypography.secondary(isDark),
                  ),
                ] else
                  GlassTextField(
                    controller: extsCtrl,
                    placeholder:
                        'Extensions comma-separated (e.g. fig, psd, svg)',
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.inputFill,
                    textStyle: _MacTypography.mono(isDark, fontSize: 12.5),
                    placeholderStyle: _MacTypography.secondary(isDark),
                  ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    GlassButton.custom(
                      onTap: () => Navigator.of(sheetCtx).pop(),
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      size: GlassButtonSize.medium,
                      child: Text(
                        'Cancel',
                        style: _MacTypography.button(isDark),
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
                          final prio =
                              int.tryParse(priorityCtrl.text.trim()) ?? 90;
                          widget.controller.addKeywordRule(
                            KeywordRule(
                              pattern: pat,
                              targetCategory: cat,
                              priority: prio,
                            ),
                          );
                        } else {
                          widget.controller.upsertExtensionCategory(
                            cat,
                            extsCtrl.text.split(','),
                          );
                        }
                        await widget.controller.persistCurrentConfig();
                        if (sheetCtx.mounted) {
                          Navigator.of(sheetCtx).pop();
                        }
                        if (!mounted) return;
                        GlassToast.show(
                          context,
                          message: 'Added rule for $cat',
                          type: GlassToastType.success,
                        );
                      },
                      style: GlassButtonStyle.prominent,
                      tintColor: _kMacBlue,
                      size: GlassButtonSize.medium,
                      child: Text(
                        'Add & Save',
                        style: _MacTypography.button(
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
    ).whenComplete(() {
      patternCtrl.dispose();
      categoryCtrl.dispose();
      priorityCtrl.dispose();
      extsCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final cfg = ctrl.config;
    final isDark = ctrl.isDarkMode;
    final reduceTransparency = ctrl.reduceTransparency;
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);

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
                  Text(
                    'Rules & AI Settings',
                    style: _MacTypography.title(isDark),
                  ),
                  const Spacer(),
                  GlassMorphTrigger(
                    builder: (ctx, anchor) => GlassButton.custom(
                      onTap: () => _openAddRuleSheet(anchor),
                      useOwnLayer: !reduceTransparency,
                      surfaceStyle: c.floatingSurfaceStyle,
                      style: GlassButtonStyle.prominent,
                      tintColor: _kMacBlue,
                      color: reduceTransparency ? _kMacBlue : null,
                      size: GlassButtonSize.medium,
                      interactionScale: 0.985,
                      stretch: 0.1,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            CupertinoIcons.add,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Add Rule',
                            style: _MacTypography.button(
                              isDark,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassButton.custom(
                    onTap: () => _confirmResetDefaults(),
                    useOwnLayer: !reduceTransparency,
                    surfaceStyle: c.floatingSurfaceStyle,
                    color: reduceTransparency ? c.solidButtonFill : null,
                    size: GlassButtonSize.medium,
                    interactionScale: 0.985,
                    stretch: 0.1,
                    child: Text(
                      'Reset Defaults',
                      style: _MacTypography.button(isDark),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Appearance section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('APPEARANCE', style: _MacTypography.microLabel(isDark)),
              ),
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
                    title: Text('Dark Mode', style: _MacTypography.body(isDark)),
                    subtitle: Text(
                      'Dark-first glass refraction contrast',
                      style: _MacTypography.secondary(isDark),
                    ),
                    trailing: GlassSwitch(
                      value: ctrl.isDarkMode,
                      onChanged: ctrl.setDarkMode,
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(
                      CupertinoIcons.circle_lefthalf_fill,
                      color: c.iconMuted,
                    ),
                    title: Text(
                      'Reduce Transparency',
                      style: _MacTypography.body(isDark),
                    ),
                    subtitle: Text(
                      'Use solid opaque surfaces instead of frosted glass',
                      style: _MacTypography.secondary(isDark),
                    ),
                    trailing: GlassSwitch(
                      value: ctrl.reduceTransparency,
                      onChanged: ctrl.setReduceTransparency,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // AI Engine section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'AI ENGINE',
                  style: _MacTypography.microLabel(isDark),
                ),
              ),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  GlassListTile(
                    leading: Icon(CupertinoIcons.bolt_fill, color: c.iconMuted),
                    title:
                        Text('AI Provider', style: _MacTypography.body(isDark)),
                    subtitle: Text(
                      ctrl.aiProvider.requiresApiKey
                          ? '${ctrl.aiProvider.displayName} (OpenAI-compatible BYOK)'
                          : '${ctrl.aiProvider.displayName} (No API key required)',
                      style: _MacTypography.secondary(isDark),
                    ),
                    trailing: _MacPullDownButton<AiProvider>(
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      insideSolidCard: true,
                      icon: CupertinoIcons.bolt_fill,
                      label: ctrl.aiProvider.displayName,
                      menuWidth: 220,
                      selectedValue: ctrl.aiProvider,
                      onSelected: _onSelectProvider,
                      options: [
                        for (final provider in AiProvider.values)
                          _MacPullDownOption(
                            value: provider,
                            label: provider.displayName,
                          ),
                      ],
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(CupertinoIcons.link, color: c.iconMuted),
                    title:
                        Text('Endpoint URL', style: _MacTypography.body(isDark)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: GlassTextField(
                        controller: _endpointController,
                        placeholder: ctrl.aiProvider.defaultEndpoint,
                        color: c.inputFill,
                        textStyle: _MacTypography.mono(isDark, fontSize: 12.5),
                        placeholderStyle: _MacTypography.secondary(isDark),
                      ),
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(CupertinoIcons.cube_box, color: c.iconMuted),
                    title: Text('Model', style: _MacTypography.body(isDark)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: GlassTextField(
                        controller: _modelController,
                        placeholder: ctrl.aiProvider.defaultModel,
                        color: c.inputFill,
                        textStyle: _MacTypography.mono(isDark, fontSize: 12.5),
                        placeholderStyle: _MacTypography.secondary(isDark),
                        onSubmitted: (val) {
                          ctrl.updateAiSettings(model: val);
                          ctrl.persistCurrentConfig();
                        },
                      ),
                    ),
                    trailing: _MacPullDownButton<String>(
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      insideSolidCard: true,
                      icon: CupertinoIcons.cube_box,
                      label: ctrl.aiModel,
                      menuWidth: 240,
                      selectedValue: ctrl.aiModel,
                      onSelected: (model) {
                        _modelController.text = model;
                        ctrl.updateAiSettings(model: model);
                        ctrl.persistCurrentConfig();
                      },
                      options: [
                        for (final model in ctrl.aiProvider.presetModels)
                          _MacPullDownOption(value: model, label: model),
                      ],
                    ),
                  ),
                  if (ctrl.aiProvider.requiresApiKey)
                    GlassListTile(
                      leading: Icon(
                        CupertinoIcons.lock_shield_fill,
                        color: c.iconMuted,
                      ),
                      title: Row(
                        children: [
                          Text('API Key', style: _MacTypography.body(isDark)),
                          const SizedBox(width: 8),
                          _MutedPill(
                            label: ctrl.hasStoredApiKey ? 'Saved' : 'Not Set',
                            bgColor: ctrl.hasStoredApiKey
                                ? c.activeBg
                                : c.warningBg,
                            fgColor: ctrl.hasStoredApiKey
                                ? c.activeFg
                                : c.warningFg,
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
                            placeholder: ctrl.hasStoredApiKey
                                ? 'Key stored in keyring — enter to replace'
                                : 'Enter ${ctrl.aiProvider.shortLabel} API key',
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
                            textStyle:
                                _MacTypography.mono(isDark, fontSize: 12.5),
                            placeholderStyle: _MacTypography.secondary(isDark),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Stored securely in your system keyring — never saved in rules.yaml',
                            style: _MacTypography.secondary(isDark),
                          ),
                          if (ctrl.secretStoreWarning != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              ctrl.secretStoreWarning!,
                              style: _MacTypography.secondary(isDark).copyWith(
                                color: c.offlineFg,
                              ),
                            ),
                          ],
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GlassButton.custom(
                            onTap: _saveApiKey,
                            surfaceStyle: GlassSurfaceStyle.solid,
                            color: c.inputFill,
                            size: GlassButtonSize.small,
                            child: Text(
                              'Save Key',
                              style: _MacTypography.button(isDark)
                                  .copyWith(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _MacCircleIconButton(
                            icon: CupertinoIcons.trash,
                            isDark: isDark,
                            isDestructive: true,
                            onPressed: _deleteApiKey,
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
                      style: _MacTypography.body(isDark),
                    ),
                    subtitle: Text(
                      'When off, only filenames and extensions are sent',
                      style: _MacTypography.secondary(isDark),
                    ),
                    trailing: GlassSwitch(
                      value: ctrl.sendFileSnippetsToCloud,
                      onChanged: (value) async {
                        ctrl.setSendFileSnippetsToCloud(value);
                        await ctrl.persistCurrentConfig();
                      },
                    ),
                  ),
                  GlassListTile(
                    leading: Icon(CupertinoIcons.timer, color: c.iconMuted),
                    title: Text(
                      'Request Timeout (ms)',
                      style: _MacTypography.body(isDark),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: GlassTextField(
                        controller: _timeoutController,
                        placeholder: '10000',
                        color: c.inputFill,
                        textStyle: _MacTypography.mono(isDark, fontSize: 12.5),
                        placeholderStyle: _MacTypography.secondary(isDark),
                      ),
                    ),
                  ),
                  Builder(
                    builder: (_) {
                      final state = ctrl.effectiveConnectionState;
                      final statusIcon = switch (state) {
                        AiConnectionState.connected =>
                          CupertinoIcons.checkmark_circle_fill,
                        AiConnectionState.missingKey ||
                        AiConnectionState.rateLimited =>
                          CupertinoIcons.exclamationmark_triangle_fill,
                        AiConnectionState.invalidKey ||
                        AiConnectionState.offline =>
                          CupertinoIcons.xmark_circle_fill,
                      };
                      final (statusBg, statusFg) = switch (state) {
                        AiConnectionState.connected => (c.activeBg, c.activeFg),
                        AiConnectionState.missingKey ||
                        AiConnectionState.rateLimited =>
                          (c.warningBg, c.warningFg),
                        AiConnectionState.invalidKey ||
                        AiConnectionState.offline =>
                          (c.offlineBg, c.offlineFg),
                      };
                      return GlassListTile(
                        leading: Icon(statusIcon, color: statusFg),
                        title: Row(
                          children: [
                            Text('Status', style: _MacTypography.body(isDark)),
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
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            ctrl.rulesFilePath,
                            style: _MacTypography.mono(
                              isDark,
                              fontSize: 11.5,
                              color: c.secondaryText,
                            ),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GlassButton.custom(
                              onTap: _testAiConnection,
                              enabled: !ctrl.checkingAi,
                              surfaceStyle: GlassSurfaceStyle.solid,
                              color: c.inputFill,
                              size: GlassButtonSize.small,
                              child: Text(
                                ctrl.checkingAi
                                    ? 'Testing...'
                                    : 'Test Connection',
                                style: _MacTypography.button(isDark)
                                    .copyWith(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GlassButton.custom(
                              onTap: _saveAiConfiguration,
                              style: GlassButtonStyle.prominent,
                              tintColor: _kMacBlue,
                              size: GlassButtonSize.small,
                              child: Text(
                                'Save',
                                style: _MacTypography.button(
                                  isDark,
                                  color: Colors.white,
                                ).copyWith(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Keyword Regex Rules
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'KEYWORD REGEX RULES (${cfg.keywordRules.length})',
                  style: _MacTypography.microLabel(isDark),
                ),
              ),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < cfg.keywordRules.length; i++)
                    GlassListTile(
                      leading: Icon(
                        CupertinoIcons.tag_fill,
                        size: 17,
                        color: c.iconMuted,
                      ),
                      title: Text(
                        cfg.keywordRules[i].targetCategory,
                        style: _MacTypography.body(isDark),
                      ),
                      subtitle: Text(
                        '${cfg.keywordRules[i].pattern}  •  Priority ${cfg.keywordRules[i].priority}',
                        style: _MacTypography.mono(
                          isDark,
                          fontSize: 11.5,
                          color: c.secondaryText,
                        ),
                      ),
                      trailing: _MacCircleIconButton(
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
              const SizedBox(height: 20),

              // Extension Categories
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'EXTENSION CATEGORIES (${cfg.extensionCategories.length})',
                  style: _MacTypography.microLabel(isDark),
                ),
              ),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  for (final entry in cfg.extensionCategories.entries)
                    GlassListTile(
                      leading: Icon(
                        CupertinoIcons.doc_text_fill,
                        size: 17,
                        color: c.iconMuted,
                      ),
                      title: Text(
                        entry.key,
                        style: _MacTypography.body(isDark),
                      ),
                      subtitle: Text(
                        entry.value.join(', '),
                        style: _MacTypography.mono(
                          isDark,
                          fontSize: 11.5,
                          color: c.secondaryText,
                        ),
                      ),
                      trailing: _MacCircleIconButton(
                        icon: CupertinoIcons.trash,
                        isDark: isDark,
                        isDestructive: true,
                        onPressed: () async {
                          ctrl.removeExtensionCategory(entry.key);
                          await ctrl.persistCurrentConfig();
                        },
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),

              // About Ordo
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('ABOUT ORDO', style: _MacTypography.microLabel(isDark)),
              ),
              const SizedBox(height: 8),
              GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  GlassListTile(
                    leading: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(
                            color: _kMacBlue.withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/branding/ordo_icon.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                    title: Text(
                      'Ordo — Smart File & Storage Cleaner',
                      style: _MacTypography.body(isDark),
                    ),
                    subtitle: Text(
                      'Version 1.0.0 · Linux Desktop · 100% Local-First Privacy',
                      style: _MacTypography.secondary(isDark),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
