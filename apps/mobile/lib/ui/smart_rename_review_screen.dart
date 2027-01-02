part of 'ordo_mobile_app.dart';

class _SmartRenameReviewScreen extends StatefulWidget {
  const _SmartRenameReviewScreen({
    required this.controller,
    required this.directoryTitle,
    required this.directoryPath,
  });

  final MobileController controller;
  final String directoryTitle;
  final String directoryPath;

  @override
  State<_SmartRenameReviewScreen> createState() =>
      _SmartRenameReviewScreenState();
}

class _SmartRenameReviewScreenState extends State<_SmartRenameReviewScreen> {
  final Set<String> _expandedNames = {};
  final Set<String> _expandedReasons = {};

  void _openEditDialog(BuildContext context, SmartRenameSuggestion item) {
    final sr = widget.controller.smartRename;
    final currentFull = sr.effectiveTargetFileName(item);
    final ext = item.extension;
    final currentBase = ext.isNotEmpty &&
            currentFull.toLowerCase().endsWith(ext.toLowerCase())
        ? currentFull.substring(0, currentFull.length - ext.length)
        : currentFull;
    final textCtrl = TextEditingController(text: currentBase);
    final isDark = widget.controller.isDarkMode;
    final c = _IosColors(
      isDark,
      reduceTransparency: widget.controller.reduceTransparency,
    );

    GlassDialog.show<void>(
      context: context,
      quality: widget.controller.reduceTransparency ? GlassQuality.minimal : null,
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
    final sr = widget.controller.smartRename;
    final count = sr.selectedReviewCount;
    if (count == 0 || sr.isExecuting) return;

    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

    final confirmed = await GlassDialog.show<bool>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Rename $count ${count == 1 ? 'File' : 'Files'}?',
      message:
          'Files stay in ${widget.directoryTitle} with their original extensions. You can undo this batch anytime from Activity History.',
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
      appController: widget.controller,
      activeTitle: 'Renaming...',
      initialTotal: count,
      accentColor: c.accentBlue,
      task: (hud) => sr.executeSelectedBatch(
        targetDirectory: widget.directoryPath,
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
            showRenameHistorySheet(
              context: context,
              controller: widget.controller,
            );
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
    final ctrl = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([ctrl, ctrl.smartRename]),
      builder: (context, _) {
        final isDark = ctrl.isDarkMode;
        final reduceTransparency = ctrl.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final sr = ctrl.smartRename;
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
                                  widget.directoryTitle,
                                  overflow: TextOverflow.ellipsis,
                                  style: _IosTypography.secondary(isDark),
                                ),
                              ],
                            ),
                          ),
                          if (items.any((e) => e.isSupported))
                            GestureDetector(
                              onTap: () => openSmartRenamePreviewSession(
                                context: context,
                                controller: ctrl,
                                items: items
                                    .where((e) => e.isSupported)
                                    .toList(growable: false),
                                initialIndex: 0,
                                oneByOneMode: true,
                                onRequestCommitBatch: () =>
                                    _executeBatch(context),
                              ),
                              child: _MutedPill(
                                label: 'Review 1-by-1',
                                bgColor: c.aiBg,
                                fgColor: c.aiFg,
                              ),
                            ),
                          _IosCircleIconButton(
                            icon: CupertinoIcons.slider_horizontal_3,
                            isDark: isDark,
                            onPressed: () => openRenamePreferencesScreen(
                              context: context,
                              controller: ctrl,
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
                                  'Analyzing ${sr.analysisDone} of ${sr.analysisTotal} files on-device...',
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
                            selectedTextStyle: _IosTypography.button(
                              isDark,
                              fontSize: 11,
                            ),
                            unselectedTextStyle: _IosTypography.button(
                              isDark,
                              fontSize: 11,
                              color: c.secondaryText,
                            ),
                            segments: const [
                              GlassSegment(label: 'All'),
                              GlassSegment(label: 'Recommended'),
                              GlassSegment(label: 'Needs Review'),
                              GlassSegment(label: 'Unsure'),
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
                                    'Deselect All',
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
                                bottomPad + 100,
                              ),
                              itemCount: items.length,
                              itemBuilder: (ctx, i) {
                                final item = items[i];
                                final isFirst = i == 0;
                                final isLast = i == items.length - 1;
                                final checked = sr.reviewSelectedPaths
                                    .contains(item.sourcePath);
                                final targetName =
                                    sr.effectiveTargetFileName(item);
                                final nameExpanded =
                                    _expandedNames.contains(item.sourcePath);
                                final reasonExpanded =
                                    _expandedReasons.contains(item.sourcePath);
                                final ext = item.extension;
                                final baseText = ext.isNotEmpty &&
                                        targetName
                                            .toLowerCase()
                                            .endsWith(ext.toLowerCase())
                                    ? targetName.substring(
                                        0,
                                        targetName.length - ext.length,
                                      )
                                    : targetName;

                                final (confBg, confFg) =
                                    switch (item.confidenceLevel) {
                                  ConfidenceLevel.high =>
                                    (c.activeBg, c.activeFg),
                                  ConfidenceLevel.medium =>
                                    (c.warningBg, c.warningFg),
                                  ConfidenceLevel.low => (c.skipBg, c.skipFg),
                                };

                                void openPreview() {
                                  openSmartRenamePreviewSession(
                                    context: context,
                                    controller: ctrl,
                                    items: items,
                                    initialIndex: i,
                                    oneByOneMode: false,
                                    onRequestCommitBatch: () =>
                                        _executeBatch(context),
                                  );
                                }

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
                                          width: 0.75,
                                        ),
                                        right: BorderSide(
                                          color: c.cardBorder,
                                          width: 0.75,
                                        ),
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
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: [
                                                  GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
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
                                                      width: 48,
                                                      height: 48,
                                                      child: Center(
                                                        child: AnimatedContainer(
                                                          duration:
                                                              const Duration(
                                                            milliseconds: 140,
                                                          ),
                                                          width: 22,
                                                          height: 22,
                                                          decoration:
                                                              BoxDecoration(
                                                            shape:
                                                                BoxShape.circle,
                                                            color: !item
                                                                    .isSupported
                                                                ? c.skipBg
                                                                : (checked
                                                                    ? c.accentBlue
                                                                    : Colors
                                                                        .transparent),
                                                            border: Border.all(
                                                              color: !item
                                                                      .isSupported
                                                                  ? c.cardBorder
                                                                  : (checked
                                                                      ? c.accentBlue
                                                                      : c.iconMuted),
                                                              width: 1.5,
                                                            ),
                                                          ),
                                                          child: checked &&
                                                                  item
                                                                      .isSupported
                                                              ? const Icon(
                                                                  CupertinoIcons
                                                                      .check_mark,
                                                                  size: 12,
                                                                  color: Colors
                                                                      .white,
                                                                )
                                                              : null,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onTap: openPreview,
                                                    child: _FileEntryThumb(
                                                      entry: FileManagerEntry(
                                                        path: item.sourcePath,
                                                        name: item
                                                            .originalFileName,
                                                        isDirectory: false,
                                                        extension: item.extension
                                                            .replaceFirst('.', ''),
                                                        sizeBytes:
                                                            item.fileSizeBytes,
                                                        modifiedAt:
                                                            item.modifiedAt,
                                                      ),
                                                      cleaner: ctrl.cleaner,
                                                      isDark: isDark,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: GestureDetector(
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onTap: openPreview,
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          // Suggested filename preserving extension visually
                                                          Row(
                                                            children: [
                                                              Flexible(
                                                                child: Text(
                                                                  baseText,
                                                                  maxLines:
                                                                      nameExpanded
                                                                          ? 3
                                                                          : 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: _IosTypography
                                                                      .body(
                                                                          isDark),
                                                                ),
                                                              ),
                                                              if (ext
                                                                  .isNotEmpty)
                                                                Text(
                                                                  ext,
                                                                  style: _IosTypography
                                                                      .body(
                                                                          isDark),
                                                                ),
                                                            ],
                                                          ),
                                                          const SizedBox(
                                                            height: 2,
                                                          ),
                                                          Text(
                                                            '${item.originalFileName} · ${CleanerController.formatBytes(item.fileSizeBytes)}',
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: _IosTypography
                                                                .secondary(
                                                                    isDark),
                                                          ),
                                                          const SizedBox(
                                                            height: 6,
                                                          ),
                                                          Wrap(
                                                            spacing: 6,
                                                            runSpacing: 4,
                                                            crossAxisAlignment:
                                                                WrapCrossAlignment
                                                                    .center,
                                                            children: [
                                                              _MutedPill(
                                                                label: item
                                                                    .confidenceLevel
                                                                    .label,
                                                                bgColor: confBg,
                                                                fgColor: confFg,
                                                              ),
                                                              GestureDetector(
                                                                onTap: () =>
                                                                    setState(() {
                                                                  if (reasonExpanded) {
                                                                    _expandedReasons
                                                                        .remove(
                                                                            item.sourcePath);
                                                                  } else {
                                                                    _expandedReasons
                                                                        .add(
                                                                            item.sourcePath);
                                                                  }
                                                                }),
                                                                child: Text(
                                                                  reasonExpanded
                                                                      ? 'Hide reason'
                                                                      : 'Why this name?',
                                                                  style: _IosTypography
                                                                      .secondary(
                                                                          isDark)
                                                                      .copyWith(
                                                                    color: c
                                                                        .accentBlue,
                                                                    fontSize:
                                                                        11.5,
                                                                  ),
                                                                ),
                                                              ),
                                                              if (baseText
                                                                      .length >
                                                                  26)
                                                                GestureDetector(
                                                                  onTap: () =>
                                                                      setState(
                                                                          () {
                                                                    if (nameExpanded) {
                                                                      _expandedNames
                                                                          .remove(
                                                                              item.sourcePath);
                                                                    } else {
                                                                      _expandedNames
                                                                          .add(
                                                                              item.sourcePath);
                                                                    }
                                                                  }),
                                                                  child: Text(
                                                                    nameExpanded
                                                                        ? 'Less'
                                                                        : 'Expand',
                                                                    style: _IosTypography
                                                                        .secondary(
                                                                            isDark)
                                                                        .copyWith(
                                                                      fontSize:
                                                                          11.5,
                                                                    ),
                                                                  ),
                                                                ),
                                                            ],
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  _IosCircleIconButton(
                                                    icon: CupertinoIcons.eye,
                                                    isDark: isDark,
                                                    onPressed: openPreview,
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
                                              if (reasonExpanded) ...[
                                                const SizedBox(height: 8),
                                                Padding(
                                                  padding: const EdgeInsets.only(
                                                    left: 58,
                                                    right: 8,
                                                  ),
                                                  child: Text(
                                                    item.confidenceReason,
                                                    style: _IosTypography
                                                        .secondary(isDark),
                                                  ),
                                                ),
                                              ],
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
            Positioned(
              left: 16,
              right: 16,
              bottom: bottomPad + 16,
              child: GlassButton.custom(
                enabled: selectedCount > 0 && !sr.isExecuting,
                onTap: () => _executeBatch(context),
                useOwnLayer: !reduceTransparency,
                surfaceStyle: c.floatingSurfaceStyle,
                style: GlassButtonStyle.prominent,
                tintColor: c.accentBlue,
                color: selectedCount == 0
                    ? c.inputFill
                    : (reduceTransparency ? c.accentBlue : null),
                size: GlassButtonSize.large,
                shape: const LiquidRoundedSuperellipse(borderRadius: 1000),
                child: Text(
                  selectedCount == 0
                      ? 'Select Files to Rename'
                      : 'Rename $selectedCount ${selectedCount == 1 ? 'File' : 'Files'}',
                  style: _IosTypography.button(
                    isDark,
                    color: selectedCount == 0 ? c.secondaryText : Colors.white,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
