part of 'ordo_mobile_app.dart';

enum _CompressorPickerTab { videos, photos }

Future<CompressionBatchReport?> showCompressionOptionsSheet({
  required BuildContext context,
  required MobileController controller,
  required CleanerController cleaner,
  required List<CleanableItem> items,
  VoidCallback? onCompressed,
}) async {
  if (items.isEmpty) return null;
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;

  return GlassModalSheet.show<CompressionBatchReport?>(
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
        child: _CompressionOptionsBody(
          controller: controller,
          cleaner: cleaner,
          items: items,
          onCompressed: onCompressed,
        ),
      ),
    ),
  );
}

class _MediaCompressorSheet extends StatefulWidget {
  const _MediaCompressorSheet({
    required this.controller,
    required this.cleaner,
  });

  final MobileController controller;
  final CleanerController cleaner;

  @override
  State<_MediaCompressorSheet> createState() => _MediaCompressorSheetState();
}

class _MediaCompressorSheetState extends State<_MediaCompressorSheet> {
  _CompressorPickerTab _activeTab = _CompressorPickerTab.videos;
  final Set<String> _selectedPaths = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(widget.cleaner.loadCompressibleMediaCandidates());
    });
  }

  void _openPreview(List<CleanableItem> pool, int initialIndex) {
    HapticFeedback.selectionClick();
    showUnifiedMediaPreviewLightbox(
      context: context,
      controller: widget.controller,
      cleaner: widget.cleaner,
      items: pool,
      initialIndex: initialIndex,
      isSelectedOverride: (path) => _selectedPaths.contains(path),
      onToggleSelectOverride: (item) {
        setState(() {
          if (_selectedPaths.contains(item.path)) {
            _selectedPaths.remove(item.path);
          } else {
            _selectedPaths.add(item.path);
          }
        });
      },
      onItemDeleted: (deleted) {
        if (!mounted) return;
        setState(() => _selectedPaths.remove(deleted.path));
      },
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
          final loading = widget.cleaner.isLoadingCompressible;
          final videos = widget.cleaner.compressibleVideos;
          final photos = widget.cleaner.compressiblePhotos;
          final activeList =
              _activeTab == _CompressorPickerTab.videos ? videos : photos;
          final selectedItems = activeList
              .where((e) => _selectedPaths.contains(e.path))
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
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Compress Media',
                            style: _IosTypography.title(isDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            loading
                                ? 'Finding heavy videos & photos...'
                                : '${CleanerController.pluralize(videos.length, 'heavy video')} · ${CleanerController.pluralize(photos.length, 'heavy photo')}',
                            style: _IosTypography.secondary(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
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
                    GlassSegment(label: 'Heavy Videos (${videos.length})'),
                    GlassSegment(label: 'Heavy Photos (${photos.length})'),
                  ],
                  selectedIndex: _activeTab.index,
                  onSegmentSelected: (idx) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _activeTab = _CompressorPickerTab.values[idx];
                    });
                  },
                ),
                const SizedBox(height: 10),

                if (loading && videos.isEmpty && photos.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 42),
                    child: Center(
                      child: CupertinoActivityIndicator(radius: 15),
                    ),
                  )
                else if (activeList.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 38),
                    child: Center(
                      child: Text(
                        _activeTab == _CompressorPickerTab.videos
                            ? 'No heavy videos (≥ 15 MB) found.'
                            : 'No heavy photos (≥ 2 MB) found.',
                        style: _IosTypography.secondary(isDark),
                      ),
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _activeTab == _CompressorPickerTab.videos
                                ? 'Videos ≥ 15 MB (largest first)'
                                : 'Photos ≥ 2 MB (largest first)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.secondary(isDark),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              if (selectedItems.length == activeList.length) {
                                for (final e in activeList) {
                                  _selectedPaths.remove(e.path);
                                }
                              } else {
                                for (final e in activeList) {
                                  _selectedPaths.add(e.path);
                                }
                              }
                            });
                          },
                          child: Text(
                            selectedItems.length == activeList.length
                                ? 'Clear'
                                : 'Select All',
                            style: _IosTypography.button(
                              isDark,
                              fontSize: 12.5,
                              color: c.accentBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_activeTab == _CompressorPickerTab.videos)
                    Flexible(
                      child: ListView.builder(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        itemExtent: 68,
                        itemCount: videos.length,
                        itemBuilder: (_, idx) {
                          final item = videos[idx];
                          final selected = _selectedPaths.contains(item.path);
                          return RepaintBoundary(
                            child: Column(
                              children: [
                                if (idx > 0)
                                  Divider(height: 1, color: c.hairlineDivider),
                                Expanded(
                                  child: _CleanSelectableFileRow(
                                    item: item,
                                    selected: selected,
                                    isDark: isDark,
                                    cleaner: widget.cleaner,
                                    controller: widget.controller,
                                    reduceTransparency: reduceTransparency,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        if (selected) {
                                          _selectedPaths.remove(item.path);
                                        } else {
                                          _selectedPaths.add(item.path);
                                        }
                                      });
                                    },
                                    onPreview: () => _openPreview(videos, idx),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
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
                            items: photos,
                            cleaner: widget.cleaner,
                            isDark: isDark,
                            isSelected: (path) =>
                                _selectedPaths.contains(path),
                            onToggleSelect: (item) {
                              setState(() {
                                if (_selectedPaths.contains(item.path)) {
                                  _selectedPaths.remove(item.path);
                                } else {
                                  _selectedPaths.add(item.path);
                                }
                              });
                            },
                            onOpenPreview: (idx) => _openPreview(photos, idx),
                          ),
                        ],
                      ),
                    ),
                ],

                const SizedBox(height: 12),
                _IosPrimarySquircleButton(
                  label: selectedItems.isEmpty
                      ? 'Select Media to Compress'
                      : 'Configure Compression (${selectedItems.length} · ${CleanerController.formatBytes(selectedBytes)})',
                  icon: CupertinoIcons.arrow_down_right_arrow_up_left,
                  height: 50,
                  isDark: isDark,
                  reduceTransparency: reduceTransparency,
                  enabled:
                      selectedItems.isNotEmpty && !widget.cleaner.isCompressing,
                  backgroundColor: c.accentBlue,
                  insideSolidCard: true,
                  onTap: () async {
                    final report = await showCompressionOptionsSheet(
                      context: context,
                      controller: widget.controller,
                      cleaner: widget.cleaner,
                      items: selectedItems,
                      onCompressed: () {
                        unawaited(
                          widget.cleaner.loadCompressibleMediaCandidates(
                            forceRefresh: true,
                          ),
                        );
                      },
                    );
                    if (report != null && report.compressedCount > 0 && mounted) {
                      setState(() {
                        for (final r in report.results) {
                          if (r.succeeded) _selectedPaths.remove(r.sourcePath);
                        }
                      });
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CompressionOptionsBody extends StatefulWidget {
  const _CompressionOptionsBody({
    required this.controller,
    required this.cleaner,
    required this.items,
    this.onCompressed,
  });

  final MobileController controller;
  final CleanerController cleaner;
  final List<CleanableItem> items;
  final VoidCallback? onCompressed;

  @override
  State<_CompressionOptionsBody> createState() =>
      _CompressionOptionsBodyState();
}

class _CompressionOptionsBodyState extends State<_CompressionOptionsBody> {
  CompressionPreset _preset = CompressionPreset.balanced;
  CompressionOutputFormat _imageFormat = CompressionOutputFormat.keepOriginal;
  CompressionSaveMode _saveMode = CompressionSaveMode.saveCopy;

  bool get _hasImages =>
      widget.items.any((e) => AppMediaScanner.isImagePath(e.path));

  bool get _hasVideos =>
      widget.items.any((e) => AppMediaScanner.isVideoPath(e.path));

  Future<void> _startCompression() async {
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

    final report = await showIosOperationHud<CompressionBatchReport>(
      context: context,
      appController: widget.controller,
      activeTitle: 'Compressing...',
      initialTotal: widget.items.length,
      accentColor: c.accentBlue,
      onCancel: () => unawaited(widget.cleaner.cancelCompression()),
      task: (hud) => widget.cleaner.compressMediaBatch(
        items: widget.items,
        preset: _preset,
        imageFormat: _imageFormat,
        saveMode: _saveMode,
        onProgress: (completed, total, itemPct, fileName) {
          final isMulti = total > 1;
          final overall = isMulti
              ? ((completed + (itemPct / 100.0)) / total).clamp(0.0, 1.0)
              : (itemPct / 100.0).clamp(0.0, 1.0);
          hud.updateDetailedProgress(
            progress: overall,
            detail: isMulti
                ? '$fileName · ${completed + 1}/$total ($itemPct%)'
                : '$fileName · $itemPct%',
          );
        },
      ),
      onResult: (rep, hud) {
        if (rep.failedCount > 0 && rep.compressedCount == 0) {
          final err = rep.results.firstWhere((r) => r.error != null).error;
          hud.markPartialError(
            title: 'Compression Issue',
            subtitle: err ?? 'Could not compress media',
          );
          return;
        }
        if (rep.compressedCount == 0 && rep.skippedCount > 0) {
          hud.markCompleted(
            title: 'Already Optimized',
            subtitle: 'Files are already smaller than target',
          );
          return;
        }
        final savedStr = CleanerController.formatBytes(rep.totalSavedBytes);
        final pctStr = rep.overallSavingsPercent.toStringAsFixed(0);
        if (rep.failedCount > 0) {
          hud.markPartialError(
            title: 'Saved $savedStr',
            subtitle: '$pctStr% smaller · ${rep.failedCount} skipped',
          );
        } else {
          hud.markCompleted(
            title: 'Saved $savedStr',
            subtitle: '$pctStr% smaller',
          );
        }
      },
    );

    if (!mounted) return;
    if (report.compressedCount > 0) {
      widget.onCompressed?.call();
    }
    Navigator.of(context).pop(report);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final totalBytes = widget.items.fold<int>(0, (s, e) => s + e.sizeBytes);

    final subtitleParts = <String>[
      if (_hasVideos) _preset.videoDescription,
      if (_hasImages) _preset.imageDescription,
    ];

    return Padding(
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
                      'Compression Options',
                      style: _IosTypography.title(isDark),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${CleanerController.pluralize(widget.items.length, 'item')} · ${CleanerController.formatBytes(totalBytes)}',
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
          const SizedBox(height: 16),

          Text('QUALITY PRESET', style: _IosTypography.microLabel(isDark)),
          const SizedBox(height: 8),
          GlassSegmentedControl(
            useOwnLayer: !reduceTransparency,
            quality: reduceTransparency ? GlassQuality.minimal : null,
            backgroundColor: reduceTransparency
                ? (isDark ? const Color(0xFF1C1C1E) : const Color(0xFFE5E5EA))
                : null,
            selectedTextStyle: _IosTypography.button(isDark, fontSize: 12.5),
            unselectedTextStyle: _IosTypography.button(
              isDark,
              fontSize: 12.5,
              color: c.secondaryText,
            ),
            segments: [
              for (final p in CompressionPreset.values)
                GlassSegment(label: p.label),
            ],
            selectedIndex: _preset.index,
            onSegmentSelected: (idx) {
              HapticFeedback.selectionClick();
              setState(() {
                _preset = CompressionPreset.values[idx];
              });
            },
          ),
          const SizedBox(height: 6),
          Text(
            subtitleParts.join(' · '),
            style: _IosTypography.secondary(isDark).copyWith(fontSize: 12),
          ),

          if (_hasImages) ...[
            const SizedBox(height: 16),
            Text('IMAGE FORMAT', style: _IosTypography.microLabel(isDark)),
            const SizedBox(height: 8),
            GlassSegmentedControl(
              useOwnLayer: !reduceTransparency,
              quality: reduceTransparency ? GlassQuality.minimal : null,
              backgroundColor: reduceTransparency
                  ? (isDark
                      ? const Color(0xFF1C1C1E)
                      : const Color(0xFFE5E5EA))
                  : null,
              selectedTextStyle: _IosTypography.button(isDark, fontSize: 12),
              unselectedTextStyle: _IosTypography.button(
                isDark,
                fontSize: 12,
                color: c.secondaryText,
              ),
              segments: [
                for (final f in CompressionOutputFormat.values)
                  GlassSegment(label: f.label),
              ],
              selectedIndex: _imageFormat.index,
              onSegmentSelected: (idx) {
                HapticFeedback.selectionClick();
                setState(() {
                  _imageFormat = CompressionOutputFormat.values[idx];
                });
              },
            ),
          ],

          const SizedBox(height: 16),
          Text('OUTPUT FILE', style: _IosTypography.microLabel(isDark)),
          const SizedBox(height: 8),
          GlassSegmentedControl(
            useOwnLayer: !reduceTransparency,
            quality: reduceTransparency ? GlassQuality.minimal : null,
            backgroundColor: reduceTransparency
                ? (isDark ? const Color(0xFF1C1C1E) : const Color(0xFFE5E5EA))
                : null,
            selectedTextStyle: _IosTypography.button(isDark, fontSize: 12.5),
            unselectedTextStyle: _IosTypography.button(
              isDark,
              fontSize: 12.5,
              color: c.secondaryText,
            ),
            segments: [
              for (final m in CompressionSaveMode.values)
                GlassSegment(label: m.label),
            ],
            selectedIndex: _saveMode.index,
            onSegmentSelected: (idx) {
              HapticFeedback.selectionClick();
              setState(() {
                _saveMode = CompressionSaveMode.values[idx];
              });
            },
          ),
          if (_saveMode == CompressionSaveMode.replaceOriginal) ...[
            const SizedBox(height: 6),
            Text(
              'Original file will be overwritten after verifying smaller output',
              style: _IosTypography.secondary(isDark).copyWith(
                fontSize: 12,
                color: c.warningFg,
              ),
            ),
          ],

          const SizedBox(height: 18),
          _IosPrimarySquircleButton(
            label:
                'Compress (${widget.items.length} item${widget.items.length == 1 ? '' : 's'} · ${CleanerController.formatBytes(totalBytes)})',
            icon: CupertinoIcons.arrow_down_right_arrow_up_left,
            height: 50,
            isDark: isDark,
            reduceTransparency: reduceTransparency,
            backgroundColor: c.accentBlue,
            insideSolidCard: true,
            onTap: _startCompression,
          ),
        ],
      ),
    );
  }
}
