part of 'ordo_mobile_app.dart';

Future<bool> showSmartRenameSheet({
  required BuildContext context,
  required MobileController controller,
  required String sourcePath,
  String? sourceUri,
  String? mimeType,
}) async {
  HapticFeedback.selectionClick();
  final future = controller.smartRename.analyzeSingleFile(
    sourcePath,
    sourceUri: sourceUri,
    mimeType: mimeType,
  );

  final renamedTo = await GlassModalSheet.show<String>(
    context: context,
    useRootNavigator: true,
    detents: const {GlassSheetDetent.fitted},
    surfaceStyle: GlassSurfaceStyle.solid,
    expandedColor: const Color(0xFFF6F6F9),
    expandedDarkColor: const Color(0xFF1C1C1E),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: DefaultTextStyle(
        style: _IosTypography.base(controller.isDarkMode),
        child: _SmartRenameSingleSheetBody(
          controller: controller,
          sourcePath: sourcePath,
          sourceUri: sourceUri,
          suggestionFuture: future,
        ),
      ),
    ),
  );
  if (renamedTo != null && renamedTo.isNotEmpty && context.mounted) {
    GlassToast.show(
      context,
      message: 'Renamed to $renamedTo',
      type: GlassToastType.success,
    );
    return true;
  }
  return false;
}

Future<void> openSmartRenameReviewForPaths({
  required BuildContext context,
  required MobileController controller,
  required String directoryTitle,
  required String directoryPath,
  required List<String> paths,
  Set<String>? preselectedPaths,
}) async {
  HapticFeedback.selectionClick();
  unawaited(
    controller.smartRename.startBatchAnalysis(
      paths,
      preselectedPaths: preselectedPaths,
    ),
  );
  await Navigator.of(context).push<void>(
    CupertinoPageRoute(
      builder: (_) => _SmartRenameReviewScreen(
        controller: controller,
        directoryTitle: directoryTitle,
        directoryPath: directoryPath,
      ),
    ),
  );
}

class _SmartRenameSingleSheetBody extends StatefulWidget {
  const _SmartRenameSingleSheetBody({
    required this.controller,
    required this.sourcePath,
    required this.suggestionFuture,
    this.sourceUri,
  });

  final MobileController controller;
  final String sourcePath;
  final String? sourceUri;
  final Future<SmartRenameSuggestion> suggestionFuture;

  @override
  State<_SmartRenameSingleSheetBody> createState() =>
      _SmartRenameSingleSheetBodyState();
}

class _SmartRenameSingleSheetBodyState
    extends State<_SmartRenameSingleSheetBody> {
  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();
  SmartRenameSuggestion? _suggestion;
  int _selectedVariantIndex = 0;
  bool _initializedInput = false;
  bool _submitting = false;
  bool _dismissing = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _nameFocusNode.dispose();
    _nameController.dispose();
    super.dispose();
  }

  /// Dismisses only this sheet's modal route once with a type-safe [String?]
  /// result, preventing duplicate pops on rapid taps or post-dispose callbacks.
  void _dismiss([String? result]) {
    if (_dismissing || _disposed || !mounted) return;
    _nameFocusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    final route = ModalRoute.of(context);
    if (route != null && (!route.isActive || !route.isCurrent)) {
      return;
    }
    _dismissing = true;
    final navigator = route?.navigator ?? Navigator.of(context);
    navigator.pop<String?>(result);
  }

  void _syncSuggestion(SmartRenameSuggestion s) {
    if (_initializedInput) return;
    _suggestion = s;
    _nameController.text = s.recommendedBaseName;
    _initializedInput = true;
  }

  void _selectAlternative(int idx, SuggestionOption option) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedVariantIndex = idx;
      _nameController.text = option.baseName;
    });
  }

  Future<void> _confirmRename() async {
    final suggestion = _suggestion;
    if (suggestion == null ||
        !suggestion.isSupported ||
        _submitting ||
        _dismissing ||
        _disposed) {
      return;
    }
    final typedBase = _nameController.text.trim();
    if (typedBase.isEmpty) {
      GlassToast.show(
        context,
        message: 'Filename cannot be empty.',
        type: GlassToastType.warning,
      );
      return;
    }

    setState(() => _submitting = true);
    HapticFeedback.mediumImpact();

    final batch = await widget.controller.smartRename.executeSingleRename(
      suggestion: suggestion,
      desiredBaseOrFullName: typedBase,
      sourceUri: widget.sourceUri,
    );

    if (!mounted || _disposed || _dismissing) return;
    setState(() => _submitting = false);

    if (batch != null && batch.completedCount > 0) {
      final renamedTo = batch.operations.first.targetFileName;
      _dismiss(renamedTo);
    } else {
      final err = batch?.operations.firstOrNull?.errorMessage ??
          widget.controller.smartRename.lastError ??
          'Could not rename file.';
      GlassToast.show(
        context,
        message: err,
        type: GlassToastType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isDark = ctrl.isDarkMode;
    final reduceTransparency = ctrl.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final ext = p.extension(widget.sourcePath).toLowerCase();
    final isImage = const {'.jpg', '.jpeg', '.png', '.webp'}.contains(ext);
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: FutureBuilder<SmartRenameSuggestion>(
          future: widget.suggestionFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text('Smart Rename', style: _IosTypography.title(isDark)),
                      const Spacer(),
                      _IosCircleIconButton(
                        icon: CupertinoIcons.xmark,
                        isDark: isDark,
                        onPressed: () => _dismiss(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const CupertinoActivityIndicator(radius: 13),
                  const SizedBox(height: 12),
                  Text(
                    'Analyzing document locally on-device...',
                    style: _IosTypography.secondary(isDark),
                  ),
                  const SizedBox(height: 24),
                ],
              );
            }

            final suggestion = snapshot.data;
            if (suggestion == null) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text('Smart Rename', style: _IosTypography.title(isDark)),
                      const Spacer(),
                      _IosCircleIconButton(
                        icon: CupertinoIcons.xmark,
                        isDark: isDark,
                        onPressed: () => _dismiss(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Could not extract file metadata for "${p.basename(widget.sourcePath)}".',
                    style: _IosTypography.secondary(isDark),
                  ),
                  const SizedBox(height: 16),
                  GlassButton.custom(
                    onTap: () => _dismiss(),
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.inputFill,
                    size: GlassButtonSize.medium,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 14),
                    child: Text('Close', style: _IosTypography.button(isDark)),
                  ),
                ],
              );
            }

            _syncSuggestion(suggestion);

            final (confBg, confFg) = switch (suggestion.confidenceLevel) {
              ConfidenceLevel.high => (c.activeBg, c.activeFg),
              ConfidenceLevel.medium => (c.warningBg, c.warningFg),
              ConfidenceLevel.low => (c.skipBg, c.skipFg),
            };

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (isImage && File(widget.sourcePath).existsSync())
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Image.file(
                            File(widget.sourcePath),
                            cacheWidth: 160,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                _FileKindBadge(ext: ext, isDark: isDark),
                          ),
                        ),
                      )
                    else
                      _FileKindBadge(ext: ext, isDark: isDark),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Smart Rename',
                            style: _IosTypography.title(isDark),
                          ),
                          Text(
                            suggestion.originalFileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.mono(
                              isDark,
                              fontSize: 11.5,
                              color: c.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _IosCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: () => _dismiss(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                if (!suggestion.isSupported) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.inputFill,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      suggestion.unsupportedReason ??
                          'This file format is not supported for content-based rename yet.',
                      style: _IosTypography.secondary(isDark),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GlassButton.custom(
                    onTap: () => _dismiss(),
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.inputFill,
                    size: GlassButtonSize.medium,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 14),
                    child: Text('Close', style: _IosTypography.button(isDark)),
                  ),
                ] else ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _MutedPill(
                        label: suggestion.confidenceLevel.label,
                        bgColor: confBg,
                        fgColor: confFg,
                      ),
                      _MutedPill(
                        label: suggestion.classification.categoryLabel,
                        bgColor: c.categoryBg,
                        fgColor: c.categoryFg,
                      ),
                      _MutedPill(
                        label: suggestion.extractionSource.label,
                        bgColor: c.aiBg,
                        fgColor: c.aiFg,
                      ),
                      if (suggestion.redactedSensitiveTags.isNotEmpty)
                        _MutedPill(
                          label: 'Privacy Redacted',
                          bgColor: c.activeBg,
                          fgColor: c.activeFg,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    suggestion.confidenceReason,
                    style: _IosTypography.secondary(isDark),
                  ),
                  const SizedBox(height: 14),

                  Text(
                    'SUGGESTIONS',
                    style: _IosTypography.microLabel(isDark),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < suggestion.alternatives.length; i++) ...[
                    _SuggestionOptionRow(
                      option: suggestion.alternatives[i],
                      selected: _selectedVariantIndex == i,
                      isDark: isDark,
                      onTap: () =>
                          _selectAlternative(i, suggestion.alternatives[i]),
                    ),
                    if (i < suggestion.alternatives.length - 1)
                      const SizedBox(height: 8),
                  ],

                  const SizedBox(height: 14),
                  Text(
                    'NEW FILENAME',
                    style: _IosTypography.microLabel(isDark),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: CupertinoTextField(
                          controller: _nameController,
                          focusNode: _nameFocusNode,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: c.inputFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: c.cardBorder, width: 0.75),
                          ),
                          style: _IosTypography.body(isDark),
                          onChanged: (_) {
                            if (_selectedVariantIndex != -1) {
                              setState(() => _selectedVariantIndex = -1);
                            }
                          },
                        ),
                      ),
                      if (suggestion.extension.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: c.cardBorder.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            suggestion.extension,
                            style: _IosTypography.mono(
                              isDark,
                              fontSize: 12.5,
                              color: c.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),

                  Row(
                    children: [
                      Expanded(
                        child: GlassButton.custom(
                          enabled: !_submitting,
                          onTap: () => _dismiss(),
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
                          enabled: !_submitting,
                          onTap: () => _confirmRename(),
                          surfaceStyle: GlassSurfaceStyle.solid,
                          color: c.accentBlue,
                          style: GlassButtonStyle.prominent,
                          tintColor: c.accentBlue,
                          size: GlassButtonSize.medium,
                          shape:
                              const LiquidRoundedSuperellipse(borderRadius: 14),
                          child: _submitting
                              ? const CupertinoActivityIndicator(
                                  color: Colors.white,
                                )
                              : Text(
                                  'Rename',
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
            );
          },
        ),
      ),
    );
  }
}

class _SuggestionOptionRow extends StatelessWidget {
  const _SuggestionOptionRow({
    required this.option,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final SuggestionOption option;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? c.accentBlue.withValues(alpha: isDark ? 0.20 : 0.10)
              : c.inputFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? c.accentBlue : c.cardBorder,
            width: selected ? 1.2 : 0.75,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? CupertinoIcons.checkmark_circle_fill
                  : CupertinoIcons.circle,
              size: 18,
              color: selected ? c.accentBlue : c.iconMuted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.fullFileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _IosTypography.body(isDark),
                  ),
                  Text(
                    option.variant.label,
                    style: _IosTypography.secondary(isDark),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FileKindBadge extends StatelessWidget {
  const _FileKindBadge({required this.ext, required this.isDark});

  final String ext;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final c = _IosColors(isDark);
    final label = ext.replaceFirst('.', '').toUpperCase();
    return Container(
      width: 48,
      height: 48,
      decoration: ShapeDecoration(
        color: c.categoryBg,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label.isEmpty ? 'FILE' : label,
        style: _IosTypography.microLabel(isDark).copyWith(color: c.categoryFg),
      ),
    );
  }
}
