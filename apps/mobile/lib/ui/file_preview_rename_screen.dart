part of 'ordo_mobile_app.dart';

/// Opens a full-screen read-only preview for any file from Files Home / Browser.
Future<void> openFilePreviewScreen({
  required BuildContext context,
  required MobileController controller,
  required String filePath,
}) async {
  HapticFeedback.selectionClick();
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _FilePreviewRenameScreen(
        controller: controller,
        singleFilePath: filePath,
      ),
    ),
  );
}

/// Opens full-screen interactive preview wired into a Smart Rename Review or
/// Review One-by-One session. Never touches physical files during preview.
Future<void> openSmartRenamePreviewSession({
  required BuildContext context,
  required MobileController controller,
  required List<SmartRenameSuggestion> items,
  required int initialIndex,
  bool oneByOneMode = false,
  VoidCallback? onRequestCommitBatch,
}) async {
  if (items.isEmpty) return;
  HapticFeedback.selectionClick();
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _FilePreviewRenameScreen(
        controller: controller,
        reviewItems: items,
        initialIndex: initialIndex.clamp(0, items.length - 1),
        oneByOneMode: oneByOneMode,
        onRequestCommitBatch: onRequestCommitBatch,
      ),
    ),
  );
}

class _FilePreviewRenameScreen extends StatefulWidget {
  const _FilePreviewRenameScreen({
    required this.controller,
    this.singleFilePath,
    this.reviewItems,
    this.initialIndex = 0,
    this.oneByOneMode = false,
    this.onRequestCommitBatch,
  });

  final MobileController controller;
  final String? singleFilePath;
  final List<SmartRenameSuggestion>? reviewItems;
  final int initialIndex;
  final bool oneByOneMode;
  final VoidCallback? onRequestCommitBatch;

  @override
  State<_FilePreviewRenameScreen> createState() =>
      _FilePreviewRenameScreenState();
}

class _FilePreviewRenameScreenState extends State<_FilePreviewRenameScreen> {
  late int _currentIndex = widget.initialIndex;
  bool _panelCollapsed = false;

  // PDF lazy page cache keyed by "$path@$page"
  PdfDocumentInfo? _pdfInfo;
  bool _loadingPdf = false;

  // Text viewer state
  String? _textPreview;
  bool _textTruncated = false;
  bool _loadingText = false;

  // Video playback state
  VideoPlayerController? _videoCtrl;
  bool _videoReady = false;
  bool _videoTearingDown = false;
  String? _videoError;

  // Audio playback state
  AudioPlaybackState? _audioState;
  Timer? _audioPollTimer;

  bool get _isReviewMode =>
      widget.reviewItems != null && widget.reviewItems!.isNotEmpty;

  String get _activePath => _isReviewMode
      ? widget.reviewItems![_currentIndex].sourcePath
      : widget.singleFilePath!;

  SmartRenameSuggestion? get _activeSuggestion =>
      _isReviewMode ? widget.reviewItems![_currentIndex] : null;

  @override
  void initState() {
    super.initState();
    unawaited(_loadActiveFileResources());
  }

  @override
  void dispose() {
    _disposeMediaSync();
    super.dispose();
  }

  void _disposeMediaSync() {
    _audioPollTimer?.cancel();
    _audioPollTimer = null;
    unawaited(widget.controller.storageBridge.stopAudio());
    final vc = _videoCtrl;
    _videoCtrl = null;
    _videoReady = false;
    if (vc != null) {
      vc.dispose();
    }
  }

  Future<void> _switchToIndex(int nextIndex) async {
    if (widget.reviewItems == null) return;
    if (nextIndex < 0 || nextIndex >= widget.reviewItems!.length) return;
    if (_videoCtrl != null) {
      setState(() => _videoTearingDown = true);
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    _disposeMediaSync();
    setState(() {
      _currentIndex = nextIndex;
      _videoTearingDown = false;
      _videoError = null;
      _pdfInfo = null;
      _textPreview = null;
      _audioState = null;
    });
    await _loadActiveFileResources();
  }

  Future<void> _loadActiveFileResources() async {
    final path = _activePath;
    final ext = p.extension(path).toLowerCase();

    if (ext == '.pdf') {
      setState(() => _loadingPdf = true);
      final info = await widget.controller.storageBridge.getPdfInfo(path);
      if (!mounted || _activePath != path) return;
      setState(() {
        _pdfInfo = info;
        _loadingPdf = false;
      });
      return;
    }

    if (const {
      '.txt',
      '.md',
      '.csv',
      '.json',
      '.log',
      '.yaml',
      '.yml',
      '.xml',
    }.contains(ext)) {
      setState(() => _loadingText = true);
      final extracted = await const TextFileContentExtractor(
        maxBytes: 128 * 1024,
      ).extract(sourcePath: path);
      if (!mounted || _activePath != path) return;
      setState(() {
        _textPreview = extracted.rawText;
        _textTruncated = extracted.isTruncated;
        _loadingText = false;
      });
      return;
    }

    if (AppMediaScanner.isVideoPath(path)) {
      try {
        final vc = VideoPlayerController.file(
          File(path),
          viewType: VideoViewType.platformView,
        );
        _videoCtrl = vc;
        await vc.initialize();
        if (!mounted || _activePath != path) {
          await vc.dispose();
          return;
        }
        vc.addListener(() {
          if (mounted) setState(() {});
        });
        setState(() => _videoReady = true);
      } catch (e) {
        if (!mounted || _activePath != path) return;
        setState(() => _videoError = 'Video preview unavailable: $e');
      }
      return;
    }

    if (const {'.mp3', '.m4a', '.wav', '.ogg', '.flac', '.aac', '.opus'}
        .contains(ext)) {
      final state = await widget.controller.storageBridge.prepareAudio(path);
      if (!mounted || _activePath != path) return;
      setState(() => _audioState = state);
    }
  }

  void _startAudioPolling() {
    _audioPollTimer?.cancel();
    _audioPollTimer = Timer.periodic(
      const Duration(milliseconds: 350),
      (_) async {
        final st = await widget.controller.storageBridge.getAudioState();
        if (!mounted) return;
        setState(() => _audioState = st);
        if (!st.isPlaying) {
          _audioPollTimer?.cancel();
        }
      },
    );
  }

  Future<void> _closeSafely() async {
    if (_videoCtrl != null) {
      setState(() => _videoTearingDown = true);
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    _disposeMediaSync();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _openEditSuggestedDialog(SmartRenameSuggestion suggestion) {
    final sr = widget.controller.smartRename;
    final currentFull = sr.effectiveTargetFileName(suggestion);
    final ext = suggestion.extension;
    final base = ext.isNotEmpty &&
            currentFull.toLowerCase().endsWith(ext.toLowerCase())
        ? currentFull.substring(0, currentFull.length - ext.length)
        : currentFull;
    final textCtrl = TextEditingController(text: base);
    final isDark = widget.controller.isDarkMode;
    final c = _IosColors(
      isDark,
      reduceTransparency: widget.controller.reduceTransparency,
    );

    GlassDialog.show<void>(
      context: context,
      quality: widget.controller.reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: 'Edit Name',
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
              sr.setEditedFileName(suggestion, trimmed);
            }
            Navigator.of(context).pop();
          },
        ),
      ],
    ).whenComplete(textCtrl.dispose);
  }

  void _openOneByOneSummary() {
    final sr = widget.controller.smartRename;
    final isDark = widget.controller.isDarkMode;
    final c = _IosColors(
      isDark,
      reduceTransparency: widget.controller.reduceTransparency,
    );

    GlassModalSheet.show<void>(
      context: context,
      detents: const {GlassSheetDetent.fitted},
      surfaceStyle: GlassSurfaceStyle.solid,
      expandedColor: const Color(0xFFF6F6F9),
      expandedDarkColor: const Color(0xFF1C1C1E),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: DefaultTextStyle(
          style: _IosTypography.base(isDark),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Review Summary',
                  style: _IosTypography.title(isDark),
                ),
                const SizedBox(height: 12),
                _SummaryStatRow(
                  label: 'Accepted suggestions',
                  value: '${sr.reviewAcceptedCount}',
                  isDark: isDark,
                ),
                _SummaryStatRow(
                  label: 'Manually edited',
                  value: '${sr.reviewEditedCount}',
                  isDark: isDark,
                ),
                _SummaryStatRow(
                  label: 'Kept original',
                  value: '${sr.reviewKeptOriginalCount}',
                  isDark: isDark,
                ),
                _SummaryStatRow(
                  label: 'Requiring attention',
                  value: '${sr.reviewNeedsAttentionCount}',
                  isDark: isDark,
                ),
                const SizedBox(height: 18),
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
                          'Return to Review',
                          style: _IosTypography.button(isDark),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GlassButton.custom(
                        enabled: sr.selectedReviewCount > 0,
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          Navigator.of(context).pop();
                          widget.onRequestCommitBatch?.call();
                        },
                        surfaceStyle: GlassSurfaceStyle.solid,
                        color: c.accentBlue,
                        style: GlassButtonStyle.prominent,
                        tintColor: c.accentBlue,
                        size: GlassButtonSize.medium,
                        shape:
                            const LiquidRoundedSuperellipse(borderRadius: 14),
                        child: Text(
                          'Rename ${sr.selectedReviewCount} Files',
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
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final sr = ctrl.smartRename;
    final path = _activePath;
    final fileName = p.basename(path);
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return PopScope(
      canPop: _videoCtrl == null && !_videoTearingDown,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_closeSafely());
        }
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([ctrl, sr]),
        builder: (context, _) {
          final isDark = ctrl.isDarkMode;
          final c = _IosColors(
            isDark,
            reduceTransparency: ctrl.reduceTransparency,
          );
          final suggestion = _activeSuggestion;
          final targetName =
              suggestion != null ? sr.effectiveTargetFileName(suggestion) : null;
          final isAccepted = suggestion != null &&
              sr.reviewSelectedPaths.contains(suggestion.sourcePath);

          return Scaffold(
            backgroundColor: Colors.black,
            body: Column(
              children: [
                // Top App Bar
                Container(
                  padding: EdgeInsets.fromLTRB(12, topPad + 8, 12, 8),
                  color: const Color(0xCC0D1016),
                  child: Row(
                    children: [
                      _IosCircleIconButton(
                        icon: CupertinoIcons.chevron_back,
                        isDark: true,
                        onPressed: _closeSafely,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isReviewMode
                                  ? (widget.oneByOneMode
                                      ? '${_currentIndex + 1} of ${widget.reviewItems!.length} files reviewed'
                                      : '${_currentIndex + 1} of ${widget.reviewItems!.length}')
                                  : fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _IosTypography.body(true)
                                  .copyWith(color: Colors.white),
                            ),
                            if (_isReviewMode)
                              Text(
                                fileName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _IosTypography.secondary(true)
                                    .copyWith(fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                      _IosCircleIconButton(
                        icon: CupertinoIcons.info_circle,
                        isDark: true,
                        onPressed: () => _showFileDetailsSheet(
                          context: context,
                          controller: ctrl,
                          operation: MoveOperation(
                            sourcePath: path,
                            destinationPath: path,
                            category: suggestion?.classification.categoryLabel ??
                                'File',
                            action: OperationAction.skip,
                            reason: suggestion?.confidenceReason ??
                                'File inspection',
                            usedAi: false,
                          ),
                          targetDirectory: p.dirname(path),
                        ),
                      ),
                      _IosCircleIconButton(
                        icon: CupertinoIcons.arrow_up_right_square,
                        isDark: true,
                        onPressed: () => ctrl.files.openFile(path),
                      ),
                    ],
                  ),
                ),

                // Main File Preview Canvas
                Expanded(
                  child: _buildPreviewBody(path),
                ),

                // Bottom Rename / One-by-One Panel
                if (suggestion != null)
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      10,
                      16,
                      bottomPad + 12,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xF0181A20)
                          : const Color(0xF7FFFFFF),
                      border: Border(
                        top: BorderSide(color: c.hairlineDivider, width: 0.75),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(
                                  () => _panelCollapsed = !_panelCollapsed,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      _panelCollapsed
                                          ? CupertinoIcons.chevron_up
                                          : CupertinoIcons.chevron_down,
                                      size: 15,
                                      color: c.iconMuted,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _panelCollapsed
                                            ? (targetName ?? fileName)
                                            : 'Rename Preview',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: _IosTypography.microLabel(isDark),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (widget.oneByOneMode) ...[
                              _IosCircleIconButton(
                                icon: CupertinoIcons.chevron_left,
                                isDark: isDark,
                                onPressed: _currentIndex > 0
                                    ? () => _switchToIndex(_currentIndex - 1)
                                    : () {},
                              ),
                              _IosCircleIconButton(
                                icon: _currentIndex ==
                                        widget.reviewItems!.length - 1
                                    ? CupertinoIcons.checkmark_seal_fill
                                    : CupertinoIcons.chevron_right,
                                isDark: isDark,
                                onPressed: () {
                                  if (_currentIndex <
                                      widget.reviewItems!.length - 1) {
                                    _switchToIndex(_currentIndex + 1);
                                  } else {
                                    _openOneByOneSummary();
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                        if (!_panelCollapsed) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Current: ${suggestion.originalFileName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.secondary(isDark),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  targetName ?? suggestion.recommendedFileName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _IosTypography.title(isDark)
                                      .copyWith(fontSize: 16),
                                ),
                              ),
                              if (suggestion.isSupported)
                                _IosCircleIconButton(
                                  icon: CupertinoIcons.pencil,
                                  isDark: isDark,
                                  onPressed: () =>
                                      _openEditSuggestedDialog(suggestion),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: GlassButton.custom(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    sr.keepOriginalInReview(suggestion);
                                    if (widget.oneByOneMode) {
                                      if (_currentIndex <
                                          widget.reviewItems!.length - 1) {
                                        _switchToIndex(_currentIndex + 1);
                                      } else {
                                        _openOneByOneSummary();
                                      }
                                    } else {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  surfaceStyle: GlassSurfaceStyle.solid,
                                  color: c.inputFill,
                                  size: GlassButtonSize.medium,
                                  shape: const LiquidRoundedSuperellipse(
                                    borderRadius: 14,
                                  ),
                                  child: Text(
                                    'Keep Original',
                                    style: _IosTypography.button(isDark),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: GlassButton.custom(
                                  enabled: suggestion.isSupported,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    sr.acceptInReview(suggestion);
                                    if (widget.oneByOneMode) {
                                      if (_currentIndex <
                                          widget.reviewItems!.length - 1) {
                                        _switchToIndex(_currentIndex + 1);
                                      } else {
                                        _openOneByOneSummary();
                                      }
                                    } else {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                  surfaceStyle: GlassSurfaceStyle.solid,
                                  color: isAccepted
                                      ? const Color(0xFF30D158)
                                      : c.accentBlue,
                                  style: GlassButtonStyle.prominent,
                                  tintColor: isAccepted
                                      ? const Color(0xFF30D158)
                                      : c.accentBlue,
                                  size: GlassButtonSize.medium,
                                  shape: const LiquidRoundedSuperellipse(
                                    borderRadius: 14,
                                  ),
                                  child: Text(
                                    'Accept Name',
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
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPreviewBody(String path) {
    final file = File(path);
    if (!file.existsSync()) {
      return _buildUnsupportedOrError(
        path: path,
        title: 'File Not Found',
        subtitle: 'This file was moved or deleted.',
      );
    }

    final ext = p.extension(path).toLowerCase();
    if (ext == '.pdf') {
      return _buildPdfPreview(path);
    }
    if (AppMediaScanner.isImagePath(path)) {
      return _ZoomableImageViewer(path: path);
    }
    if (const {
      '.txt',
      '.md',
      '.csv',
      '.json',
      '.log',
      '.yaml',
      '.yml',
      '.xml',
    }.contains(ext)) {
      return _buildTextPreview();
    }
    if (AppMediaScanner.isVideoPath(path)) {
      return _buildVideoPreview();
    }
    if (const {'.mp3', '.m4a', '.wav', '.ogg', '.flac', '.aac', '.opus'}
        .contains(ext)) {
      return _buildAudioPreview(path);
    }

    return _buildUnsupportedOrError(
      path: path,
      title: 'Preview Unavailable',
      subtitle: 'Tap Open With to inspect ${p.basename(path)} in an installed viewer.',
    );
  }

  Widget _buildPdfPreview(String path) {
    if (_loadingPdf) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    final info = _pdfInfo;
    if (info == null || !info.ok || info.pageCount <= 0) {
      return _buildUnsupportedOrError(
        path: path,
        title: info?.isEncrypted == true
            ? 'Password-Protected PDF'
            : 'Unable to Preview PDF',
        subtitle: info?.error ?? 'This PDF could not be rendered.',
      );
    }

    return _LazyPdfPagesViewer(
      path: path,
      pageCount: info.pageCount,
      aspectRatio: info.firstPageAspectRatio,
      bridge: widget.controller.storageBridge,
    );
  }

  Widget _buildTextPreview() {
    if (_loadingText) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    final text = _textPreview ?? '';
    return Container(
      color: const Color(0xFF10131A),
      child: Column(
        children: [
          if (_textTruncated)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFF232732),
              child: const Text(
                'Showing first 128 KB for fast smooth preview.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: Color(0xFFFFB340),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                text.isEmpty ? '(Empty text file)' : text,
                style: const TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 13,
                  height: 1.5,
                  color: Color(0xFFF5F5F7),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPreview() {
    if (_videoError != null) {
      return _buildUnsupportedOrError(
        path: _activePath,
        title: 'Video Preview Unavailable',
        subtitle: _videoError!,
      );
    }
    final vc = _videoCtrl;
    if (vc == null || !_videoReady || _videoTearingDown) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    final ar = vc.value.aspectRatio.isFinite && vc.value.aspectRatio > 0.05
        ? vc.value.aspectRatio
        : 9 / 16;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: ar,
              child: VideoPlayer(vc, key: ValueKey(_activePath)),
            ),
          ),
        ),
        Container(
          color: const Color(0xAA000000),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (vc.value.isPlaying) {
                    vc.pause();
                  } else {
                    vc.play();
                  }
                  setState(() {});
                },
                child: Icon(
                  vc.value.isPlaying
                      ? CupertinoIcons.pause_fill
                      : CupertinoIcons.play_fill,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatMediaDuration(vc.value.position.inMilliseconds),
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              Expanded(
                child: CupertinoSlider(
                  value: vc.value.duration.inMilliseconds > 0
                      ? (vc.value.position.inMilliseconds /
                              vc.value.duration.inMilliseconds)
                          .clamp(0.0, 1.0)
                      : 0.0,
                  onChanged: (ratio) {
                    final target =
                        (vc.value.duration.inMilliseconds * ratio).round();
                    vc.seekTo(Duration(milliseconds: target));
                  },
                ),
              ),
              Text(
                formatMediaDuration(vc.value.duration.inMilliseconds),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAudioPreview(String path) {
    final st = _audioState;
    if (st == null) {
      return const Center(child: CupertinoActivityIndicator(radius: 14));
    }
    if (!st.ok) {
      return _buildUnsupportedOrError(
        path: path,
        title: 'Audio Preview Unavailable',
        subtitle: st.error ?? 'Could not decode audio file.',
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: ShapeDecoration(
            color: const Color(0xFF1A1D24),
            shape: ContinuousRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                CupertinoIcons.music_note_2,
                size: 48,
                color: Color(0xFF0A84FF),
              ),
              const SizedBox(height: 12),
              Text(
                p.basename(path),
                textAlign: TextAlign.center,
                style: _IosTypography.title(true),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    formatMediaDuration(st.positionMs),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  Expanded(
                    child: CupertinoSlider(
                      value: st.durationMs > 0
                          ? (st.positionMs / st.durationMs).clamp(0.0, 1.0)
                          : 0.0,
                      onChanged: (ratio) async {
                        final target = (st.durationMs * ratio).round();
                        final updated = await widget.controller.storageBridge
                            .seekAudio(target);
                        if (mounted) setState(() => _audioState = updated);
                      },
                    ),
                  ),
                  Text(
                    formatMediaDuration(st.durationMs),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CupertinoButton.filled(
                onPressed: () async {
                  final next = st.isPlaying
                      ? await widget.controller.storageBridge.pauseAudio()
                      : await widget.controller.storageBridge.playAudio();
                  if (!mounted) return;
                  setState(() => _audioState = next);
                  if (next.isPlaying) {
                    _startAudioPolling();
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      st.isPlaying
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(st.isPlaying ? 'Pause' : 'Play'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnsupportedOrError({
    required String path,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              CupertinoIcons.doc_text_search,
              size: 46,
              color: Color(0xFF8E8E93),
            ),
            const SizedBox(height: 14),
            Text(title, style: _IosTypography.title(true)),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: _IosTypography.secondary(true),
            ),
            const SizedBox(height: 18),
            CupertinoButton.filled(
              onPressed: () => widget.controller.files.openFile(path),
              child: const Text('Open With'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomableImageViewer extends StatefulWidget {
  const _ZoomableImageViewer({required this.path});
  final String path;

  @override
  State<_ZoomableImageViewer> createState() => _ZoomableImageViewerState();
}

class _ZoomableImageViewerState extends State<_ZoomableImageViewer> {
  final TransformationController _tx = TransformationController();
  TapDownDetails? _tapDetails;

  @override
  void dispose() {
    _tx.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_tx.value != Matrix4.identity()) {
      _tx.value = Matrix4.identity();
      return;
    }
    final pos = _tapDetails?.localPosition ?? Offset.zero;
    _tx.value = Matrix4.identity()
      ..translateByDouble(-pos.dx * 1.4, -pos.dy * 1.4, 0.0, 1.0)
      ..scaleByDouble(2.4, 2.4, 1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _tapDetails = d,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _tx,
        minScale: 1.0,
        maxScale: 5.0,
        child: Center(
          child: Image.file(
            File(widget.path),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(
              CupertinoIcons.photo,
              size: 54,
              color: Colors.white54,
            ),
          ),
        ),
      ),
    );
  }
}

class _LazyPdfPagesViewer extends StatefulWidget {
  const _LazyPdfPagesViewer({
    required this.path,
    required this.pageCount,
    required this.aspectRatio,
    required this.bridge,
  });

  final String path;
  final int pageCount;
  final double aspectRatio;
  final AndroidStorageBridge bridge;

  @override
  State<_LazyPdfPagesViewer> createState() => _LazyPdfPagesViewerState();
}

class _LazyPdfPagesViewerState extends State<_LazyPdfPagesViewer> {
  final ScrollController _scrollCtrl = ScrollController();
  final TransformationController _zoomCtrl = TransformationController();
  final Map<int, Future<String?>> _pageFutures = {};
  int _visiblePage = 1;
  TapDownDetails? _tapDetails;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _zoomCtrl.dispose();
    super.dispose();
  }

  Future<String?> _futureForPage(int index) {
    return _pageFutures[index] ??= widget.bridge.renderPdfPage(
      path: widget.path,
      pageIndex: index,
      maxWidthPx: 1200,
    );
  }

  void _handleDoubleTap() {
    if (_zoomCtrl.value != Matrix4.identity()) {
      _zoomCtrl.value = Matrix4.identity();
      return;
    }
    final pos = _tapDetails?.localPosition ?? Offset.zero;
    _zoomCtrl.value = Matrix4.identity()
      ..translateByDouble(-pos.dx * 1.1, -pos.dy * 1.1, 0.0, 1.0)
      ..scaleByDouble(2.1, 2.1, 1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(
          onDoubleTapDown: (d) => _tapDetails = d,
          onDoubleTap: _handleDoubleTap,
          child: InteractiveViewer(
            transformationController: _zoomCtrl,
            minScale: 1.0,
            maxScale: 4.5,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.maxScrollExtent > 0) {
                  final frac = (n.metrics.pixels / n.metrics.maxScrollExtent)
                      .clamp(0.0, 1.0);
                  final est =
                      (frac * (widget.pageCount - 1)).round() + 1;
                  if (est != _visiblePage && mounted) {
                    setState(() => _visiblePage = est);
                  }
                }
                return false;
              },
              child: ListView.separated(
                controller: _scrollCtrl,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                itemCount: widget.pageCount,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (ctx, pageIndex) {
                  return AspectRatio(
                    aspectRatio: widget.aspectRatio.clamp(0.45, 2.0),
                    child: Container(
                      color: Colors.white,
                      child: FutureBuilder<String?>(
                        future: _futureForPage(pageIndex),
                        builder: (_, snap) {
                          final imgPath = snap.data;
                          if (imgPath != null && File(imgPath).existsSync()) {
                            return Image.file(
                              File(imgPath),
                              fit: BoxFit.contain,
                            );
                          }
                          if (snap.connectionState == ConnectionState.waiting) {
                            return const Center(
                              child: CupertinoActivityIndicator(),
                            );
                          }
                          return Center(
                            child: Text(
                              'Page ${pageIndex + 1}',
                              style: const TextStyle(color: Colors.black54),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        Positioned(
          top: 10,
          right: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(100),
            ),
            child: Text(
              'Page $_visiblePage of ${widget.pageCount}',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryStatRow extends StatelessWidget {
  const _SummaryStatRow({
    required this.label,
    required this.value,
    required this.isDark,
  });

  final String label;
  final String value;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: _IosTypography.secondary(isDark))),
          Text(value, style: _IosTypography.body(isDark)),
        ],
      ),
    );
  }
}
