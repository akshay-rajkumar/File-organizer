part of 'ordo_mobile_app.dart';

String formatFriendlyDateTime(DateTime utcOrLocal) {
  final dt = utcOrLocal.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = today.subtract(const Duration(days: 1));
  final targetDay = DateTime(dt.year, dt.month, dt.day);

  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minStr = dt.minute.toString().padLeft(2, '0');
  final amPm = dt.hour >= 12 ? 'PM' : 'AM';
  final timeStr = '$hour12:$minStr $amPm';

  if (targetDay == today) return 'Today, $timeStr';
  if (targetDay == yesterday) return 'Yesterday, $timeStr';

  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

class _IosFilesTab extends StatefulWidget {
  const _IosFilesTab({
    super.key,
    required this.controller,
    required this.titleController,
    required this.onOpenHistory,
    required this.onOpenSettings,
    required this.onOrganizeFolder,
  });

  final MobileController controller;
  final GlassLargeTitleController titleController;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenSettings;
  final ValueChanged<String> onOrganizeFolder;

  @override
  State<_IosFilesTab> createState() => _IosFilesTabState();
}

class _IosFilesTabState extends State<_IosFilesTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openFolder(BuildContext context, String path, String title) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => _FolderBrowserScreen(
          controller: widget.controller,
          initialPath: path,
          title: title,
          onOrganizeFolder: widget.onOrganizeFolder,
        ),
      ),
    );
  }

  void _openCategory(BuildContext context, QuickAccessKind kind) {
    HapticFeedback.selectionClick();
    if (kind == QuickAccessKind.downloads) {
      final dl = widget.controller.standardDirectories
          .where((d) => d.id == 'downloads')
          .firstOrNull;
      if (dl != null) {
        _openFolder(context, dl.path, 'Downloads');
        return;
      }
    }
    Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => _QuickCategoryScreen(
          controller: widget.controller,
          kind: kind,
          onOrganizeFolder: widget.onOrganizeFolder,
        ),
      ),
    );
  }

  void _openRecentAll(BuildContext context) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => _RecentFilesScreen(
          controller: widget.controller,
          onOrganizeFolder: widget.onOrganizeFolder,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final filesCtrl = ctrl.files;
    final topPad = MediaQuery.paddingOf(context).top + 48.0;

    return ListenableBuilder(
      listenable: Listenable.merge([ctrl, filesCtrl]),
      builder: (context, _) {
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final counts = filesCtrl.quickAccessCounts;
        final hasSearch = filesCtrl.homeSearchQuery.trim().isNotEmpty;

        final quickTiles = <({
          QuickAccessKind kind,
          IconData icon,
          Color color,
        })>[
          (
            kind: QuickAccessKind.downloads,
            icon: CupertinoIcons.arrow_down_circle_fill,
            color: c.accentBlue,
          ),
          (
            kind: QuickAccessKind.documents,
            icon: CupertinoIcons.doc_text_fill,
            color: const Color(0xFF5856D6),
          ),
          (
            kind: QuickAccessKind.images,
            icon: CupertinoIcons.photo_fill,
            color: const Color(0xFFFF375F),
          ),
          (
            kind: QuickAccessKind.videos,
            icon: CupertinoIcons.play_rectangle_fill,
            color: const Color(0xFFBF5AF2),
          ),
          (
            kind: QuickAccessKind.audio,
            icon: CupertinoIcons.music_note_2,
            color: const Color(0xFFFF9F0A),
          ),
          (
            kind: QuickAccessKind.archives,
            icon: CupertinoIcons.archivebox_fill,
            color: const Color(0xFF64D2FF),
          ),
          (
            kind: QuickAccessKind.apks,
            icon: CupertinoIcons.cube_box_fill,
            color: const Color(0xFF30D158),
          ),
          (
            kind: QuickAccessKind.favourites,
            icon: CupertinoIcons.star_fill,
            color: const Color(0xFFFFD60A),
          ),
          if (filesCtrl.supportsTrashCategory)
            (
              kind: QuickAccessKind.trash,
              icon: CupertinoIcons.trash_fill,
              color: const Color(0xFF8E8E93),
            ),
        ];

        return CustomScrollView(
          controller: widget.titleController.scrollController,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: topPad)),
            GlassLargeTitle(
              text: 'Files',
              controller: widget.titleController,
              fontSize: 32,
              letterSpacing: -0.8,
              padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 10),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _HistoryHeaderButton(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: widget.onOpenHistory,
                  ),
                  const SizedBox(width: 4),
                  _SettingsHeaderButton(
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    onTap: widget.onOpenSettings,
                  ),
                ],
              ),
            ),
            if (!ctrl.hasAllFilesAccess)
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
                          'File Access Needed',
                          style: _IosTypography.title(isDark),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Allow All Files Access so you can browse folders, preview PDFs and media, organize downloads, and clean clutter.',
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
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 124),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Prominent Search Bar
                    GlassTextField(
                      controller: _searchCtrl,
                      placeholder: 'Search files and folders',
                      prefixIcon: Icon(
                        CupertinoIcons.search,
                        size: 16,
                        color: c.iconMuted,
                      ),
                      suffixIcon: hasSearch
                          ? GestureDetector(
                              onTap: () {
                                _searchCtrl.clear();
                                filesCtrl.setHomeSearchQuery('');
                              },
                              child: Icon(
                                CupertinoIcons.xmark_circle_fill,
                                size: 17,
                                color: c.iconMuted,
                              ),
                            )
                          : null,
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.cardSurface,
                      textStyle: _IosTypography.body(isDark),
                      placeholderStyle: _IosTypography.secondary(isDark),
                      onChanged: filesCtrl.setHomeSearchQuery,
                    ),
                    const SizedBox(height: 18),

                    if (hasSearch) ...[
                      Row(
                        children: [
                          Text(
                            filesCtrl.searchingHome
                                ? 'SEARCHING...'
                                : 'RESULTS (${filesCtrl.homeSearchResults.length})',
                            style: _IosTypography.microLabel(isDark),
                          ),
                          const Spacer(),
                          if (filesCtrl.searchingHome)
                            const CupertinoActivityIndicator(radius: 8),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (!filesCtrl.searchingHome &&
                          filesCtrl.homeSearchResults.isEmpty)
                        _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              'No matching files or folders found.',
                              style: _IosTypography.secondary(isDark),
                            ),
                          ),
                        )
                      else
                        _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          child: Column(
                            children: [
                              for (var i = 0;
                                  i < filesCtrl.homeSearchResults.length &&
                                      i < 40;
                                  i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 0.5,
                                    indent: 62,
                                    color: c.hairlineDivider,
                                  ),
                                _FileManagerListRow(
                                  entry: filesCtrl.homeSearchResults[i],
                                  controller: ctrl,
                                  isSelected: false,
                                  selectionMode: false,
                                  onTap: () {
                                    final item =
                                        filesCtrl.homeSearchResults[i];
                                    if (item.isDirectory) {
                                      _openFolder(
                                        context,
                                        item.path,
                                        item.displayName,
                                      );
                                    } else {
                                      openFilePreviewScreen(
                                        context: context,
                                        controller: ctrl,
                                        filePath: item.path,
                                      );
                                    }
                                  },
                                  onOrganizeFolder: widget.onOrganizeFolder,
                                ),
                              ],
                            ],
                          ),
                        ),
                    ] else ...[
                      // Quick Access Grid
                      Row(
                        children: [
                          Text(
                            'QUICK ACCESS',
                            style: _IosTypography.microLabel(isDark),
                          ),
                          const Spacer(),
                          if (filesCtrl.loadingHome)
                            Text(
                              'Updating...',
                              style: _IosTypography.secondary(isDark)
                                  .copyWith(fontSize: 11.5),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LayoutBuilder(
                        builder: (ctx, constraints) {
                          final w = constraints.maxWidth;
                          final cols = w < 330 ? 2 : 3;
                          const gap = 10.0;
                          final itemW = (w - (cols - 1) * gap) / cols;
                          return Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final tile in quickTiles)
                                SizedBox(
                                  width: itemW,
                                  child: _QuickAccessTileCard(
                                    label: tile.kind.label,
                                    icon: tile.icon,
                                    color: tile.color,
                                    count: counts[tile.kind],
                                    isDark: isDark,
                                    reduceTransparency: reduceTransparency,
                                    onTap: () =>
                                        _openCategory(context, tile.kind),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 20),

                      // Recent Files Section
                      Row(
                        children: [
                          Text(
                            'RECENT FILES',
                            style: _IosTypography.microLabel(isDark),
                          ),
                          const Spacer(),
                          if (filesCtrl.recentFiles.isNotEmpty)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _openRecentAll(context),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Text(
                                  'View All',
                                  style: _IosTypography.secondary(isDark)
                                      .copyWith(
                                    color: c.accentBlue,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (filesCtrl.recentFiles.isEmpty && filesCtrl.loadingHome)
                        _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            'Loading recent files...',
                            style: _IosTypography.secondary(isDark),
                          ),
                        )
                      else if (filesCtrl.recentFiles.isEmpty)
                        _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            'Recent downloads, photos, and documents will appear here.',
                            style: _IosTypography.secondary(isDark),
                          ),
                        )
                      else
                        _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          child: Column(
                            children: [
                              for (var i = 0;
                                  i < filesCtrl.recentFiles.length && i < 6;
                                  i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 0.5,
                                    indent: 62,
                                    color: c.hairlineDivider,
                                  ),
                                _FileManagerListRow(
                                  entry: filesCtrl.recentFiles[i],
                                  controller: ctrl,
                                  isSelected: false,
                                  selectionMode: false,
                                  onTap: () => openFilePreviewScreen(
                                    context: context,
                                    controller: ctrl,
                                    filePath: filesCtrl.recentFiles[i].path,
                                  ),
                                  onOrganizeFolder: widget.onOrganizeFolder,
                                ),
                              ],
                            ],
                          ),
                        ),

                      const SizedBox(height: 20),

                      // Storage Volumes Section (Internal, SD, USB when mounted)
                      Text(
                        'STORAGE',
                        style: _IosTypography.microLabel(isDark),
                      ),
                      const SizedBox(height: 8),
                      if (filesCtrl.volumes.isEmpty)
                        _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          child: GlassListTile(
                            leading: _CategoryBadgeIcon(
                              icon: CupertinoIcons.device_phone_portrait,
                              color: c.accentBlue,
                            ),
                            title: Text(
                              'Internal Storage',
                              style: _IosTypography.body(isDark),
                            ),
                            subtitle: Text(
                              'Browse all accessible folders',
                              style: _IosTypography.secondary(isDark),
                            ),
                            trailing: Icon(
                              CupertinoIcons.chevron_right,
                              size: 16,
                              color: c.tertiaryText,
                            ),
                            onTap: () => _openFolder(
                              context,
                              filesCtrl.primaryStorageRoot,
                              'Internal Storage',
                            ),
                          ),
                        )
                      else
                        _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              for (var i = 0;
                                  i < filesCtrl.volumes.length;
                                  i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 22,
                                    color: c.hairlineDivider,
                                  ),
                                _StorageVolumeRow(
                                  volume: filesCtrl.volumes[i],
                                  isDark: isDark,
                                  onTap: () => _openFolder(
                                    context,
                                    filesCtrl.volumes[i].path,
                                    filesCtrl.volumes[i].label,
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

class _QuickAccessTileCard extends StatelessWidget {
  const _QuickAccessTileCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.count,
    required this.isDark,
    required this.reduceTransparency,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final int? count;
  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 82),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: ShapeDecoration(
            color: c.cardSurface,
            shape: ContinuousRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: c.cardBorder, width: 0.75),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: ShapeDecoration(
                      color: color.withValues(alpha: isDark ? 0.22 : 0.14),
                      shape: ContinuousRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Icon(icon, size: 16, color: color),
                  ),
                  const Spacer(),
                  if (count != null)
                    Text(
                      CleanerController.formatCount(count!),
                      style: _IosTypography.secondary(isDark).copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _IosTypography.body(isDark).copyWith(fontSize: 13.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StorageVolumeRow extends StatelessWidget {
  const _StorageVolumeRow({
    required this.volume,
    required this.isDark,
    required this.onTap,
  });

  final StorageVolumeEntry volume;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    final ratio = volume.totalBytes > 0
        ? (volume.usedBytes / volume.totalBytes).clamp(0.0, 1.0)
        : 0.0;
    final icon = switch (volume.kind) {
      'sd' => CupertinoIcons.rectangle_on_rectangle,
      'usb' => CupertinoIcons.arrow_right_arrow_left_square,
      _ => CupertinoIcons.device_phone_portrait,
    };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _CategoryBadgeIcon(icon: icon, color: c.accentBlue),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(volume.label, style: _IosTypography.body(isDark)),
                    const SizedBox(height: 2),
                    Text(
                      '${CleanerController.formatBytes(volume.availableBytes)} available · ${CleanerController.formatBytes(volume.totalBytes)} total',
                      style: _IosTypography.secondary(isDark),
                    ),
                  ],
                ),
              ),
              Icon(
                CupertinoIcons.chevron_right,
                size: 16,
                color: c.tertiaryText,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: c.hairlineDivider,
              valueColor: AlwaysStoppedAnimation<Color>(c.accentBlue),
            ),
          ),
        ],
      ),
    );
  }
}

class _FileManagerListRow extends StatelessWidget {
  const _FileManagerListRow({
    required this.entry,
    required this.controller,
    required this.isSelected,
    required this.selectionMode,
    required this.onTap,
    this.onLongPress,
    this.onMutated,
    this.onOrganizeFolder,
  });

  final FileManagerEntry entry;
  final MobileController controller;
  final bool isSelected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMutated;
  final ValueChanged<String>? onOrganizeFolder;

  @override
  Widget build(BuildContext context) {
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final isFav = controller.files.isFavourite(entry.path);
    final dateText = formatFriendlyDateTime(entry.modifiedAt);
    final subtitle = entry.isDirectory
        ? '${entry.childCount ?? 0} items · $dateText'
        : '${entry.kindLabel} · ${CleanerController.formatBytes(entry.sizeBytes)} · $dateText';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              if (selectionMode) ...[
                _CleanCircleCheck(selected: isSelected, isDark: isDark),
                const SizedBox(width: 10),
              ],
              _FileEntryThumb(
                entry: entry,
                cleaner: controller.cleaner,
                isDark: isDark,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.body(isDark),
                          ),
                        ),
                        if (isFav) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            CupertinoIcons.star_fill,
                            size: 13,
                            color: Color(0xFFFFD60A),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _IosTypography.secondary(isDark)
                          .copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (!selectionMode)
                _FileEntryContextMenu(
                  entry: entry,
                  controller: controller,
                  isDark: isDark,
                  reduceTransparency: reduceTransparency,
                  onMutated: onMutated,
                  onOrganizeFolder: onOrganizeFolder,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileEntryThumb extends StatelessWidget {
  const _FileEntryThumb({
    required this.entry,
    required this.cleaner,
    required this.isDark,
  });

  final FileManagerEntry entry;
  final CleanerController cleaner;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    if (entry.isDirectory) {
      return Container(
        width: 42,
        height: 42,
        decoration: ShapeDecoration(
          color: c.accentBlue.withValues(alpha: 0.14),
          shape: ContinuousRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Icon(CupertinoIcons.folder_fill, size: 20, color: c.accentBlue),
      );
    }

    if (AppMediaScanner.isImagePath(entry.path)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 42,
          height: 42,
          color: c.inputFill,
          child: Image.file(
            File(entry.path),
            cacheWidth: 120,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.low,
            errorBuilder: (_, _, _) => Icon(
              CupertinoIcons.photo,
              size: 18,
              color: c.iconMuted,
            ),
          ),
        ),
      );
    }

    if (AppMediaScanner.isVideoPath(entry.path)) {
      return _InlineMediaThumbTile(
        path: entry.path,
        cleaner: cleaner,
        isDark: isDark,
        onTap: () {},
      );
    }

    final meta = _FileKindMeta.fromExtension(entry.extension);
    return Container(
      width: 42,
      height: 42,
      decoration: ShapeDecoration(
        color: meta.color.withValues(alpha: isDark ? 0.22 : 0.15),
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      child: Icon(meta.icon, size: 19, color: meta.color),
    );
  }
}

class _FileEntryContextMenu extends StatelessWidget {
  const _FileEntryContextMenu({
    required this.entry,
    required this.controller,
    required this.isDark,
    required this.reduceTransparency,
    this.onMutated,
    this.onOrganizeFolder,
  });

  final FileManagerEntry entry;
  final MobileController controller;
  final bool isDark;
  final bool reduceTransparency;
  final VoidCallback? onMutated;
  final ValueChanged<String>? onOrganizeFolder;

  Future<void> _promptManualRename(BuildContext context) async {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final ext = entry.isDirectory ? '' : p.extension(entry.path);
    final base = entry.isDirectory
        ? entry.name
        : p.basenameWithoutExtension(entry.name);
    final textCtrl = TextEditingController(text: base);

    final nextBase = await GlassDialog.show<String>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: entry.isDirectory ? 'Rename Folder' : 'Rename File',
      content: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ext.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Extension $ext stays protected automatically.',
                  style: _IosTypography.secondary(isDark),
                ),
              ),
            GlassTextField(
              controller: textCtrl,
              placeholder: 'New name',
              surfaceStyle: GlassSurfaceStyle.solid,
              color: c.inputFill,
              textStyle: _IosTypography.body(isDark),
              placeholderStyle: _IosTypography.secondary(isDark),
            ),
          ],
        ),
      ),
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Rename',
          isPrimary: true,
          tintColor: c.accentBlue,
          onPressed: () => Navigator.of(context).pop(textCtrl.text.trim()),
        ),
      ],
    );
    textCtrl.dispose();

    if (nextBase == null || nextBase.isEmpty || !context.mounted) return;
    final cleanFull = entry.isDirectory
        ? nextBase
        : const FilenameSanitizer().buildFullFileName(
            baseName: nextBase,
            originalExtension: ext,
            maxBaseLength: 100,
          );
    if (entry.isDirectory) {
      final parent = p.dirname(entry.path);
      final target = p.join(parent, cleanFull);
      if (Directory(target).existsSync()) {
        GlassToast.show(
          context,
          message: 'A folder with that name already exists.',
          type: GlassToastType.warning,
        );
        return;
      }
      Directory(entry.path).renameSync(target);
      GlassToast.show(
        context,
        message: 'Renamed to $cleanFull',
        type: GlassToastType.success,
      );
      onMutated?.call();
      return;
    }

    final res = await AndroidSafeRenameAdapter(controller.storageBridge)
        .renameFile(
      SafeRenameRequest(
        sourcePath: entry.path,
        newFileName: cleanFull,
      ),
    );
    if (!context.mounted) return;
    if (res.success) {
      GlassToast.show(
        context,
        message: 'Renamed to ${res.newFileName}',
        type: GlassToastType.success,
      );
      onMutated?.call();
    } else {
      GlassToast.show(
        context,
        message: res.errorMessage ?? 'Could not rename file.',
        type: GlassToastType.error,
      );
    }
  }

  Future<void> _pickFolderAndCopyOrMove(
    BuildContext context, {
    required bool isMove,
  }) async {
    final dest = await showFolderPickerSheet(
      context: context,
      controller: controller,
      initialPath: p.dirname(entry.path),
      title: isMove ? 'Move to Folder' : 'Copy to Folder',
    );
    if (dest == null || !context.mounted) return;
    final count = isMove
        ? await controller.files.moveFiles([entry.path], dest)
        : await controller.files.copyFiles([entry.path], dest);
    if (!context.mounted) return;
    GlassToast.show(
      context,
      message: isMove
          ? 'Moved $count file(s) to ${p.basename(dest)}'
          : 'Copied $count file(s) to ${p.basename(dest)}',
      type: count > 0 ? GlassToastType.success : GlassToastType.warning,
    );
    if (count > 0) onMutated?.call();
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final confirmed = await GlassDialog.show<bool>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete "${entry.displayName}"?',
      message: entry.isDirectory
          ? 'Permanently delete this folder and its contents? This cannot be undone.'
          : 'Permanently delete this file (${CleanerController.formatBytes(entry.sizeBytes)})? This cannot be undone.',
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
    if (confirmed != true || !context.mounted) return;

    final res = await controller.files.deleteEntities(
      [entry.path],
      cleanupHistoryStore: controller.cleanupHistoryStore,
    );
    await controller.refreshHistory();
    if (!context.mounted) return;
    GlassToast.show(
      context,
      message: res.deletedCount > 0
          ? 'Deleted ${entry.displayName}'
          : 'Could not delete ${entry.displayName}',
      type: res.deletedCount > 0 ? GlassToastType.info : GlassToastType.error,
    );
    if (res.deletedCount > 0) onMutated?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final fav = controller.files.isFavourite(entry.path);
    final canSmartRename = !entry.isDirectory &&
        !entry.isTrashItem &&
        SmartRenameRuleCatalog.isSupportedExtension('.${entry.extension}');

    return GlassMenu(
      useRootOverlay: true,
      menuWidth: 230,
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
        if (entry.isTrashItem)
          GlassMenuItem(
            title: 'Restore',
            height: 44,
            icon: Icon(
              CupertinoIcons.arrow_uturn_left,
              size: 17,
              color: c.accentBlue,
            ),
            titleStyle: _IosTypography.button(
              isDark,
              fontSize: 14.5,
              color: c.accentBlue,
            ),
            onTap: () async {
              final ok = await controller.files.restoreTrashItem(entry);
              if (context.mounted) {
                GlassToast.show(
                  context,
                  message: ok ? 'Restored ${entry.displayName}' : 'Restore failed',
                  type: ok ? GlassToastType.success : GlassToastType.warning,
                );
                if (ok) onMutated?.call();
              }
            },
          ),
        if (!entry.isDirectory && !entry.isTrashItem) ...[
          GlassMenuItem(
            title: 'Open',
            height: 44,
            icon: Icon(CupertinoIcons.eye, size: 17, color: c.iconMuted),
            titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
            onTap: () => openFilePreviewScreen(
              context: context,
              controller: controller,
              filePath: entry.path,
            ),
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
            onTap: () async {
              final res = await controller.files.openFile(entry.path);
              if (!res.opened && context.mounted) {
                GlassToast.show(
                  context,
                  message: res.errorMessage ?? 'No app available to open this file.',
                  type: GlassToastType.warning,
                );
              }
            },
          ),
        ],
        if (entry.isDirectory && onOrganizeFolder != null)
          GlassMenuItem(
            title: 'Organize Folder',
            height: 44,
            icon: Icon(
              CupertinoIcons.folder_badge_person_crop,
              size: 17,
              color: c.accentBlue,
            ),
            titleStyle: _IosTypography.button(
              isDark,
              fontSize: 14.5,
              color: c.accentBlue,
            ),
            onTap: () => onOrganizeFolder!(entry.path),
          ),
        if (canSmartRename)
          GlassMenuItem(
            title: 'Smart Rename',
            height: 44,
            icon: Icon(CupertinoIcons.wand_stars, size: 17, color: c.aiFg),
            titleStyle: _IosTypography.button(
              isDark,
              fontSize: 14.5,
              color: c.aiFg,
            ),
            onTap: () async {
              final renamed = await showSmartRenameSheet(
                context: context,
                controller: controller,
                sourcePath: entry.path,
              );
              if (renamed) onMutated?.call();
            },
          ),
        if (!entry.isTrashItem) ...[
          GlassMenuItem(
            title: 'Rename',
            height: 44,
            icon: Icon(CupertinoIcons.pencil, size: 17, color: c.iconMuted),
            titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
            onTap: () => _promptManualRename(context),
          ),
          if (!entry.isDirectory) ...[
            GlassMenuItem(
              title: 'Copy',
              height: 44,
              icon: Icon(CupertinoIcons.doc_on_doc, size: 17, color: c.iconMuted),
              titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
              onTap: () => _pickFolderAndCopyOrMove(context, isMove: false),
            ),
            GlassMenuItem(
              title: 'Move',
              height: 44,
              icon: Icon(
                CupertinoIcons.folder_fill_badge_plus,
                size: 17,
                color: c.iconMuted,
              ),
              titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
              onTap: () => _pickFolderAndCopyOrMove(context, isMove: true),
            ),
            GlassMenuItem(
              title: 'Share',
              height: 44,
              icon: Icon(CupertinoIcons.share, size: 17, color: c.iconMuted),
              titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
              onTap: () => controller.files.shareFiles([entry.path]),
            ),
          ],
          GlassMenuItem(
            title: fav ? 'Remove Favourite' : 'Add to Favourites',
            height: 44,
            icon: Icon(
              fav ? CupertinoIcons.star_slash : CupertinoIcons.star,
              size: 17,
              color: c.iconMuted,
            ),
            titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
            onTap: () => controller.files.toggleFavourite(entry.path),
          ),
        ],
        GlassMenuItem(
          title: 'File Info',
          height: 44,
          icon: Icon(CupertinoIcons.info_circle, size: 17, color: c.iconMuted),
          titleStyle: _IosTypography.button(isDark, fontSize: 14.5),
          onTap: () => _showFileDetailsSheet(
            context: context,
            controller: controller,
            operation: MoveOperation(
              sourcePath: entry.path,
              destinationPath: entry.path,
              category: entry.isDirectory ? 'Folder' : entry.kindLabel,
              action: OperationAction.skip,
              reason: entry.isDirectory ? 'Folder' : 'File information',
              usedAi: false,
            ),
            targetDirectory: p.dirname(entry.path),
            onDeleted: onMutated,
          ),
        ),
        GlassMenuDivider(height: 9, indent: 12, color: c.hairlineDivider),
        GlassMenuItem(
          title: 'Delete',
          height: 44,
          isDestructive: true,
          icon: Icon(CupertinoIcons.trash, size: 17, color: c.destructiveRed),
          titleStyle: _IosTypography.button(
            isDark,
            fontSize: 14.5,
            color: c.destructiveRed,
          ),
          onTap: () => _confirmDelete(context),
        ),
      ],
    );
  }
}

class _FolderBrowserScreen extends StatefulWidget {
  const _FolderBrowserScreen({
    required this.controller,
    required this.initialPath,
    required this.title,
    this.onOrganizeFolder,
  });

  final MobileController controller;
  final String initialPath;
  final String title;
  final ValueChanged<String>? onOrganizeFolder;

  @override
  State<_FolderBrowserScreen> createState() => _FolderBrowserScreenState();
}

class _FolderBrowserScreenState extends State<_FolderBrowserScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final List<String> _pathStack = [];
  List<FileManagerEntry> _entries = const [];
  bool _loading = true;
  String _query = '';
  final Set<String> _selectedPaths = {};

  String get _currentPath =>
      _pathStack.isEmpty ? widget.initialPath : _pathStack.last;

  @override
  void initState() {
    super.initState();
    _pathStack.add(widget.initialPath);
    unawaited(_loadCurrentFolder());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentFolder() async {
    setState(() => _loading = true);
    final items = await widget.controller.files.listDirectory(_currentPath);
    if (!mounted) return;
    setState(() {
      _entries = items;
      _loading = false;
      _selectedPaths.removeWhere(
        (pth) => !items.any((e) => e.path == pth),
      );
    });
  }

  void _openSubfolder(String path) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedPaths.clear();
      _pathStack.add(path);
    });
    unawaited(_loadCurrentFolder());
  }

  bool _navigateUpIfPossible() {
    if (_selectedPaths.isNotEmpty) {
      setState(() => _selectedPaths.clear());
      return true;
    }
    if (_pathStack.length > 1) {
      setState(() {
        _pathStack.removeLast();
        _selectedPaths.clear();
      });
      unawaited(_loadCurrentFolder());
      return true;
    }
    return false;
  }

  Future<void> _promptCreateFolder() async {
    final isDark = widget.controller.isDarkMode;
    final c = _IosColors(
      isDark,
      reduceTransparency: widget.controller.reduceTransparency,
    );
    final nameCtrl = TextEditingController();
    var dialogOpen = true;
    var dialogActionDone = false;
    await GlassDialog.show<void>(
      context: context,
      quality: widget.controller.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'New Folder',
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
          onPressed: () {
            if (!dialogOpen || dialogActionDone) return;
            dialogActionDone = true;
            Navigator.of(context, rootNavigator: true).pop();
          },
        ),
        GlassDialogAction(
          label: 'Create',
          isPrimary: true,
          tintColor: c.accentBlue,
          onPressed: () async {
            if (!dialogOpen || dialogActionDone) return;
            dialogActionDone = true;
            final ok = await widget.controller.files.createFolder(
              _currentPath,
              nameCtrl.text,
            );
            if (mounted && dialogOpen) {
              Navigator.of(context, rootNavigator: true).pop();
            }
            if (ok && mounted) unawaited(_loadCurrentFolder());
          },
        ),
      ],
    ).whenComplete(() => dialogOpen = false);
    nameCtrl.dispose();
  }

  void _showFolderInfoDialog() {
    final isDark = widget.controller.isDarkMode;
    final c = _IosColors(
      isDark,
      reduceTransparency: widget.controller.reduceTransparency,
    );
    final fileBytes = _entries
        .where((e) => !e.isDirectory)
        .fold<int>(0, (s, e) => s + e.sizeBytes);
    final folderCount = _entries.where((e) => e.isDirectory).length;
    final fileCount = _entries.length - folderCount;
    GlassDialog.show<void>(
      context: context,
      quality: widget.controller.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: p.basename(_currentPath),
      message:
          'Folders: $folderCount\nFiles: $fileCount (${CleanerController.formatBytes(fileBytes)})\n\nLocation: $_currentPath',
      actions: [
        GlassDialogAction(
          label: 'Close',
          isPrimary: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final filesCtrl = ctrl.files;

    return PopScope(
      canPop: _pathStack.length <= 1 && _selectedPaths.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _navigateUpIfPossible();
        }
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([ctrl, filesCtrl]),
        builder: (context, _) {
          final isDark = ctrl.isDarkMode;
          final reduceTransparency = ctrl.reduceTransparency;
          final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
          final bottomPad = MediaQuery.paddingOf(context).bottom;
          final sorted = filesCtrl.sortEntries(_entries);
          final q = _query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? sorted
              : sorted
                  .where((e) => e.displayName.toLowerCase().contains(q))
                  .toList(growable: false);
          final inSelection = _selectedPaths.isNotEmpty;

          // Build clean breadcrumb trail relative to initialPath
          final relCrumbs = <({String label, String path})>[
            (label: widget.title, path: widget.initialPath),
          ];
          if (_currentPath != widget.initialPath) {
            final rel = p.relative(_currentPath, from: widget.initialPath);
            var running = widget.initialPath;
            for (final seg in rel.split('/')) {
              if (seg.isEmpty || seg == '.') continue;
              running = p.join(running, seg);
              relCrumbs.add((label: seg, path: running));
            }
          }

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
                      // Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                        child: Row(
                          children: [
                            _SettingsBackButton(
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              onTap: () {
                                if (!_navigateUpIfPossible()) {
                                  Navigator.of(context).maybePop();
                                }
                              },
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                inSelection
                                    ? '${_selectedPaths.length} Selected'
                                    : relCrumbs.last.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _IosTypography.title(isDark),
                              ),
                            ),
                            _IosCircleIconButton(
                              icon: filesCtrl.isGridView
                                  ? CupertinoIcons.list_bullet
                                  : CupertinoIcons.square_grid_2x2,
                              isDark: isDark,
                              onPressed: filesCtrl.toggleGridView,
                            ),
                            _IosPullDownButton<FileSortField>(
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              icon: CupertinoIcons.arrow_up_arrow_down,
                              label: filesCtrl.sortField.label,
                              menuWidth: 185,
                              selectedValue: filesCtrl.sortField,
                              onSelected: (field) => filesCtrl.setSort(field),
                              options: [
                                for (final field in FileSortField.values)
                                  _PullDownOption(
                                    value: field,
                                    label:
                                        '${field.label} ${filesCtrl.sortField == field ? (filesCtrl.sortAscending ? '↑' : '↓') : ''}',
                                  ),
                              ],
                            ),
                            GlassMenu(
                              useRootOverlay: true,
                              menuWidth: 205,
                              menuBorderRadius: 18,
                              opaqueColor: c.menuOpaqueColor,
                              border:
                                  BorderSide(color: c.overlayBorder, width: 1),
                              settings: c.overlaySettings,
                              quality: reduceTransparency
                                  ? GlassQuality.minimal
                                  : null,
                              triggerBuilder: (ctx, toggle) =>
                                  _IosCircleIconButton(
                                icon: CupertinoIcons.ellipsis_circle,
                                isDark: isDark,
                                onPressed: toggle,
                              ),
                              items: [
                                GlassMenuItem(
                                  title: 'New Folder',
                                  height: 44,
                                  icon: Icon(
                                    CupertinoIcons.folder_badge_plus,
                                    size: 17,
                                    color: c.iconMuted,
                                  ),
                                  titleStyle: _IosTypography.button(
                                    isDark,
                                    fontSize: 14.5,
                                  ),
                                  onTap: _promptCreateFolder,
                                ),
                                GlassMenuItem(
                                  title: 'Refresh',
                                  height: 44,
                                  icon: Icon(
                                    CupertinoIcons.arrow_clockwise,
                                    size: 17,
                                    color: c.iconMuted,
                                  ),
                                  titleStyle: _IosTypography.button(
                                    isDark,
                                    fontSize: 14.5,
                                  ),
                                  onTap: _loadCurrentFolder,
                                ),
                                GlassMenuItem(
                                  title: 'Folder Info',
                                  height: 44,
                                  icon: Icon(
                                    CupertinoIcons.info_circle,
                                    size: 17,
                                    color: c.iconMuted,
                                  ),
                                  titleStyle: _IosTypography.button(
                                    isDark,
                                    fontSize: 14.5,
                                  ),
                                  onTap: _showFolderInfoDialog,
                                ),
                                if (widget.onOrganizeFolder != null)
                                  GlassMenuItem(
                                    title: 'Organize This Folder',
                                    height: 44,
                                    icon: Icon(
                                      CupertinoIcons.folder_badge_person_crop,
                                      size: 17,
                                      color: c.accentBlue,
                                    ),
                                    titleStyle: _IosTypography.button(
                                      isDark,
                                      fontSize: 14.5,
                                      color: c.accentBlue,
                                    ),
                                    onTap: () {
                                      Navigator.of(context).pop();
                                      widget.onOrganizeFolder!(_currentPath);
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Breadcrumbs
                      SizedBox(
                        height: 32,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: relCrumbs.length,
                          separatorBuilder: (_, _) => Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Icon(
                                CupertinoIcons.chevron_right,
                                size: 12,
                                color: c.tertiaryText,
                              ),
                            ),
                          ),
                          itemBuilder: (_, idx) {
                            final crumb = relCrumbs[idx];
                            final isLast = idx == relCrumbs.length - 1;
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: isLast
                                  ? null
                                  : () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        final cutIdx = _pathStack
                                            .indexOf(crumb.path);
                                        if (cutIdx >= 0) {
                                          _pathStack.removeRange(
                                            cutIdx + 1,
                                            _pathStack.length,
                                          );
                                        }
                                        _selectedPaths.clear();
                                      });
                                      unawaited(_loadCurrentFolder());
                                    },
                              child: Center(
                                child: Text(
                                  crumb.label,
                                  style: _IosTypography.secondary(isDark)
                                      .copyWith(
                                    color:
                                        isLast ? c.primaryText : c.accentBlue,
                                    fontWeight: isLast
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      // Search in folder
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                        child: GlassTextField(
                          controller: _searchCtrl,
                          placeholder: 'Filter current folder...',
                          prefixIcon: Icon(
                            CupertinoIcons.search,
                            size: 16,
                            color: c.iconMuted,
                          ),
                          surfaceStyle: GlassSurfaceStyle.solid,
                          color: c.cardSurface,
                          textStyle: _IosTypography.body(isDark),
                          placeholderStyle: _IosTypography.secondary(isDark),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),

                      Expanded(
                        child: _loading
                            ? const Center(child: CupertinoActivityIndicator())
                            : filtered.isEmpty
                                ? Center(
                                    child: Text(
                                      'This folder is empty.',
                                      style: _IosTypography.secondary(isDark),
                                    ),
                                  )
                                : filesCtrl.isGridView
                                    ? GridView.builder(
                                        padding: EdgeInsets.fromLTRB(
                                          16,
                                          4,
                                          16,
                                          inSelection
                                              ? bottomPad + 90
                                              : bottomPad + 24,
                                        ),
                                        gridDelegate:
                                            const SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: 3,
                                          crossAxisSpacing: 10,
                                          mainAxisSpacing: 10,
                                          childAspectRatio: 0.84,
                                        ),
                                        itemCount: filtered.length,
                                        itemBuilder: (ctx, i) {
                                          final entry = filtered[i];
                                          final sel = _selectedPaths
                                              .contains(entry.path);
                                          return GestureDetector(
                                            onTap: () {
                                              if (inSelection) {
                                                setState(() {
                                                  if (sel) {
                                                    _selectedPaths
                                                        .remove(entry.path);
                                                  } else {
                                                    _selectedPaths
                                                        .add(entry.path);
                                                  }
                                                });
                                              } else if (entry.isDirectory) {
                                                _openSubfolder(entry.path);
                                              } else {
                                                openFilePreviewScreen(
                                                  context: context,
                                                  controller: ctrl,
                                                  filePath: entry.path,
                                                );
                                              }
                                            },
                                            onLongPress: () {
                                              HapticFeedback.mediumImpact();
                                              setState(() => _selectedPaths
                                                  .add(entry.path));
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.all(10),
                                              decoration: ShapeDecoration(
                                                color: sel
                                                    ? c.accentBlue
                                                        .withValues(alpha: 0.16)
                                                    : c.cardSurface,
                                                shape: ContinuousRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(18),
                                                  side: BorderSide(
                                                    color: sel
                                                        ? c.accentBlue
                                                        : c.cardBorder,
                                                    width: sel ? 1.5 : 0.75,
                                                  ),
                                                ),
                                              ),
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  _FileEntryThumb(
                                                    entry: entry,
                                                    cleaner: ctrl.cleaner,
                                                    isDark: isDark,
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    entry.displayName,
                                                    maxLines: 2,
                                                    textAlign: TextAlign.center,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: _IosTypography.body(
                                                            isDark)
                                                        .copyWith(fontSize: 12),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      )
                                    : ListView.builder(
                                        physics: const BouncingScrollPhysics(
                                          parent:
                                              AlwaysScrollableScrollPhysics(),
                                        ),
                                        padding: EdgeInsets.fromLTRB(
                                          16,
                                          0,
                                          16,
                                          inSelection
                                              ? bottomPad + 90
                                              : bottomPad + 24,
                                        ),
                                        itemCount: filtered.length,
                                        itemBuilder: (ctx, i) {
                                          final entry = filtered[i];
                                          final isFirst = i == 0;
                                          final isLast =
                                              i == filtered.length - 1;
                                          final sel = _selectedPaths
                                              .contains(entry.path);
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
                                              decoration: BoxDecoration(
                                                color: c.cardSurface,
                                                border: Border(
                                                  left: BorderSide(
                                                      color: c.cardBorder,
                                                      width: 0.75),
                                                  right: BorderSide(
                                                      color: c.cardBorder,
                                                      width: 0.75),
                                                  top: isFirst
                                                      ? BorderSide(
                                                          color: c.cardBorder,
                                                          width: 0.75)
                                                      : BorderSide.none,
                                                  bottom: isLast
                                                      ? BorderSide(
                                                          color: c.cardBorder,
                                                          width: 0.75)
                                                      : BorderSide.none,
                                                ),
                                              ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  _FileManagerListRow(
                                                    entry: entry,
                                                    controller: ctrl,
                                                    isSelected: sel,
                                                    selectionMode: inSelection,
                                                    onMutated:
                                                        _loadCurrentFolder,
                                                    onOrganizeFolder:
                                                        widget.onOrganizeFolder,
                                                    onTap: () {
                                                      if (inSelection) {
                                                        setState(() {
                                                          if (sel) {
                                                            _selectedPaths
                                                                .remove(
                                                                    entry.path);
                                                          } else {
                                                            _selectedPaths
                                                                .add(entry.path);
                                                          }
                                                        });
                                                      } else if (entry
                                                          .isDirectory) {
                                                        _openSubfolder(
                                                            entry.path);
                                                      } else {
                                                        openFilePreviewScreen(
                                                          context: context,
                                                          controller: ctrl,
                                                          filePath: entry.path,
                                                        );
                                                      }
                                                    },
                                                    onLongPress: () {
                                                      HapticFeedback
                                                          .mediumImpact();
                                                      setState(() =>
                                                          _selectedPaths
                                                              .add(entry.path));
                                                    },
                                                  ),
                                                  if (!isLast)
                                                    Divider(
                                                      height: 0.5,
                                                      indent: 64,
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
              if (inSelection)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: bottomPad + 12,
                  child: _MultiFileActionBar(
                    selectedPaths: _selectedPaths.toList(),
                    entries: _entries,
                    controller: ctrl,
                    currentDir: _currentPath,
                    onDone: () {
                      setState(() => _selectedPaths.clear());
                      unawaited(_loadCurrentFolder());
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MultiFileActionBar extends StatelessWidget {
  const _MultiFileActionBar({
    required this.selectedPaths,
    required this.entries,
    required this.controller,
    required this.currentDir,
    required this.onDone,
  });

  final List<String> selectedPaths;
  final List<FileManagerEntry> entries;
  final MobileController controller;
  final String currentDir;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final selectedFilesOnly = selectedPaths.where((pth) {
      final match = entries.where((e) => e.path == pth).firstOrNull;
      return match != null && !match.isDirectory;
    }).toList();
    final supportedSmartRename = selectedFilesOnly
        .where(
          (pth) =>
              SmartRenameRuleCatalog.isSupportedExtension(p.extension(pth)),
        )
        .toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: ShapeDecoration(
        color: reduceTransparency
            ? c.cardSurface
            : (isDark ? const Color(0xEB1C1C22) : const Color(0xF0FFFFFF)),
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: c.overlayBorder, width: 0.9),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (selectedFilesOnly.isNotEmpty) ...[
              _BarPillButton(
                label: 'Copy',
                icon: CupertinoIcons.doc_on_doc,
                color: c.primaryText,
                onTap: () async {
                  final dest = await showFolderPickerSheet(
                    context: context,
                    controller: controller,
                    initialPath: currentDir,
                    title: 'Copy ${selectedFilesOnly.length} Files',
                  );
                  if (dest != null) {
                    await controller.files.copyFiles(selectedFilesOnly, dest);
                    onDone();
                  }
                },
              ),
              _BarPillButton(
                label: 'Move',
                icon: CupertinoIcons.folder_fill_badge_plus,
                color: c.primaryText,
                onTap: () async {
                  final dest = await showFolderPickerSheet(
                    context: context,
                    controller: controller,
                    initialPath: currentDir,
                    title: 'Move ${selectedFilesOnly.length} Files',
                  );
                  if (dest != null) {
                    await controller.files.moveFiles(selectedFilesOnly, dest);
                    onDone();
                  }
                },
              ),
              _BarPillButton(
                label: 'Share',
                icon: CupertinoIcons.share,
                color: c.primaryText,
                onTap: () => controller.files.shareFiles(selectedFilesOnly),
              ),
            ],
            if (supportedSmartRename.isNotEmpty)
              _BarPillButton(
                label: 'Smart Rename',
                icon: CupertinoIcons.wand_stars,
                color: c.aiFg,
                onTap: () {
                  onDone();
                  openSmartRenameReviewForPaths(
                    context: context,
                    controller: controller,
                    directoryTitle: p.basename(currentDir),
                    directoryPath: currentDir,
                    paths: supportedSmartRename,
                  );
                },
              ),
            _BarPillButton(
              label: 'Delete',
              icon: CupertinoIcons.trash,
              color: c.destructiveRed,
              onTap: () async {
                final ok = await GlassDialog.show<bool>(
                  context: context,
                  quality: reduceTransparency ? GlassQuality.minimal : null,
                  settings: c.overlaySettings,
                  title: 'Delete ${selectedPaths.length} Items?',
                  message: 'Permanent deletion cannot be undone.',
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
                if (ok == true) {
                  await controller.files.deleteEntities(
                    selectedPaths,
                    cleanupHistoryStore: controller.cleanupHistoryStore,
                  );
                  await controller.refreshHistory();
                  onDone();
                }
              },
            ),
            _BarPillButton(
              label: 'Done',
              icon: CupertinoIcons.xmark,
              color: c.accentBlue,
              onTap: onDone,
            ),
          ],
        ),
      ),
    );
  }
}

class _BarPillButton extends StatelessWidget {
  const _BarPillButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickCategoryScreen extends StatefulWidget {
  const _QuickCategoryScreen({
    required this.controller,
    required this.kind,
    this.onOrganizeFolder,
  });

  final MobileController controller;
  final QuickAccessKind kind;
  final ValueChanged<String>? onOrganizeFolder;

  @override
  State<_QuickCategoryScreen> createState() => _QuickCategoryScreenState();
}

class _QuickCategoryScreenState extends State<_QuickCategoryScreen> {
  List<FileManagerEntry> _items = const [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() => _loading = true);
    final items = await widget.controller.files.listCategoryFiles(
      widget.kind,
      refresh: refresh,
    );
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isDark = ctrl.isDarkMode;
    final reduceTransparency = ctrl.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _items
        : _items
            .where((e) => e.displayName.toLowerCase().contains(q))
            .toList(growable: false);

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
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.kind.label,
                          style: _IosTypography.title(isDark),
                        ),
                      ),
                      _IosCircleIconButton(
                        icon: CupertinoIcons.arrow_clockwise,
                        isDark: isDark,
                        onPressed: () => _load(refresh: true),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: GlassTextField(
                    placeholder: 'Filter ${widget.kind.label.toLowerCase()}...',
                    prefixIcon:
                        Icon(CupertinoIcons.search, size: 16, color: c.iconMuted),
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.cardSurface,
                    textStyle: _IosTypography.body(isDark),
                    placeholderStyle: _IosTypography.secondary(isDark),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CupertinoActivityIndicator())
                      : filtered.isEmpty
                          ? Center(
                              child: Text(
                                'No ${widget.kind.label.toLowerCase()} found.',
                                style: _IosTypography.secondary(isDark),
                              ),
                            )
                          : ListView.builder(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                MediaQuery.paddingOf(context).bottom + 24,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final item = filtered[i];
                                final isFirst = i == 0;
                                final isLast = i == filtered.length - 1;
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
                                        _FileManagerListRow(
                                          entry: item,
                                          controller: ctrl,
                                          isSelected: false,
                                          selectionMode: false,
                                          onMutated: () => _load(refresh: true),
                                          onOrganizeFolder:
                                              widget.onOrganizeFolder,
                                          onTap: () {
                                            if (item.isDirectory) {
                                              Navigator.of(context).push<void>(
                                                CupertinoPageRoute<void>(
                                                  builder: (_) =>
                                                      _FolderBrowserScreen(
                                                    controller: ctrl,
                                                    initialPath: item.path,
                                                    title: item.displayName,
                                                    onOrganizeFolder:
                                                        widget.onOrganizeFolder,
                                                  ),
                                                ),
                                              );
                                            } else {
                                              openFilePreviewScreen(
                                                context: context,
                                                controller: ctrl,
                                                filePath: item.path,
                                              );
                                            }
                                          },
                                        ),
                                        if (!isLast)
                                          Divider(
                                            height: 0.5,
                                            indent: 62,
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
      ],
    );
  }
}

class _RecentFilesScreen extends StatelessWidget {
  const _RecentFilesScreen({
    required this.controller,
    this.onOrganizeFolder,
  });

  final MobileController controller;
  final ValueChanged<String>? onOrganizeFolder;

  @override
  Widget build(BuildContext context) {
    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final recent = controller.files.recentFiles;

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
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(
                    children: [
                      _SettingsBackButton(
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 10),
                      Text('Recent Files', style: _IosTypography.title(isDark)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    itemCount: recent.length,
                    itemBuilder: (_, i) {
                      final item = recent[i];
                      final isFirst = i == 0;
                      final isLast = i == recent.length - 1;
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
                              _FileManagerListRow(
                                entry: item,
                                controller: controller,
                                isSelected: false,
                                selectionMode: false,
                                onOrganizeFolder: onOrganizeFolder,
                                onTap: () => openFilePreviewScreen(
                                  context: context,
                                  controller: controller,
                                  filePath: item.path,
                                ),
                              ),
                              if (!isLast)
                                Divider(
                                  height: 0.5,
                                  indent: 62,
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
      ],
    );
  }
}

Future<String?> showFolderPickerSheet({
  required BuildContext context,
  required MobileController controller,
  required String initialPath,
  String title = 'Choose Folder',
}) async {
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;
  final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
  var currentPath = initialPath;
  Future<List<BrowserFolderEntry>> foldersFuture =
      controller.browseSubdirectories(currentPath);

  return GlassModalSheet.show<String>(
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
            final canGoUp = currentPath != controller.rootStoragePath &&
                p.dirname(currentPath) != currentPath;

            void navigateTo(String nextPath) {
              HapticFeedback.selectionClick();
              setSheetState(() {
                currentPath = nextPath;
                foldersFuture = controller.browseSubdirectories(nextPath);
              });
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
                          onPressed: () => navigateTo(p.dirname(currentPath)),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: _IosTypography.title(isDark)),
                            Text(
                              p.basename(currentPath),
                              overflow: TextOverflow.ellipsis,
                              style: _IosTypography.secondary(isDark),
                            ),
                          ],
                        ),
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
                            child: Center(child: CupertinoActivityIndicator()),
                          );
                        }
                        final items = snapshot.data ?? const [];
                        if (items.isEmpty) {
                          return SizedBox(
                            height: 100,
                            child: Center(
                              child: Text(
                                'No subfolders here.',
                                style: _IosTypography.secondary(isDark),
                              ),
                            ),
                          );
                        }
                        return ListView.separated(
                          shrinkWrap: true,
                          physics: const BouncingScrollPhysics(),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, color: c.hairlineDivider),
                          itemBuilder: (_, idx) {
                            final item = items[idx];
                            return GlassListTile(
                              leading: Icon(
                                CupertinoIcons.folder_fill,
                                color: c.accentBlue,
                              ),
                              title: Text(
                                item.name,
                                style: _IosTypography.body(isDark),
                              ),
                              subtitle: Text(
                                '${item.fileCount} files',
                                style: _IosTypography.secondary(isDark),
                              ),
                              trailing: Icon(
                                CupertinoIcons.chevron_right,
                                size: 15,
                                color: c.tertiaryText,
                              ),
                              onTap: () => navigateTo(item.path),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: GlassButton.custom(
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
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GlassButton.custom(
                          onTap: () => Navigator.of(sheetCtx).pop(currentPath),
                          surfaceStyle: GlassSurfaceStyle.solid,
                          color: c.accentBlue,
                          style: GlassButtonStyle.prominent,
                          tintColor: c.accentBlue,
                          size: GlassButtonSize.medium,
                          shape:
                              const LiquidRoundedSuperellipse(borderRadius: 14),
                          child: Text(
                            'Select Folder',
                            style: _IosTypography.button(
                              isDark,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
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
