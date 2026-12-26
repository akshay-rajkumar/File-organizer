part of 'ordo_mobile_app.dart';

enum _PhotoQualityTab { similar, blurry }

class _PhotoQualitySheet extends StatefulWidget {
  const _PhotoQualitySheet({
    required this.controller,
    required this.cleaner,
  });

  final MobileController controller;
  final CleanerController cleaner;

  @override
  State<_PhotoQualitySheet> createState() => _PhotoQualitySheetState();
}

class _PhotoQualitySheetState extends State<_PhotoQualitySheet> {
  _PhotoQualityTab _activeTab = _PhotoQualityTab.similar;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.cleaner.photoQualityResult == null &&
          !widget.cleaner.isAnalyzingPhotos) {
        unawaited(widget.cleaner.scanPhotoQuality());
      }
    });
  }

  Future<void> _confirmAndDelete(List<CleanableItem> selectedItems) async {
    if (selectedItems.isEmpty || widget.cleaner.isDeleting) return;
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final totalBytes = selectedItems.fold<int>(0, (s, e) => s + e.sizeBytes);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete ${CleanerController.pluralize(selectedItems.length, 'Photo')}?',
      message:
          'Permanently delete ${CleanerController.pluralize(selectedItems.length, 'selected photo')} (${CleanerController.formatBytes(totalBytes)})? Deleted photos cannot be undone.',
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
              initialTotal: selectedItems.length,
              accentColor: c.destructiveRed,
              task: (hud) => widget.cleaner.deleteSelected(
                selectedItems,
                onProgress: (deletedSoFar, totalCount, _, _) {
                  hud.updateProgress(deletedSoFar, totalCount);
                },
              ),
              onResult: (rep, hud) {
                if (rep == null) {
                  hud.markPartialError(
                    title: 'Cleanup Failed',
                    subtitle: 'Could not delete selected photos',
                  );
                  return;
                }
                final freed = CleanerController.formatBytes(rep.reclaimedBytes);
                if (rep.failedCount == 0) {
                  hud.markCompleted(
                    title: 'Cleaned',
                    subtitle: 'Freed $freed',
                  );
                } else {
                  hud.markPartialError(
                    title: 'Partially Cleaned',
                    subtitle: 'Freed $freed · ${rep.failedCount} skipped',
                  );
                }
              },
            );
            if (!mounted || report == null) return;
            final res = widget.cleaner.photoQualityResult;
            if (report.failedCount == 0 &&
                res != null &&
                res.similarGroups.isEmpty &&
                res.blurryPhotos.isEmpty) {
              Navigator.of(context).pop();
            }
          },
        ),
      ],
    );
  }

  void _openClusterLightbox(SimilarPhotoGroup group, int initialIndex) {
    HapticFeedback.selectionClick();
    final items = group.photos
        .map(
          (p) => p.toCleanableItem(
            reason: p.path == group.bestShot.path
                ? 'Best Shot (${p.width}×${p.height})'
                : 'Similar shot (${p.width}×${p.height})',
            groupId: group.groupId,
          ),
        )
        .toList(growable: false);
    showUnifiedMediaPreviewLightbox(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: items,
      initialIndex: initialIndex,
    );
  }

  void _openBlurryLightbox(List<CleanableItem> blurryItems, int initialIndex) {
    HapticFeedback.selectionClick();
    showUnifiedMediaPreviewLightbox(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: blurryItems,
      initialIndex: initialIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.90;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListenableBuilder(
        listenable: widget.cleaner,
        builder: (context, _) {
          final scanning = widget.cleaner.isAnalyzingPhotos;
          final result = widget.cleaner.photoQualityResult;
          final similarCount = result?.similarGroups.length ?? 0;
          final blurryCount = result?.blurryPhotos.length ?? 0;

          final tabItems = <CleanableItem>[
            if (result != null && _activeTab == _PhotoQualityTab.similar)
              for (final group in result.similarGroups)
                for (final photo in group.photos)
                  photo.toCleanableItem(
                    reason: photo.path == group.bestShot.path
                        ? 'Best Shot'
                        : 'Similar shot',
                    groupId: group.groupId,
                  ),
            if (result != null && _activeTab == _PhotoQualityTab.blurry)
              for (final photo in result.blurryPhotos)
                photo.toCleanableItem(
                  reason:
                      'Low sharpness (${photo.sharpnessScore.toStringAsFixed(1)})',
                ),
          ];

          final selectedItems = tabItems
              .where((e) => widget.cleaner.isSelected(e.path))
              .toList(growable: false);
          final selectedBytes = selectedItems.fold<int>(
            0,
            (s, e) => s + e.sizeBytes,
          );

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Similar & Blurry Photos',
                            style: _IosTypography.title(isDark),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              scanning
                                  ? widget.cleaner.photoScanPhase
                                  : result == null
                                      ? 'Scan photos locally on-device'
                                      : '${CleanerController.pluralize(similarCount, 'similar group')} · ${CleanerController.formatCount(blurryCount)} blurry · ${CleanerController.formatBytes(result.totalSimilarReclaimableBytes + result.totalBlurryBytes)} reclaimable',
                              maxLines: 1,
                              softWrap: false,
                              style: _IosTypography.secondary(isDark).copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!scanning && result != null) ...[
                      _IosCircleIconButton(
                        icon: CupertinoIcons.refresh,
                        isDark: isDark,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          widget.cleaner.scanPhotoQuality(forceRefresh: true);
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    _IosCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (scanning)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 38),
                    child: Column(
                      children: [
                        const CupertinoActivityIndicator(radius: 15),
                        const SizedBox(height: 12),
                        Text(
                          widget.cleaner.photoTotalCount > 0
                              ? '${widget.cleaner.photoAnalyzedCount} / ${widget.cleaner.photoTotalCount} photos'
                              : widget.cleaner.photoScanPhase,
                          style: _IosTypography.secondary(isDark).copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 14),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.cleaner.cancelPhotoQualityScan();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            decoration: ShapeDecoration(
                              color: c.inputFill,
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              'Cancel',
                              style: _IosTypography.button(
                                isDark,
                                color: c.secondaryText,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (result == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: _IosPrimarySquircleButton(
                      label: 'Analyze Photos Now',
                      height: 48,
                      isDark: isDark,
                      reduceTransparency: reduceTransparency,
                      insideSolidCard: true,
                      onTap: () => widget.cleaner.scanPhotoQuality(),
                    ),
                  )
                else ...[
                  GlassSegmentedControl(
                    useOwnLayer: !reduceTransparency,
                    quality: reduceTransparency ? GlassQuality.minimal : null,
                    backgroundColor: reduceTransparency
                        ? (isDark
                            ? const Color(0xFF1C1C1E)
                            : const Color(0xFFE5E5EA))
                        : null,
                    selectedTextStyle: _IosTypography.button(
                      isDark,
                      fontSize: 13,
                    ),
                    unselectedTextStyle: _IosTypography.button(
                      isDark,
                      fontSize: 13,
                      color: c.secondaryText,
                    ),
                    segments: [
                      GlassSegment(label: 'Similar ($similarCount)'),
                      GlassSegment(label: 'Blurry ($blurryCount)'),
                    ],
                    selectedIndex: _activeTab.index,
                    onSegmentSelected: (idx) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _activeTab = _PhotoQualityTab.values[idx];
                      });
                    },
                  ),
                  const SizedBox(height: 10),

                  if (_activeTab == _PhotoQualityTab.similar) ...[
                    if (result.similarGroups.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.cleaner.selectAllSimilarNonBest();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: ShapeDecoration(
                                    color: c.accentBlue.withValues(alpha: 0.14),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(
                                    'Keep Best, Select Rest',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _IosTypography.button(
                                      isDark,
                                      fontSize: 12.5,
                                      color: c.accentBlue,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (selectedItems.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.cleaner.deselectAll(tabItems);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    'Clear',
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
                        ),
                      ),
                    if (result.similarGroups.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 34),
                        child: Center(
                          child: Text(
                            'No similar burst photo clusters found (${result.totalAnalyzedCount} photos scanned).',
                            textAlign: TextAlign.center,
                            style: _IosTypography.secondary(isDark),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          itemCount: result.similarGroups.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, idx) {
                            final group = result.similarGroups[idx];
                            return RepaintBoundary(
                              child: _SimilarClusterCard(
                                group: group,
                                cleaner: widget.cleaner,
                                isDark: isDark,
                                onKeepBest: () {
                                  HapticFeedback.selectionClick();
                                  widget.cleaner.keepBestForCluster(group);
                                },
                                onTapPhoto: (photoIdx) =>
                                    _openClusterLightbox(group, photoIdx),
                              ),
                            );
                          },
                        ),
                      ),
                  ] else ...[
                    // Blurry sensitivity preset pills (instant in-memory filter)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final sens in BlurSensitivity.values)
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.cleaner.setBlurSensitivity(sens);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6,
                                ),
                                decoration: ShapeDecoration(
                                  color: widget.cleaner.blurSensitivity == sens
                                      ? c.accentBlue.withValues(alpha: 0.18)
                                      : c.inputFill,
                                  shape: const StadiumBorder(),
                                ),
                                child: Text(
                                  sens.label,
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 12.5,
                                    color: widget.cleaner.blurSensitivity == sens
                                        ? c.accentBlue
                                        : c.secondaryText,
                                  ),
                                ),
                              ),
                            ),
                          if (tabItems.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                if (selectedItems.length == tabItems.length) {
                                  widget.cleaner.deselectAll(tabItems);
                                } else {
                                  widget.cleaner.selectAll(tabItems);
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Text(
                                  selectedItems.length == tabItems.length
                                      ? 'Clear'
                                      : 'Select All',
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 12.5,
                                    color: c.accentBlue,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (result.blurryPhotos.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 34),
                        child: Center(
                          child: Text(
                            'No blurry camera photos detected at ${widget.cleaner.blurSensitivity.label} sensitivity.',
                            textAlign: TextAlign.center,
                            style: _IosTypography.secondary(isDark),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: CustomScrollView(
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          slivers: [
                            _UnifiedMediaGridSliver(
                              items: tabItems,
                              cleaner: widget.cleaner,
                              isDark: isDark,
                              isSelected: (path) =>
                                  widget.cleaner.isSelected(path),
                              onToggleSelect: (item) =>
                                  widget.cleaner.toggleItemSelection(item.path),
                              onOpenPreview: (idx) =>
                                  _openBlurryLightbox(tabItems, idx),
                            ),
                          ],
                        ),
                      ),
                  ],

                  const SizedBox(height: 12),
                  _IosPrimarySquircleButton(
                    label: selectedItems.isEmpty
                        ? 'Select Photos to Delete'
                        : 'Delete Selected (${selectedItems.length} · ${CleanerController.formatBytes(selectedBytes)})',
                    icon: CupertinoIcons.trash_fill,
                    height: 50,
                    isDark: isDark,
                    reduceTransparency: reduceTransparency,
                    enabled: selectedItems.isNotEmpty &&
                        !widget.cleaner.isDeleting,
                    backgroundColor: c.destructiveRed,
                    insideSolidCard: true,
                    onTap: () => _confirmAndDelete(selectedItems),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SimilarClusterCard extends StatelessWidget {
  const _SimilarClusterCard({
    required this.group,
    required this.cleaner,
    required this.isDark,
    required this.onKeepBest,
    required this.onTapPhoto,
  });

  final SimilarPhotoGroup group;
  final CleanerController cleaner;
  final bool isDark;
  final VoidCallback onKeepBest;
  final void Function(int index) onTapPhoto;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: ShapeDecoration(
        color: c.inputFill,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Cluster · ${group.photos.length} photos · Save ${CleanerController.formatBytes(group.reclaimableBytes)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _IosTypography.body(isDark).copyWith(
                    fontSize: 13,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onKeepBest,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: ShapeDecoration(
                    color: c.accentBlue.withValues(alpha: 0.14),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'Keep Best',
                    style: _IosTypography.button(
                      isDark,
                      fontSize: 12,
                      color: c.accentBlue,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 0.85,
            ),
            itemCount: group.photos.length,
            itemBuilder: (_, idx) {
              final photo = group.photos[idx];
              final isBest = photo.path == group.bestShot.path;
              final selected = cleaner.isSelected(photo.path);
              return _SimilarClusterTile(
                photo: photo,
                isBest: isBest,
                selected: selected,
                isDark: isDark,
                onTap: () => onTapPhoto(idx),
                onToggleSelect: () {
                  HapticFeedback.selectionClick();
                  cleaner.toggleItemSelection(photo.path);
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SimilarClusterTile extends StatelessWidget {
  const _SimilarClusterTile({
    required this.photo,
    required this.isBest,
    required this.selected,
    required this.isDark,
    required this.onTap,
    required this.onToggleSelect,
  });

  final PhotoFingerprint photo;
  final bool isBest;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onToggleSelect;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: c.cardSurface,
              child: Image.file(
                File(photo.path),
                cacheWidth: 320,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.low,
                errorBuilder: (_, _, _) => Center(
                  child: Icon(
                    CupertinoIcons.photo,
                    size: 24,
                    color: c.iconMuted,
                  ),
                ),
              ),
            ),
            if (selected)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: c.accentBlue, width: 2.5),
                    borderRadius: BorderRadius.circular(12),
                    color: c.accentBlue.withValues(alpha: 0.14),
                  ),
                ),
              ),
            Positioned(
              top: 0,
              right: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onToggleSelect,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? c.accentBlue
                            : Colors.black.withValues(alpha: 0.38),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.90),
                          width: 1.5,
                        ),
                      ),
                      child: selected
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
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isBest
                      ? const Color(0xCC1E8E3E)
                      : Colors.black.withValues(alpha: 0.58),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isBest
                      ? '★ Best'
                      : CleanerController.formatBytes(photo.sizeBytes),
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
          ],
        ),
      ),
    );
  }
}
