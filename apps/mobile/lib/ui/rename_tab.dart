part of 'ordo_mobile_app.dart';

class _IosRenameTab extends StatelessWidget {
  const _IosRenameTab({
    super.key,
    required this.controller,
    required this.titleController,
    required this.onOpenHistory,
    required this.onOpenSettings,
  });

  final MobileController controller;
  final GlassLargeTitleController titleController;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenSettings;

  Future<void> _handleChooseFiles(BuildContext context) async {
    HapticFeedback.selectionClick();
    final picked = await Navigator.of(context).push<List<String>>(
      CupertinoPageRoute<List<String>>(
        builder: (_) => _SupportedFilesPickerScreen(
          controller: controller,
          initialDirectory: controller.targetDirectory,
        ),
      ),
    );
    if (picked == null || picked.isEmpty || !context.mounted) return;
    await openSmartRenameReviewForPaths(
      context: context,
      controller: controller,
      directoryTitle: picked.length == 1
          ? p.basename(picked.first)
          : '${picked.length} Selected Files',
      directoryPath: p.dirname(picked.first),
      paths: picked,
    );
  }

  Future<void> _handleChooseFolder(BuildContext context) async {
    HapticFeedback.selectionClick();
    final folder = await showFolderPickerSheet(
      context: context,
      controller: controller,
      initialPath: controller.targetDirectory,
      title: 'Choose Folder to Rename',
    );
    if (folder == null || !context.mounted) return;

    final paths =
        await controller.smartRename.collectSupportedFilesInFolder(folder);
    if (!context.mounted) return;
    if (paths.isEmpty) {
      GlassToast.show(
        context,
        message: 'No supported PDFs, images, or text files in ${p.basename(folder)}.',
        type: GlassToastType.info,
      );
      return;
    }

    await openSmartRenameReviewForPaths(
      context: context,
      controller: controller,
      directoryTitle: p.basename(folder),
      directoryPath: folder,
      paths: paths,
    );
  }

  Future<void> _handleFindUnnamed(BuildContext context) async {
    HapticFeedback.selectionClick();
    final folder = controller.targetDirectory;
    final scan = await controller.smartRename.scanDiscoveryForDirectory(
      folder,
      resetDirectoryDismissal: true,
    );
    if (!context.mounted) return;
    if (!scan.hasCandidates) {
      GlassToast.show(
        context,
        message: 'All supported files in ${controller.activeFolderName} look clear.',
        type: GlassToastType.info,
      );
      return;
    }

    await openSmartRenameReviewForPaths(
      context: context,
      controller: controller,
      directoryTitle: controller.activeFolderName,
      directoryPath: folder,
      paths: scan.candidates.map((c) => c.path).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top + 48.0;

    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.smartRename]),
      builder: (context, _) {
        final isDark = controller.isDarkMode;
        final reduceTransparency = controller.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final sr = controller.smartRename;
        final recent = sr.recentSuggestions;

        return CustomScrollView(
          controller: titleController.scrollController,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: topPad)),
            GlassLargeTitle(
              text: 'Smart Rename',
              controller: titleController,
              fontSize: 32,
              letterSpacing: -0.8,
              padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 4),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _HistoryHeaderButton(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: onOpenHistory,
                  ),
                  const SizedBox(width: 4),
                  _SettingsHeaderButton(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: onOpenSettings,
                  ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'Give your files meaningful names automatically.',
                  style: _IosTypography.secondary(isDark).copyWith(fontSize: 14),
                ),
              ),
            ),
            if (!controller.hasAllFilesAccess)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                sliver: SliverToBoxAdapter(
                  child: _IosGroupedCard(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'File Access Required',
                          style: _IosTypography.title(isDark),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Grant All Files Access to analyze PDFs, images, and notes on-device.',
                          style: _IosTypography.secondary(isDark),
                        ),
                        const SizedBox(height: 16),
                        _IosPrimarySquircleButton(
                          label: controller.grantStorageAccessLabel,
                          height: 48,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          onTap: () => controller.showDisclosurePrompt(),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 124),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    GlassGroupedSection(
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.cardSurface,
                      margin: EdgeInsets.zero,
                      children: [
                        GlassListTile(
                          leading: _CategoryBadgeIcon(
                            icon: CupertinoIcons.doc_on_doc_fill,
                            color: c.accentBlue,
                          ),
                          title: Text(
                            'Choose Files',
                            style: _IosTypography.body(isDark),
                          ),
                          subtitle: Text(
                            'Select one or multiple PDFs, photos, screenshots, or notes',
                            style: _IosTypography.secondary(isDark),
                          ),
                          trailing: Icon(
                            CupertinoIcons.chevron_right,
                            size: 16,
                            color: c.tertiaryText,
                          ),
                          onTap: () => _handleChooseFiles(context),
                        ),
                        GlassListTile(
                          leading: const _CategoryBadgeIcon(
                            icon: CupertinoIcons.folder_fill,
                            color: Color(0xFF5856D6),
                          ),
                          title: Text(
                            'Choose Folder',
                            style: _IosTypography.body(isDark),
                          ),
                          subtitle: Text(
                            'Analyze all supported files inside a folder',
                            style: _IosTypography.secondary(isDark),
                          ),
                          trailing: Icon(
                            CupertinoIcons.chevron_right,
                            size: 16,
                            color: c.tertiaryText,
                          ),
                          onTap: () => _handleChooseFolder(context),
                        ),
                        GlassListTile(
                          leading: const _CategoryBadgeIcon(
                            icon: CupertinoIcons.wand_stars,
                            color: Color(0xFFBF5AF2),
                          ),
                          title: Text(
                            'Find Unnamed Files',
                            style: _IosTypography.body(isDark),
                          ),
                          subtitle: Text(
                            sr.isScanningDiscovery
                                ? 'Scanning ${controller.activeFolderName}...'
                                : 'Find vague or auto-generated filenames in ${controller.activeFolderName}',
                            style: _IosTypography.secondary(isDark),
                          ),
                          trailing: sr.isScanningDiscovery
                              ? const CupertinoActivityIndicator(radius: 9)
                              : Icon(
                                  CupertinoIcons.chevron_right,
                                  size: 16,
                                  color: c.tertiaryText,
                                ),
                          onTap: () => _handleFindUnnamed(context),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),
                    Text(
                      'SETTINGS & HISTORY',
                      style: _IosTypography.microLabel(isDark),
                    ),
                    const SizedBox(height: 8),
                    GlassGroupedSection(
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.cardSurface,
                      margin: EdgeInsets.zero,
                      children: [
                        GlassListTile(
                          leading: _CategoryBadgeIcon(
                            icon: CupertinoIcons.slider_horizontal_3,
                            color: c.accentBlue,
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
                            CupertinoIcons.chevron_right,
                            size: 16,
                            color: c.tertiaryText,
                          ),
                          onTap: () => openRenamePreferencesScreen(
                            context: context,
                            controller: controller,
                          ),
                        ),
                        GlassListTile(
                          leading: const _CategoryBadgeIcon(
                            icon: CupertinoIcons.clock_fill,
                            color: Color(0xFFFF9F0A),
                          ),
                          title: Text(
                            'Rename History & Undo',
                            style: _IosTypography.body(isDark),
                          ),
                          subtitle: Text(
                            sr.historyBatches.isEmpty
                                ? 'No previous rename operations yet'
                                : '${CleanerController.pluralize(sr.historyBatches.length, 'rename session')} · Tap to undo',
                            style: _IosTypography.secondary(isDark),
                          ),
                          trailing: Icon(
                            CupertinoIcons.chevron_right,
                            size: 16,
                            color: c.tertiaryText,
                          ),
                          onTap: () => showRenameHistorySheet(
                            context: context,
                            controller: controller,
                          ),
                        ),
                      ],
                    ),

                    if (recent.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(
                            'RECENT SUGGESTIONS (${recent.length})',
                            style: _IosTypography.microLabel(isDark),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () {
                              openSmartRenameReviewForPaths(
                                context: context,
                                controller: controller,
                                directoryTitle: 'Recent Suggestions',
                                directoryPath:
                                    p.dirname(recent.first.sourcePath),
                                paths: recent.map((e) => e.sourcePath).toList(),
                              );
                            },
                            child: Text(
                              'Review All',
                              style: _IosTypography.secondary(isDark).copyWith(
                                color: c.accentBlue,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _IosGroupedCard(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        child: Column(
                          children: [
                            for (var i = 0;
                                i < recent.length && i < 4;
                                i++) ...[
                              if (i > 0)
                                Divider(
                                  height: 0.5,
                                  indent: 16,
                                  color: c.hairlineDivider,
                                ),
                              GlassListTile(
                                title: Text(
                                  recent[i].recommendedFileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _IosTypography.body(isDark),
                                ),
                                subtitle: Text(
                                  'From ${recent[i].originalFileName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _IosTypography.secondary(isDark),
                                ),
                                trailing: _MutedPill(
                                  label: recent[i].confidenceLevel.label,
                                  bgColor: switch (recent[i].confidenceLevel) {
                                    ConfidenceLevel.high => c.activeBg,
                                    ConfidenceLevel.medium => c.warningBg,
                                    ConfidenceLevel.low => c.skipBg,
                                  },
                                  fgColor: switch (recent[i].confidenceLevel) {
                                    ConfidenceLevel.high => c.activeFg,
                                    ConfidenceLevel.medium => c.warningFg,
                                    ConfidenceLevel.low => c.skipFg,
                                  },
                                ),
                                onTap: () => showSmartRenameSheet(
                                  context: context,
                                  controller: controller,
                                  sourcePath: recent[i].sourcePath,
                                ),
                              ),
                            ],
                          ],
                        ),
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

class _SupportedFilesPickerScreen extends StatefulWidget {
  const _SupportedFilesPickerScreen({
    required this.controller,
    required this.initialDirectory,
  });

  final MobileController controller;
  final String initialDirectory;

  @override
  State<_SupportedFilesPickerScreen> createState() =>
      _SupportedFilesPickerScreenState();
}

class _SupportedFilesPickerScreenState
    extends State<_SupportedFilesPickerScreen> {
  final Set<String> _picked = {};
  late String _currentDir = widget.initialDirectory;
  List<FileManagerEntry> _entries = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await widget.controller.files.listDirectory(_currentDir);
    if (!mounted) return;
    setState(() {
      _entries = list
          .where(
            (e) =>
                e.isDirectory ||
                SmartRenameRuleCatalog.isSupportedExtension('.${e.extension}'),
          )
          .toList(growable: false);
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isDark = ctrl.isDarkMode;
    final reduceTransparency = ctrl.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final bottomPad = MediaQuery.paddingOf(context).bottom;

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
        Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Row(
                    children: [
                      _SettingsBackButton(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Choose Files',
                              style: _IosTypography.title(isDark),
                            ),
                            Text(
                              p.basename(_currentDir),
                              overflow: TextOverflow.ellipsis,
                              style: _IosTypography.secondary(isDark),
                            ),
                          ],
                        ),
                      ),
                      if (_currentDir != ctrl.rootStoragePath &&
                          p.dirname(_currentDir) != _currentDir)
                        _IosCircleIconButton(
                          icon: CupertinoIcons.arrow_up_circle,
                          isDark: isDark,
                          onPressed: () {
                            setState(() => _currentDir = p.dirname(_currentDir));
                            unawaited(_load());
                          },
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CupertinoActivityIndicator())
                      : _entries.isEmpty
                          ? Center(
                              child: Text(
                                'No supported files or subfolders here.',
                                style: _IosTypography.secondary(isDark),
                              ),
                            )
                          : ListView.builder(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                bottomPad + 92,
                              ),
                              itemCount: _entries.length,
                              itemBuilder: (_, i) {
                                final e = _entries[i];
                                final isFirst = i == 0;
                                final isLast = i == _entries.length - 1;
                                final selected = _picked.contains(e.path);
                                return ClipRRect(
                                  borderRadius: BorderRadius.vertical(
                                    top: isFirst
                                        ? const Radius.circular(18)
                                        : Radius.zero,
                                    bottom: isLast
                                        ? const Radius.circular(18)
                                        : Radius.zero,
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(color: c.cardSurface),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            if (e.isDirectory) {
                                              setState(() => _currentDir = e.path);
                                              unawaited(_load());
                                            } else {
                                              setState(() {
                                                if (selected) {
                                                  _picked.remove(e.path);
                                                } else {
                                                  _picked.add(e.path);
                                                }
                                              });
                                            }
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 10,
                                            ),
                                            child: Row(
                                              children: [
                                                if (!e.isDirectory) ...[
                                                  _CleanCircleCheck(
                                                    selected: selected,
                                                    isDark: isDark,
                                                  ),
                                                  const SizedBox(width: 10),
                                                ],
                                                _FileEntryThumb(
                                                  entry: e,
                                                  cleaner: ctrl.cleaner,
                                                  isDark: isDark,
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        e.displayName,
                                                        maxLines: 1,
                                                        overflow:
                                                            TextOverflow.ellipsis,
                                                        style: _IosTypography.body(
                                                            isDark),
                                                      ),
                                                      Text(
                                                        e.isDirectory
                                                            ? 'Folder'
                                                            : CleanerController
                                                                .formatBytes(
                                                                    e.sizeBytes),
                                                        style: _IosTypography
                                                            .secondary(isDark),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (e.isDirectory)
                                                  Icon(
                                                    CupertinoIcons.chevron_right,
                                                    size: 16,
                                                    color: c.tertiaryText,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (!isLast)
                                          Divider(
                                            height: 0.5,
                                            indent: 58,
                                            color: c.hairlineDivider,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: bottomPad + 14,
          child: GlassButton.custom(
            enabled: _picked.isNotEmpty,
            onTap: () => Navigator.of(context).pop(_picked.toList()),
            useOwnLayer: !reduceTransparency,
            surfaceStyle: c.floatingSurfaceStyle,
            style: GlassButtonStyle.prominent,
            tintColor: c.accentBlue,
            color: _picked.isEmpty
                ? c.inputFill
                : (reduceTransparency ? c.accentBlue : null),
            size: GlassButtonSize.large,
            shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
            child: Text(
              _picked.isEmpty
                  ? 'Select Files'
                  : 'Analyze ${CleanerController.pluralize(_picked.length, 'File')}',
              style: _IosTypography.button(
                isDark,
                color: _picked.isEmpty ? c.secondaryText : Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
