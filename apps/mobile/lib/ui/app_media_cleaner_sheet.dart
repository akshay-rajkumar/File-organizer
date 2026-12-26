part of 'ordo_mobile_app.dart';

class _AppMediaCleanerSheet extends StatefulWidget {
  const _AppMediaCleanerSheet({
    required this.controller,
    required this.cleaner,
  });

  final MobileController controller;
  final CleanerController cleaner;

  @override
  State<_AppMediaCleanerSheet> createState() => _AppMediaCleanerSheetState();
}

class _AppMediaCleanerSheetState extends State<_AppMediaCleanerSheet> {
  MediaAppKind? _selectedAppKind;
  AppMediaBucketType? _selectedBucket;

  Future<void> _confirmAndDelete(
    List<CleanableItem> selectedItems,
  ) async {
    if (selectedItems.isEmpty || widget.cleaner.isDeleting) return;
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final totalBytes = selectedItems.fold<int>(0, (s, e) => s + e.sizeBytes);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Delete ${CleanerController.pluralize(selectedItems.length, 'Media Item')}?',
      message:
          'Permanently delete ${CleanerController.pluralize(selectedItems.length, 'file')} (${CleanerController.formatBytes(totalBytes)})? Deleted files cannot be undone.',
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
                    subtitle: 'Could not delete selected media items',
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
            final appsLeft = widget.cleaner.appMediaScan?.apps ?? const [];
            if (report.failedCount == 0 && appsLeft.isEmpty) {
              Navigator.of(context).pop();
            }
          },
        ),
      ],
    );
  }

  AppMediaGroup? _resolveActiveApp(AppMediaScanResult scan) {
    if (scan.apps.isEmpty) return null;
    if (_selectedAppKind != null) {
      final exact = scan.apps
          .where((a) => a.appKind == _selectedAppKind)
          .firstOrNull;
      if (exact != null) return exact;
    }
    return scan.apps.where((a) => a.appKind == MediaAppKind.whatsapp).firstOrNull ??
        scan.apps.first;
  }

  AppMediaBucketType? _resolveActiveBucket(AppMediaGroup app) {
    if (app.buckets.isEmpty) return null;
    if (_selectedBucket != null && app.buckets.containsKey(_selectedBucket)) {
      return _selectedBucket;
    }
    for (final bucket in AppMediaBucketType.values) {
      if (app.buckets.containsKey(bucket)) return bucket;
    }
    return app.buckets.keys.first;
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
          final result = widget.cleaner.scanResult;
          final appScan = widget.cleaner.appMediaScan;
          final activeApp = appScan != null ? _resolveActiveApp(appScan) : null;
          final activeBucket =
              activeApp != null ? _resolveActiveBucket(activeApp) : null;
          final bucketItems = (activeApp != null && activeBucket != null)
              ? (activeApp.buckets[activeBucket] ?? const <CleanableItem>[])
              : const <CleanableItem>[];

          final allScopeItems = appScan?.allItems ?? const <CleanableItem>[];
          final selectedItems = widget.cleaner.selectedItemsFrom(allScopeItems);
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
                            'WhatsApp & App Media',
                            style: _IosTypography.title(isDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            appScan == null
                                ? 'Run Scan Storage first'
                                : activeApp == null
                                    ? 'No app media found'
                                    : '${activeApp.displayName} · ${CleanerController.pluralize(activeApp.totalItemCount, 'file')} · ${CleanerController.formatBytes(activeApp.totalBytes)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.secondary(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (activeApp != null &&
                        activeApp.allItems.any(
                          (e) => AppMediaScanner.isImagePath(e.path),
                        ))
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            final sourceItems = bucketItems.any(
                                    (e) => AppMediaScanner.isImagePath(e.path))
                                ? bucketItems
                                : activeApp.allItems;
                            final swipeItems = sourceItems
                                .where(
                                  (e) => AppMediaScanner.isImagePath(e.path),
                                )
                                .map(
                                  (e) => SwipePhotoItem(
                                    path: e.path,
                                    name: e.name,
                                    sizeBytes: e.sizeBytes,
                                    modifiedAt: e.modifiedAt,
                                    albumName: activeApp.displayName,
                                  ),
                                )
                                .toList(growable: false);
                            launchSwipeCleanSession(
                              context: context,
                              controller: widget.controller,
                              cleaner: widget.cleaner,
                              title: activeApp.displayName,
                              items: swipeItems,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: ShapeDecoration(
                              color: c.accentBlue.withValues(alpha: 0.14),
                              shape: const StadiumBorder(),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.rectangle_stack,
                                  size: 13,
                                  color: c.accentBlue,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Swipe',
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 12,
                                    color: c.accentBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    _IosCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (result == null || appScan == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Column(
                      children: [
                        Text(
                          'No storage scan data yet.',
                          style: _IosTypography.secondary(isDark),
                        ),
                        const SizedBox(height: 14),
                        _IosPrimarySquircleButton(
                          label: 'Scan Storage Now',
                          height: 48,
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          insideSolidCard: true,
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.cleaner.startScan();
                          },
                        ),
                      ],
                    ),
                  )
                else if (appScan.apps.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 34),
                    child: Center(
                      child: Text(
                        'No WhatsApp, Telegram, Instagram, or Snapchat media folders found.',
                        textAlign: TextAlign.center,
                        style: _IosTypography.secondary(isDark),
                      ),
                    ),
                  )
                else ...[
                  // Top App Selector Strip (shown when 2+ apps have media)
                  if (appScan.apps.length > 1) ...[
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: appScan.apps.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final app = appScan.apps[idx];
                          final isActive = app.appKind == activeApp?.appKind;
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _selectedAppKind = app.appKind;
                                _selectedBucket = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 7,
                              ),
                              decoration: ShapeDecoration(
                                color: isActive
                                    ? c.accentBlue.withValues(alpha: 0.18)
                                    : c.inputFill,
                                shape: const StadiumBorder(),
                              ),
                              child: Center(
                                child: Text(
                                  '${app.displayName} (${CleanerController.formatCount(app.totalItemCount)})',
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 12.5,
                                    color:
                                        isActive ? c.accentBlue : c.primaryText,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // Bucket Filter Bar
                  if (activeApp != null) ...[
                    SizedBox(
                      height: 34,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: activeApp.buckets.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final bucketType = activeApp.buckets.keys.elementAt(
                            idx,
                          );
                          final isActive = bucketType == activeBucket;
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedBucket = bucketType);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: ShapeDecoration(
                                color: isActive ? c.accentBlue : c.inputFill,
                                shape: const StadiumBorder(),
                              ),
                              child: Center(
                                child: Text(
                                  '${bucketType.label} (${CleanerController.formatCount(activeApp.buckets[bucketType]!.length)})',
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 12,
                                    color: isActive
                                        ? Colors.white
                                        : c.secondaryText,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Body: Visual 3-column grid for Images/Videos; side-action list for Docs/Audio
                  Flexible(
                    child: activeBucket == null
                        ? const SizedBox.shrink()
                        : activeBucket.isVisual
                            ? CustomScrollView(
                                physics: const BouncingScrollPhysics(
                                  parent: AlwaysScrollableScrollPhysics(),
                                ),
                                slivers: [
                                  SliverToBoxAdapter(
                                    child: _ScreenshotSectionHeader(
                                      title: activeBucket.label,
                                      count: bucketItems.length,
                                      totalBytes: activeApp!
                                          .bucketBytes(activeBucket),
                                      allSelected: bucketItems.isNotEmpty &&
                                          bucketItems.every(
                                            (e) => widget.cleaner
                                                .isSelected(e.path),
                                          ),
                                      isDark: isDark,
                                      onToggleSection: () {
                                        HapticFeedback.selectionClick();
                                        if (bucketItems.every(
                                          (e) => widget.cleaner
                                              .isSelected(e.path),
                                        )) {
                                          widget.cleaner
                                              .deselectAll(bucketItems);
                                        } else {
                                          widget.cleaner.selectAll(bucketItems);
                                        }
                                      },
                                    ),
                                  ),
                                  _UnifiedMediaGridSliver(
                                    items: bucketItems,
                                    cleaner: widget.cleaner,
                                    isDark: isDark,
                                    isSelected: widget.cleaner.isSelected,
                                    onToggleSelect: (item) => widget.cleaner
                                        .toggleItemSelection(item.path),
                                    onOpenPreview: (idx) =>
                                        showUnifiedMediaPreviewLightbox(
                                      context: context,
                                      controller: widget.controller,
                                      cleaner: widget.cleaner,
                                      items: bucketItems,
                                      initialIndex: idx,
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _ScreenshotSectionHeader(
                                    title: activeBucket.label,
                                    count: bucketItems.length,
                                    totalBytes:
                                        activeApp!.bucketBytes(activeBucket),
                                    allSelected: bucketItems.isNotEmpty &&
                                        bucketItems.every(
                                          (e) =>
                                              widget.cleaner.isSelected(e.path),
                                        ),
                                    isDark: isDark,
                                    onToggleSection: () {
                                      HapticFeedback.selectionClick();
                                      if (bucketItems.every(
                                        (e) =>
                                            widget.cleaner.isSelected(e.path),
                                      )) {
                                        widget.cleaner.deselectAll(bucketItems);
                                      } else {
                                        widget.cleaner.selectAll(bucketItems);
                                      }
                                    },
                                  ),
                                  Expanded(
                                    child: SingleChildScrollView(
                                      physics: const BouncingScrollPhysics(
                                        parent: AlwaysScrollableScrollPhysics(),
                                      ),
                                      child: GlassGroupedSection(
                                        surfaceStyle: GlassSurfaceStyle.solid,
                                        color: c.cardSurface,
                                        margin: EdgeInsets.zero,
                                        children: [
                                          for (final item in bucketItems)
                                            _CleanSelectableFileRow(
                                              item: item,
                                              selected: widget.cleaner
                                                  .isSelected(item.path),
                                              isDark: isDark,
                                              cleaner: widget.cleaner,
                                              controller: widget.controller,
                                              reduceTransparency:
                                                  reduceTransparency,
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                widget.cleaner
                                                    .toggleItemSelection(
                                                  item.path,
                                                );
                                              },
                                              onOpenWith: () =>
                                                  triggerOpenFileWith(
                                                context: context,
                                                cleaner: widget.cleaner,
                                                path: item.path,
                                              ),
                                              onDetails: () =>
                                                  _showFileDetailsSheet(
                                                context: context,
                                                controller: widget.controller,
                                                operation: MoveOperation(
                                                  sourcePath: item.path,
                                                  destinationPath: item.path,
                                                  category: activeBucket.label,
                                                  action: OperationAction.skip,
                                                  reason: item.reason,
                                                  usedAi: false,
                                                ),
                                                targetDirectory:
                                                    p.dirname(item.path),
                                                onDeleted: () => unawaited(
                                                  widget.cleaner
                                                      .recordExternalDeletedPaths(
                                                    {item.path},
                                                  ),
                                                ),
                                              ),
                                              onDelete: () =>
                                                  confirmAndDeleteSingleCleanableItem(
                                                context: context,
                                                controller: widget.controller,
                                                cleaner: widget.cleaner,
                                                item: item,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                  ),

                  const SizedBox(height: 12),
                  _IosPrimarySquircleButton(
                    label: selectedItems.isEmpty
                        ? 'Select Media to Delete'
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
