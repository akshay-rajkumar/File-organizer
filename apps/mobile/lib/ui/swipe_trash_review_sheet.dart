part of 'ordo_mobile_app.dart';

Future<Set<String>?> showSwipeTrashReviewSheet({
  required BuildContext context,
  required MobileController controller,
  required CleanerController cleaner,
  required SwipeSessionController session,
}) {
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;

  return GlassModalSheet.show<Set<String>?>(
    context: context,
    detents: const {GlassSheetDetent.fitted},
    surfaceStyle: GlassSurfaceStyle.solid,
    expandedColor: const Color(0xFFF6F6F9),
    expandedDarkColor: const Color(0xFF1C1C1E),
    quality: reduceTransparency ? GlassQuality.minimal : null,
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: DefaultTextStyle(
        style: _IosTypography.base(isDark),
        child: _SwipeTrashReviewSheetBody(
          controller: controller,
          cleaner: cleaner,
          session: session,
        ),
      ),
    ),
  );
}

class _SwipeTrashReviewSheetBody extends StatefulWidget {
  const _SwipeTrashReviewSheetBody({
    required this.controller,
    required this.cleaner,
    required this.session,
  });

  final MobileController controller;
  final CleanerController cleaner;
  final SwipeSessionController session;

  @override
  State<_SwipeTrashReviewSheetBody> createState() =>
      _SwipeTrashReviewSheetBodyState();
}

class _SwipeTrashReviewSheetBodyState
    extends State<_SwipeTrashReviewSheetBody> {
  late final Set<String> _checkedPaths = {
    for (final item in widget.session.trashQueue) item.path,
  };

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
          'Permanently delete ${CleanerController.pluralize(selectedItems.length, 'photo')} (${CleanerController.formatBytes(totalBytes)}) from storage? Permanent deletion cannot be undone.',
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
                    subtitle: 'Could not delete queued photos',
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
            final deletedSet = report.deletedPaths.toSet();
            if (deletedSet.isNotEmpty) {
              widget.session.markDeleted(deletedSet);
              Navigator.of(context).pop(deletedSet);
            }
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
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
    final queuedCleanables = widget.session.trashQueue
        .map((e) => e.toCleanableItem())
        .toList(growable: false);
    final selectedItems = queuedCleanables
        .where((e) => _checkedPaths.contains(e.path))
        .toList(growable: false);
    final selectedBytes =
        selectedItems.fold<int>(0, (sum, e) => sum + e.sizeBytes);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Review Trash Queue',
                        style: _IosTypography.title(isDark),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${queuedCleanables.length} queued · Tap check circle to restore',
                        style: _IosTypography.secondary(isDark).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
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

            if (queuedCleanables.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 38),
                child: Center(
                  child: Text(
                    'No photos queued for deletion yet.',
                    style: _IosTypography.secondary(isDark),
                  ),
                ),
              )
            else ...[
              Flexible(
                child: CustomScrollView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  slivers: [
                    _UnifiedMediaGridSliver(
                      items: queuedCleanables,
                      cleaner: widget.cleaner,
                      isDark: isDark,
                      isSelected: (path) => _checkedPaths.contains(path),
                      onToggleSelect: (item) {
                        HapticFeedback.selectionClick();
                        setState(() {
                          if (_checkedPaths.contains(item.path)) {
                            _checkedPaths.remove(item.path);
                            widget.session.restoreFromTrash(item.path);
                          } else {
                            _checkedPaths.add(item.path);
                          }
                        });
                      },
                      onOpenPreview: (idx) {
                        showUnifiedMediaPreviewLightbox(
                          context: context,
                          controller: widget.controller,
                          cleaner: widget.cleaner,
                          items: queuedCleanables,
                          initialIndex: idx,
                          isSelectedOverride: (path) =>
                              _checkedPaths.contains(path),
                          onToggleSelectOverride: (item) {
                            setState(() {
                              if (_checkedPaths.contains(item.path)) {
                                _checkedPaths.remove(item.path);
                              } else {
                                _checkedPaths.add(item.path);
                              }
                            });
                          },
                          onItemDeleted: (deletedItem) {
                            if (!mounted) return;
                            setState(() {
                              _checkedPaths.remove(deletedItem.path);
                              widget.session.markDeleted({deletedItem.path});
                            });
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _IosPrimarySquircleButton(
                label: selectedItems.isEmpty
                    ? 'Select Photos to Delete'
                    : 'Delete Selected (${selectedItems.length} · ${CleanerController.formatBytes(selectedBytes)})',
                icon: CupertinoIcons.trash_fill,
                height: 50,
                isDark: isDark,
                reduceTransparency: reduceTransparency,
                enabled: selectedItems.isNotEmpty && !widget.cleaner.isDeleting,
                backgroundColor: c.destructiveRed,
                insideSolidCard: true,
                onTap: () => _confirmAndDelete(selectedItems),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
