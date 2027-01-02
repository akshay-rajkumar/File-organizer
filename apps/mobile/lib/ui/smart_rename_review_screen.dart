part of 'ordo_mobile_app.dart';

class _SmartRenameReviewScreen extends StatelessWidget {
  const _SmartRenameReviewScreen({
    required this.controller,
    required this.directoryTitle,
    required this.directoryPath,
  });

  final MobileController controller;
  final String directoryTitle;
  final String directoryPath;

  void _openEditDialog(BuildContext context, SmartRenameSuggestion item) {
    final sr = controller.smartRename;
    final currentFull = sr.effectiveTargetFileName(item);
    final ext = item.extension;
    final currentBase = ext.isNotEmpty &&
            currentFull.toLowerCase().endsWith(ext.toLowerCase())
        ? currentFull.substring(0, currentFull.length - ext.length)
        : currentFull;
    final textCtrl = TextEditingController(text: currentBase);
    final isDark = controller.isDarkMode;
    final c = _IosColors(isDark, reduceTransparency: controller.reduceTransparency);

    GlassDialog.show<void>(
      context: context,
      quality: controller.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Edit Filename',
      content: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Extension $ext stays protected automatically.',
              style: _IosTypography.secondary(isDark),
            ),
            const SizedBox(height: 10),
            GlassTextField(
              controller: textCtrl,
              placeholder: 'New base filename',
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
          label: 'Save',
          isPrimary: true,
          tintColor: c.accentBlue,
          onPressed: () {
            final trimmed = textCtrl.text.trim();
            if (trimmed.isNotEmpty) {
              sr.setEditedFileName(item, trimmed);
            }
            Navigator.of(context).pop();
          },
        ),
      ],
    ).whenComplete(textCtrl.dispose);
  }

  Future<void> _executeBatch(BuildContext context) async {
    final sr = controller.smartRename;
    final count = sr.selectedReviewCount;
    if (count == 0 || sr.isExecuting) return;

    final isDark = controller.isDarkMode;
    final reduceTransparency = controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

    final confirmed = await GlassDialog.show<bool>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Rename $count ${count == 1 ? 'File' : 'Files'}?',
      message:
          'Files will stay in $directoryTitle with their original extensions. You can undo this batch anytime from Rename History.',
      actions: [
        GlassDialogAction(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        GlassDialogAction(
          label: 'Rename',
          isPrimary: true,
          tintColor: c.accentBlue,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
    if (confirmed != true || !context.mounted) return;

    final batch = await showIosOperationHud<RenameBatchRecord?>(
      context: context,
      appController: controller,
      activeTitle: 'Renaming...',
      initialTotal: count,
      accentColor: c.accentBlue,
      task: (hud) => sr.executeSelectedBatch(
        targetDirectory: directoryPath,
        onProgress: (done, total, current) => hud.updateProgress(
          done,
          total,
          title: current.isEmpty ? null : 'Renaming $current...',
        ),
      ),
      onResult: (result, hud) {
        if (result == null) {
          hud.markPartialError(
            title: 'Nothing Renamed',
            subtitle: sr.lastError ?? 'No files selected',
          );
        } else if (result.failedCount == 0) {
          hud.markCompleted(
            title: 'Renamed',
            subtitle:
                'Renamed ${CleanerController.pluralize(result.completedCount, 'file')}',
          );
        } else {
          hud.markPartialError(
            title: 'Completed with Notes',
            subtitle:
                '${result.completedCount} renamed · ${result.failedCount} skipped',
          );
        }
      },
    );

    if (batch == null || !context.mounted) return;

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Smart Rename Complete',
      message:
          '${batch.completedCount} ${batch.completedCount == 1 ? 'file' : 'files'} renamed'
          '${batch.failedCount > 0 ? ', ${batch.failedCount} failed or skipped.' : '.'}',
      actions: [
        if (batch.completedCount > 0)
          GlassDialogAction(
            label: 'Undo Batch',
            isDestructive: true,
            onPressed: () async {
              Navigator.of(context).pop();
              final res = await sr.undoBatch(batch.batchId);
              if (context.mounted) {
                GlassToast.show(
                  context,
                  message:
                      'Restored ${CleanerController.pluralize(res.restoredCount, 'file')}',
                  type: GlassToastType.info,
                );
              }
            },
          ),
        GlassDialogAction(
          label: 'History',
          onPressed: () {
            Navigator.of(context).pop();
            showRenameHistorySheet(context: context, controller: controller);
          },
        ),
        GlassDialogAction(
          label: 'Done',
          isPrimary: true,
          tintColor: c.accentBlue,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.smartRename]),
      builder: (context, _) {
        final isDark = controller.isDarkMode;
        final reduceTransparency = controller.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final sr = controller.smartRename;
        final items = sr.filteredReviewSuggestions;
        final selectedCount = sr.selectedReviewCount;
        final bottomPad = MediaQuery.paddingOf(context).bottom;
        final segIdx = switch (sr.confidenceFilter) {
          ConfidenceLevel.high => 1,
          ConfidenceLevel.medium => 2,
          ConfidenceLevel.low => 3,
          null => 0,
        };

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
                            onTap: () {
                              sr.cancelBatchAnalysis();
                              Navigator.of(context).maybePop();
                            },
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Smart Rename',
                                  style: _IosTypography.title(isDark),
                                ),
                                Text(
                                  directoryTitle,
                                  overflow: TextOverflow.ellipsis,
                                  style: _IosTypography.secondary(isDark),
                                ),
                              ],
                            ),
                          ),
                          _IosCircleIconButton(
                            icon: CupertinoIcons.clock,
                            isDark: isDark,
                            onPressed: () => showRenameHistorySheet(
                              context: context,
                              controller: controller,
                            ),
                          ),
                          _IosCircleIconButton(
                            icon: CupertinoIcons.slider_horizontal_3,
                            isDark: isDark,
                            onPressed: () => openRenamePreferencesScreen(
                              context: context,
                              controller: controller,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (sr.isAnalyzingBatch)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: _IosGroupedCard(
                          isDark: isDark,
                          reduceTransparency: reduceTransparency,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const CupertinoActivityIndicator(),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Analyzing ${sr.analysisDone} of ${sr.analysisTotal} files offline...',
                                  style: _IosTypography.secondary(isDark),
                                ),
                              ),
                              GestureDetector(
                                onTap: sr.cancelBatchAnalysis,
                                child: Text(
                                  'Stop',
                                  style: _IosTypography.button(
                                    isDark,
                                    fontSize: 13,
                                    color: c.destructiveRed,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Column(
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
                            selectedTextStyle: _IosTypography.button(isDark),
                            unselectedTextStyle: _IosTypography.button(
                              isDark,
                              color: c.secondaryText,
                            ),
                            segments: const [
                              GlassSegment(label: 'All'),
                              GlassSegment(label: 'High'),
                              GlassSegment(label: 'Medium'),
                              GlassSegment(label: 'Low'),
                            ],
                            selectedIndex: segIdx,
                            onSegmentSelected: (idx) {
                              HapticFeedback.selectionClick();
                              final filter = switch (idx) {
                                1 => ConfidenceLevel.high,
                                2 => ConfidenceLevel.medium,
                                3 => ConfidenceLevel.low,
                                _ => null,
                              };
                              sr.setConfidenceFilter(filter);
                            },
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'SUGGESTIONS (${items.length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _IosTypography.microLabel(isDark),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () => sr.selectAllEligible(
                                  includeLowConfidence: true,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    'Select All',
                                    style: _IosTypography.secondary(isDark)
                                        .copyWith(color: c.accentBlue),
                                  ),
                                ),
                              ),
                              Text('·', style: _IosTypography.secondary(isDark)),
                              GestureDetector(
                                onTap: sr.deselectAllReview,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    'None',
                                    style: _IosTypography.secondary(isDark),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: items.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  sr.isAnalyzingBatch
                                      ? 'Preparing smart rename suggestions...'
                                      : 'No files to review in this filter.',
                                  style: _IosTypography.secondary(isDark),
                                ),
                              ),
                            )
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                selectedCount > 0 ? bottomPad + 98 : bottomPad + 24,
                              ),
                              itemCount: items.length,
                              itemBuilder: (ctx, i) {
                                final item = items[i];
                                final isFirst = i == 0;
                                final isLast = i == items.length - 1;
                                final checked =
                                    sr.reviewSelectedPaths.contains(item.sourcePath);
                                final targetName = sr.effectiveTargetFileName(item);
                                final (confBg, confFg) =
                                    switch (item.confidenceLevel) {
                                  ConfidenceLevel.high =>
                                    (c.activeBg, c.activeFg),
                                  ConfidenceLevel.medium =>
                                    (c.warningBg, c.warningFg),
                                  ConfidenceLevel.low => (c.skipBg, c.skipFg),
                                };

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
                                            color: c.cardBorder, width: 0.75),
                                        right: BorderSide(
                                            color: c.cardBorder, width: 0.75),
                                        top: isFirst
                                            ? BorderSide(
                                                color: c.cardBorder,
                                                width: 0.75,
                                              )
                                            : BorderSide.none,
                                        bottom: isLast
                                            ? BorderSide(
                                                color: c.cardBorder,
                                                width: 0.75,
                                              )
                                            : BorderSide.none,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 10,
                                          ),
                                          child: Row(
                                            children: [
                                              GestureDetector(
                                                behavior: HitTestBehavior.opaque,
                                                onTap: !item.isSupported
                                                    ? null
                                                    : () {
                                                        HapticFeedback
                                                            .selectionClick();
                                                        sr.toggleReviewSelection(
                                                          item.sourcePath,
                                                          !checked,
                                                        );
                                                      },
                                                child: SizedBox(
                                                  width: 44,
                                                  height: 44,
                                                  child: Center(
                                                    child: AnimatedContainer(
                                                      duration: const Duration(
                                                          milliseconds: 140),
                                                      width: 22,
                                                      height: 22,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        color: !item.isSupported
                                                            ? c.skipBg
                                                            : (checked
                                                                ? c.accentBlue
                                                                : Colors
                                                                    .transparent),
                                                        border: Border.all(
                                                          color: !item.isSupported
                                                              ? c.cardBorder
                                                              : (checked
                                                                  ? c.accentBlue
                                                                  : c.iconMuted),
                                                          width: 1.5,
                                                        ),
                                                      ),
                                                      child: checked &&
                                                              item.isSupported
                                                          ? const Icon(
                                                              CupertinoIcons
                                                                  .check_mark,
                                                              size: 12,
                                                              color:
                                                                  Colors.white,
                                                            )
                                                          : null,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: GestureDetector(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onTap: !item.isSupported
                                                      ? null
                                                      : () => _openEditDialog(
                                                            context,
                                                            item,
                                                          ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        targetName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: _IosTypography
                                                            .body(isDark),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        'from ${item.originalFileName}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style:
                                                            _IosTypography.mono(
                                                          isDark,
                                                          fontSize: 11.5,
                                                          color:
                                                              c.secondaryText,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        item.confidenceReason,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: _IosTypography
                                                            .secondary(isDark),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Wrap(
                                                        spacing: 6,
                                                        children: [
                                                          _MutedPill(
                                                            label: item
                                                                .confidenceLevel
                                                                .label,
                                                            bgColor: confBg,
                                                            fgColor: confFg,
                                                          ),
                                                          _MutedPill(
                                                            label: item
                                                                .classification
                                                                .categoryLabel,
                                                            bgColor:
                                                                c.categoryBg,
                                                            fgColor:
                                                                c.categoryFg,
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              if (item.isSupported)
                                                _IosCircleIconButton(
                                                  icon: CupertinoIcons.pencil,
                                                  isDark: isDark,
                                                  onPressed: () =>
                                                      _openEditDialog(
                                                    context,
                                                    item,
                                                  ),
                                                ),
                                            ],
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
            if (selectedCount > 0)
              Positioned(
                left: 16,
                right: 16,
                bottom: bottomPad + 16,
                child: GlassButton.custom(
                  enabled: !sr.isExecuting,
                  onTap: () => _executeBatch(context),
                  useOwnLayer: !reduceTransparency,
                  surfaceStyle: c.floatingSurfaceStyle,
                  style: GlassButtonStyle.prominent,
                  tintColor: c.accentBlue,
                  color: reduceTransparency ? c.accentBlue : null,
                  size: GlassButtonSize.large,
                  shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
                  child: Text(
                    'Rename Selected ($selectedCount)',
                    style: _IosTypography.button(isDark, color: Colors.white),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
