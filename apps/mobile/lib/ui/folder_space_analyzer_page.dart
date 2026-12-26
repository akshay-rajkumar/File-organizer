part of 'ordo_mobile_app.dart';

class _FolderSpaceAnalyzerPage extends StatefulWidget {
  const _FolderSpaceAnalyzerPage({
    required this.controller,
    required this.cleaner,
  });

  final MobileController controller;
  final CleanerController cleaner;

  @override
  State<_FolderSpaceAnalyzerPage> createState() =>
      _FolderSpaceAnalyzerPageState();
}

class _FolderSpaceAnalyzerPageState extends State<_FolderSpaceAnalyzerPage> {
  int _modeIndex = 0; // 0: Folders, 1: Recent (7d)
  String? _currentFolderPath;
  final Set<String> _selectedFilePaths = <String>{};

  static const List<Color> _segmentPalette = [
    Color(0xFF0A84FF),
    Color(0xFFFF375F),
    Color(0xFFBF5AF2),
    Color(0xFF30D158),
    Color(0xFFFF9F0A),
    Color(0xFF8E8E93),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.cleaner.folderSpaceResult == null &&
        !widget.cleaner.isAnalyzingSpace) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(widget.cleaner.analyzeFolderSpace());
        }
      });
    }
  }

  List<FolderSpaceNode> _buildBreadcrumbs(
    FolderSpaceNode root,
    String targetPath,
  ) {
    final trail = <FolderSpaceNode>[];

    bool walk(FolderSpaceNode node) {
      trail.add(node);
      if (node.path == targetPath) return true;
      for (final sub in node.subFolders) {
        if (targetPath == sub.path ||
            targetPath.startsWith('${sub.path}/')) {
          if (walk(sub)) return true;
        }
      }
      trail.removeLast();
      return false;
    }

    if (!walk(root)) {
      return [root];
    }
    return trail;
  }

  Future<void> _confirmAndDeleteFiles(List<CleanableItem> selected) async {
    if (selected.isEmpty || widget.cleaner.isDeleting) return;
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final totalBytes = selected.fold<int>(0, (s, e) => s + e.sizeBytes);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete ${CleanerController.pluralize(selected.length, 'File')}?',
      message:
          'Permanently delete ${CleanerController.pluralize(selected.length, 'file')} (${CleanerController.formatBytes(totalBytes)})? Permanent deletion cannot be undone.',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GlassDialogAction(
          label: 'Delete',
          isDestructive: true,
          isPrimary: true,
          onPressed: () async {
            Navigator.of(context).pop();
            final report = await showIosOperationHud<CleanExecutionReport?>(
              context: context,
              appController: widget.controller,
              activeTitle: 'Deleting...',
              initialTotal: selected.length,
              accentColor: c.destructiveRed,
              task: (hud) => widget.cleaner.deleteSelected(
                selected,
                onProgress: (deletedSoFar, totalCount, _, _) {
                  hud.updateProgress(deletedSoFar, totalCount);
                },
              ),
              onResult: (report, hud) {
                if (report == null) {
                  hud.markPartialError(
                    title: 'Cleanup Failed',
                    subtitle: 'Could not delete selected files',
                  );
                  return;
                }
                final freed = CleanerController.formatBytes(
                  report.reclaimedBytes,
                );
                if (report.failedCount == 0) {
                  hud.markCompleted(
                    title: 'Cleaned',
                    subtitle: 'Freed $freed',
                  );
                } else {
                  hud.markPartialError(
                    title: 'Partially Cleaned',
                    subtitle: 'Freed $freed · ${report.failedCount} skipped',
                  );
                }
              },
            );
            if (!mounted || report == null) return;
            setState(() {
              _selectedFilePaths.removeAll(report.deletedPaths);
            });
          },
        ),
      ],
    );
  }

  String _relativeDateLabel(DateTime dt) {
    final diff = DateTime.now().toUtc().difference(dt.toUtc());
    if (diff.inHours < 24) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays} days ago';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.cleaner]),
      builder: (context, _) {
        final isDark = widget.controller.isDarkMode;
        final reduceTransparency = widget.controller.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final spaceScan = widget.cleaner.folderSpaceResult;
        final volumeUsed = widget.cleaner.overviewBreakdown?.usedBytes ?? 0;

        final rootNode = spaceScan?.root;
        final effectivePath = _currentFolderPath ?? rootNode?.path;
        final currentNode = (rootNode != null && effectivePath != null)
            ? (rootNode.findNodeByPath(effectivePath) ?? rootNode)
            : null;
        final breadcrumbs = (rootNode != null && currentNode != null)
            ? _buildBreadcrumbs(rootNode, currentNode.path)
            : const <FolderSpaceNode>[];

        final activeSelectablePool = _modeIndex == 0
            ? (currentNode?.directFiles ?? const <CleanableItem>[])
            : (spaceScan?.recentHeavyFiles ?? const <CleanableItem>[]);
        final selectedItems = activeSelectablePool
            .where((item) => _selectedFilePaths.contains(item.path))
            .toList(growable: false);
        final selectedBytes = selectedItems.fold<int>(
          0,
          (s, e) => s + e.sizeBytes,
        );

        return GlassPage(
          background: RepaintBoundary(
            child: _IosAmbientBackground(
              isDark: isDark,
              reduceTransparency: reduceTransparency,
            ),
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: DefaultTextStyle(
              style: _IosTypography.base(isDark),
              child: SafeArea(
                bottom: false,
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Top bar + Folders | Recent (7d) switcher
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  _IosCircleIconButton(
                                    icon: CupertinoIcons.back,
                                    isDark: isDark,
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      Navigator.of(context).pop();
                                    },
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Folder Space',
                                      style: _IosTypography.title(isDark)
                                          .copyWith(fontSize: 20),
                                    ),
                                  ),
                                  _IosCircleIconButton(
                                    icon: CupertinoIcons.arrow_clockwise,
                                    isDark: isDark,
                                    onPressed: widget.cleaner.isAnalyzingSpace
                                        ? () {}
                                        : () {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              _selectedFilePaths.clear();
                                            });
                                            widget.cleaner.analyzeFolderSpace(
                                              forceRefresh: true,
                                            );
                                          },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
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
                                selectedTextStyle:
                                    _IosTypography.button(isDark),
                                unselectedTextStyle: _IosTypography.button(
                                  isDark,
                                  color: c.secondaryText,
                                ),
                                segments: const [
                                  GlassSegment(label: 'Folders'),
                                  GlassSegment(label: 'Recent (7d)'),
                                ],
                                selectedIndex: _modeIndex,
                                onSegmentSelected: (idx) {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _modeIndex = idx;
                                    _selectedFilePaths.clear();
                                  });
                                },
                              ),
                            ],
                          ),
                        ),

                        Expanded(
                          child: widget.cleaner.isAnalyzingSpace &&
                                  spaceScan == null
                              ? _buildScanningState(isDark, reduceTransparency, c)
                              : spaceScan == null
                                  ? Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: _IosPrimarySquircleButton(
                                          label: 'Analyze Folder Space',
                                          height: 50,
                                          isDark: isDark,
                                          reduceTransparency:
                                              reduceTransparency,
                                          onTap: () => widget.cleaner
                                              .analyzeFolderSpace(
                                            forceRefresh: true,
                                          ),
                                        ),
                                      ),
                                    )
                                  : AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 200),
                                      switchInCurve: Curves.easeOutCubic,
                                      child: _modeIndex == 0
                                          ? _buildFoldersView(
                                              currentNode: currentNode!,
                                              breadcrumbs: breadcrumbs,
                                              volumeUsed: volumeUsed > 0
                                                  ? volumeUsed
                                                  : spaceScan.root.totalBytes,
                                              isDark: isDark,
                                              reduceTransparency:
                                                  reduceTransparency,
                                              c: c,
                                              hasBottomCta:
                                                  selectedItems.isNotEmpty,
                                            )
                                          : _buildRecent7dView(
                                              scan: spaceScan,
                                              isDark: isDark,
                                              reduceTransparency:
                                                  reduceTransparency,
                                              c: c,
                                              hasBottomCta:
                                                  selectedItems.isNotEmpty,
                                            ),
                                    ),
                        ),
                      ],
                    ),

                    if (selectedItems.isNotEmpty)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: MediaQuery.paddingOf(context).bottom + 14,
                        child: _IosPrimarySquircleButton(
                          label:
                              'Delete Selected (${CleanerController.formatBytes(selectedBytes)})',
                          icon: CupertinoIcons.trash_fill,
                          height: 50,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          enabled: !widget.cleaner.isDeleting,
                          backgroundColor: c.destructiveRed,
                          onTap: () => _confirmAndDeleteFiles(selectedItems),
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

  Widget _buildScanningState(
    bool isDark,
    bool reduceTransparency,
    _IosColors c,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: _IosGroupedCard(
          isDark: isDark,
          reduceTransparency: reduceTransparency,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CupertinoActivityIndicator(radius: 15),
              const SizedBox(height: 14),
              Text(
                widget.cleaner.spaceScanPhase.isEmpty
                    ? 'Analyzing folder space...'
                    : widget.cleaner.spaceScanPhase,
                style: _IosTypography.title(isDark),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.cleaner.spaceScannedFiles} files inspected',
                style: _IosTypography.secondary(isDark).copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.cleaner.cancelSpaceAnalysis();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 9,
                  ),
                  decoration: ShapeDecoration(
                    color: c.offlineBg,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'Cancel',
                    style: _IosTypography.button(
                      isDark,
                      color: c.offlineFg,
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

  Widget _buildFoldersView({
    required FolderSpaceNode currentNode,
    required List<FolderSpaceNode> breadcrumbs,
    required int volumeUsed,
    required bool isDark,
    required bool reduceTransparency,
    required _IosColors c,
    required bool hasBottomCta,
  }) {
    final segments = _computeProportionalSegments(currentNode);
    final pctUsed = volumeUsed > 0
        ? ((currentNode.totalBytes / volumeUsed) * 100).clamp(0.0, 100.0)
        : 0.0;
    final bottomPad =
        MediaQuery.paddingOf(context).bottom + (hasBottomCta ? 90.0 : 28.0);

    return CustomScrollView(
      key: ValueKey('folder_${currentNode.path}'),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        // Breadcrumbs
        SliverToBoxAdapter(
          child: SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: breadcrumbs.length,
              separatorBuilder: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  CupertinoIcons.chevron_right,
                  size: 12,
                  color: c.tertiaryText,
                ),
              ),
              itemBuilder: (_, idx) {
                final node = breadcrumbs[idx];
                final isCurrent = idx == breadcrumbs.length - 1;
                return Center(
                  child: GestureDetector(
                    onTap: isCurrent
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _currentFolderPath = node.path;
                              _selectedFilePaths.clear();
                            });
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: ShapeDecoration(
                        color: isCurrent
                            ? c.accentBlue.withValues(alpha: 0.16)
                            : c.inputFill,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        node.name,
                        style: _IosTypography.button(
                          isDark,
                          fontSize: 12.5,
                          color: isCurrent ? c.accentBlue : c.primaryText,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),

        // Proportional Visual Card
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          sliver: SliverToBoxAdapter(
            child: RepaintBoundary(
              child: _IosGroupedCard(
                isDark: isDark,
                reduceTransparency: reduceTransparency,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                currentNode.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _IosTypography.title(isDark),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${CleanerController.formatBytes(currentNode.totalBytes)} · ${currentNode.fileCount} files · ${pctUsed.toStringAsFixed(1)}% of used space',
                                style: _IosTypography.secondary(isDark).copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        height: 14,
                        color: c.hairlineDivider,
                        child: currentNode.totalBytes <= 0 || segments.isEmpty
                            ? const SizedBox.shrink()
                            : Row(
                                children: [
                                  for (final seg in segments)
                                    Expanded(
                                      flex: ((seg.bytes /
                                                  currentNode.totalBytes) *
                                              1000)
                                          .round()
                                          .clamp(5, 1000),
                                      child: Container(
                                        height: 14,
                                        color: seg.color,
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ),
                    if (segments.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          for (final seg in segments)
                            SizedBox(
                              width: 150,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: seg.color,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${seg.label} (${CleanerController.formatBytes(seg.bytes)})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _IosTypography.secondary(isDark)
                                          .copyWith(
                                        fontSize: 11.5,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),

        if (currentNode.subFolders.isEmpty && currentNode.directFiles.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPad),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: Text(
                  'This folder is empty.',
                  style: _IosTypography.secondary(isDark),
                ),
              ),
            ),
          )
        else ...[
          if (currentNode.subFolders.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'SUBFOLDERS (${currentNode.subFolders.length})',
                  style: _IosTypography.microLabel(isDark),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                currentNode.directFiles.isEmpty ? bottomPad : 16,
              ),
              sliver: SliverToBoxAdapter(
                child: GlassGroupedSection(
                  surfaceStyle: GlassSurfaceStyle.solid,
                  color: c.cardSurface,
                  margin: EdgeInsets.zero,
                  children: [
                    for (final sub in currentNode.subFolders)
                      RepaintBoundary(
                        child: _FolderDrillRow(
                          node: sub,
                          parentTotalBytes: currentNode.totalBytes,
                          isDark: isDark,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _currentFolderPath = sub.path;
                              _selectedFilePaths.clear();
                            });
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],

          if (currentNode.directFiles.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'FILES (${currentNode.directFiles.length})',
                  style: _IosTypography.microLabel(isDark),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad),
              sliver: SliverToBoxAdapter(
                child: GlassGroupedSection(
                  surfaceStyle: GlassSurfaceStyle.solid,
                  color: c.cardSurface,
                  margin: EdgeInsets.zero,
                  children: [
                    for (final file in currentNode.directFiles)
                      RepaintBoundary(
                        child: _SpaceFileRow(
                          item: file,
                          selected: _selectedFilePaths.contains(file.path),
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          cleaner: widget.cleaner,
                          onToggle: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              if (_selectedFilePaths.contains(file.path)) {
                                _selectedFilePaths.remove(file.path);
                              } else {
                                _selectedFilePaths.add(file.path);
                              }
                            });
                          },
                          onPreview: (AppMediaScanner.isImagePath(file.path) ||
                                  AppMediaScanner.isVideoPath(file.path))
                              ? () => _openSpaceLightbox(
                                    currentNode.directFiles,
                                    file,
                                  )
                              : null,
                          onOpenWith: () => triggerOpenFileWith(
                            context: context,
                            cleaner: widget.cleaner,
                            path: file.path,
                          ),
                          onCompress: (AppMediaScanner.isImagePath(file.path) ||
                                  AppMediaScanner.isVideoPath(file.path))
                              ? () => showCompressionOptionsSheet(
                                    context: context,
                                    controller: widget.controller,
                                    cleaner: widget.cleaner,
                                    items: [file],
                                    onCompressed: () => unawaited(
                                      widget.cleaner.analyzeFolderSpace(
                                        forceRefresh: true,
                                      ),
                                    ),
                                  )
                              : null,
                          onDetails: () => _openSpaceDetails(file),
                          onDelete: () => _deleteSingleSpaceFile(file),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildRecent7dView({
    required FolderSpaceScanResult scan,
    required bool isDark,
    required bool reduceTransparency,
    required _IosColors c,
    required bool hasBottomCta,
  }) {
    final recent = scan.recentHeavyFiles;
    final bottomPad =
        MediaQuery.paddingOf(context).bottom + (hasBottomCta ? 90.0 : 28.0);

    return CustomScrollView(
      key: const ValueKey('recent_7d'),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          sliver: SliverToBoxAdapter(
            child: _IosGroupedCard(
              isDark: isDark,
              reduceTransparency: reduceTransparency,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _CategoryBadgeIcon(
                    icon: CupertinoIcons.clock_fill,
                    color: _kIosAmber,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Added in Last 7 Days',
                          style: _IosTypography.title(isDark),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${CleanerController.formatBytes(scan.recentHeavyTotalBytes)} added across ${recent.length} heavy file${recent.length == 1 ? '' : 's'} (≥ 5 MB)',
                          style: _IosTypography.secondary(isDark).copyWith(
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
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
        ),
        if (recent.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 28, 16, bottomPad),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: Text(
                  'No heavy files (≥ 5 MB) added in the last 7 days.',
                  style: _IosTypography.secondary(isDark),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad),
            sliver: SliverToBoxAdapter(
              child: GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  for (final file in recent)
                    RepaintBoundary(
                      child: _SpaceFileRow(
                        item: file,
                        selected: _selectedFilePaths.contains(file.path),
                        isDark: isDark,
                        reduceTransparency: reduceTransparency,
                        cleaner: widget.cleaner,
                        subtitleOverride:
                            '${p.basename(p.dirname(file.path))} · ${_relativeDateLabel(file.modifiedAt)}',
                        onToggle: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            if (_selectedFilePaths.contains(file.path)) {
                              _selectedFilePaths.remove(file.path);
                            } else {
                              _selectedFilePaths.add(file.path);
                            }
                          });
                        },
                        onPreview: (AppMediaScanner.isImagePath(file.path) ||
                                AppMediaScanner.isVideoPath(file.path))
                            ? () => _openSpaceLightbox(recent, file)
                            : null,
                        onOpenWith: () => triggerOpenFileWith(
                          context: context,
                          cleaner: widget.cleaner,
                          path: file.path,
                        ),
                        onCompress: (AppMediaScanner.isImagePath(file.path) ||
                                AppMediaScanner.isVideoPath(file.path))
                            ? () => showCompressionOptionsSheet(
                                  context: context,
                                  controller: widget.controller,
                                  cleaner: widget.cleaner,
                                  items: [file],
                                  onCompressed: () => unawaited(
                                    widget.cleaner.analyzeFolderSpace(
                                      forceRefresh: true,
                                    ),
                                  ),
                                )
                            : null,
                        onDetails: () => _openSpaceDetails(file),
                        onDelete: () => _deleteSingleSpaceFile(file),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _openSpaceDetails(CleanableItem file) {
    HapticFeedback.selectionClick();
    _showFileDetailsSheet(
      context: context,
      controller: widget.controller,
      operation: MoveOperation(
        sourcePath: file.path,
        destinationPath: file.path,
        category: 'Storage',
        action: OperationAction.skip,
        reason: file.reason,
        usedAi: false,
      ),
      targetDirectory: p.dirname(file.path),
      onDeleted: () {
        if (mounted) {
          setState(() => _selectedFilePaths.remove(file.path));
        }
        unawaited(widget.cleaner.recordExternalDeletedPaths({file.path}));
      },
    );
  }

  Future<void> _deleteSingleSpaceFile(CleanableItem file) async {
    final deleted = await confirmAndDeleteSingleCleanableItem(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      item: file,
    );
    if (deleted && mounted) {
      setState(() => _selectedFilePaths.remove(file.path));
    }
  }

  void _openSpaceLightbox(List<CleanableItem> pool, CleanableItem target) {
    final mediaPool = pool
        .where(
          (f) =>
              AppMediaScanner.isImagePath(f.path) ||
              AppMediaScanner.isVideoPath(f.path),
        )
        .toList(growable: false);
    if (mediaPool.isEmpty) return;
    final idx = mediaPool.indexWhere((f) => f.path == target.path);
    showUnifiedMediaPreviewLightbox(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: mediaPool,
      initialIndex: idx < 0 ? 0 : idx,
      isSelectedOverride: (path) => _selectedFilePaths.contains(path),
      onToggleSelectOverride: (item) {
        setState(() {
          if (_selectedFilePaths.contains(item.path)) {
            _selectedFilePaths.remove(item.path);
          } else {
            _selectedFilePaths.add(item.path);
          }
        });
      },
      onItemDeleted: (deletedItem) {
        if (!mounted) return;
        setState(() => _selectedFilePaths.remove(deletedItem.path));
      },
    );
  }

  List<({String label, int bytes, Color color})> _computeProportionalSegments(
    FolderSpaceNode node,
  ) {
    final entries = <({String label, int bytes})>[
      for (final sub in node.subFolders)
        if (sub.totalBytes > 0) (label: sub.name, bytes: sub.totalBytes),
      for (final file in node.directFiles)
        if (file.sizeBytes > 0) (label: file.name, bytes: file.sizeBytes),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes));

    if (entries.isEmpty) return const [];
    final top = entries.take(5).toList();
    final otherBytes = entries.skip(5).fold<int>(0, (s, e) => s + e.bytes);

    return [
      for (var i = 0; i < top.length; i++)
        (label: top[i].label, bytes: top[i].bytes, color: _segmentPalette[i]),
      if (otherBytes > 0)
        (label: 'Other', bytes: otherBytes, color: _segmentPalette[5]),
    ];
  }
}

class _FolderDrillRow extends StatelessWidget {
  const _FolderDrillRow({
    required this.node,
    required this.parentTotalBytes,
    required this.isDark,
    required this.onTap,
  });

  final FolderSpaceNode node;
  final int parentTotalBytes;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    final ratio = parentTotalBytes > 0
        ? (node.totalBytes / parentTotalBytes).clamp(0.0, 1.0)
        : 0.0;
    final pctLabel = '${(ratio * 100).toStringAsFixed(1)}%';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            _CategoryBadgeIcon(
              icon: CupertinoIcons.folder_fill,
              color: c.accentBlue,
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
                          node.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _IosTypography.body(isDark),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        CleanerController.formatBytes(node.totalBytes),
                        style: _IosTypography.mono(
                          isDark,
                          fontSize: 12,
                          color: c.primaryText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${node.fileCount} files · ${node.folderCount} folders',
                          style: _IosTypography.secondary(isDark)
                              .copyWith(fontSize: 11.5),
                        ),
                      ),
                      _MutedPill(
                        label: pctLabel,
                        bgColor: c.categoryBg,
                        fgColor: c.categoryFg,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Container(
                      height: 4,
                      color: c.hairlineDivider,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: ratio.clamp(0.02, 1.0),
                          child: Container(color: c.accentBlue),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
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

class _SpaceFileRow extends StatelessWidget {
  const _SpaceFileRow({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.reduceTransparency,
    required this.cleaner,
    required this.onToggle,
    required this.onOpenWith,
    required this.onDetails,
    required this.onDelete,
    this.onCompress,
    this.onPreview,
    this.subtitleOverride,
  });

  final CleanableItem item;
  final bool selected;
  final bool isDark;
  final bool reduceTransparency;
  final CleanerController cleaner;
  final VoidCallback onToggle;
  final VoidCallback? onPreview;
  final VoidCallback? onCompress;
  final VoidCallback onOpenWith;
  final VoidCallback onDetails;
  final VoidCallback onDelete;
  final String? subtitleOverride;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final local = item.modifiedAt.toLocal();
    final dateText =
        '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    final showMediaThumb = AppMediaScanner.isImagePath(item.path) ||
        AppMediaScanner.isVideoPath(item.path);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              _CleanCircleCheck(selected: selected, isDark: isDark),
              if (showMediaThumb) ...[
                const SizedBox(width: 10),
                _InlineMediaThumbTile(
                  path: item.path,
                  cleaner: cleaner,
                  isDark: isDark,
                  onTap: onPreview ?? onToggle,
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _IosTypography.body(isDark),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleOverride ??
                          '${CleanerController.formatBytes(item.sizeBytes)} · $dateText',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _IosTypography.secondary(isDark).copyWith(
                        fontSize: 11.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                CleanerController.formatBytes(item.sizeBytes),
                style: _IosTypography.mono(
                  isDark,
                  fontSize: 12,
                  color: c.secondaryText,
                ),
              ),
              const SizedBox(width: 8),
              _MediaSideMenuButton(
                isDark: isDark,
                reduceTransparency: reduceTransparency,
                onOpenWith: onOpenWith,
                onCompress: onCompress,
                onDetails: onDetails,
                onDelete: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
