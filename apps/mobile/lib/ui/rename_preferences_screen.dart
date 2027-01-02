part of 'ordo_mobile_app.dart';

Future<void> openRenamePreferencesScreen({
  required BuildContext context,
  required MobileController controller,
}) async {
  HapticFeedback.selectionClick();
  await Navigator.of(context).push<void>(
    CupertinoPageRoute(
      builder: (_) => _RenamePreferencesScreen(controller: controller),
    ),
  );
}

Future<void> showRenameHistorySheet({
  required BuildContext context,
  required MobileController controller,
}) async {
  HapticFeedback.selectionClick();
  await controller.smartRename.refreshHistory();
  if (!context.mounted) return;

  await GlassModalSheet.show<void>(
    context: context,
    detents: const {GlassSheetDetent.fitted},
    surfaceStyle: GlassSurfaceStyle.solid,
    expandedColor: const Color(0xFFF6F6F9),
    expandedDarkColor: const Color(0xFF1C1C1E),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: DefaultTextStyle(
        style: _IosTypography.base(controller.isDarkMode),
        child: _RenameHistorySheetBody(controller: controller),
      ),
    ),
  );
}

class _RenamePreferencesScreen extends StatefulWidget {
  const _RenamePreferencesScreen({required this.controller});

  final MobileController controller;

  @override
  State<_RenamePreferencesScreen> createState() =>
      _RenamePreferencesScreenState();
}

class _RenamePreferencesScreenState extends State<_RenamePreferencesScreen> {
  late TextEditingController _templateCtrl;

  @override
  void initState() {
    super.initState();
    _templateCtrl = TextEditingController(
      text: widget.controller.smartRename.preferences.customTemplate,
    );
  }

  @override
  void dispose() {
    _templateCtrl.dispose();
    super.dispose();
  }

  void _appendTemplateToken(String token) {
    final sr = widget.controller.smartRename;
    final current = _templateCtrl.text.trim();
    final updated = current.isEmpty ? token : '${current}_$token';
    _templateCtrl.text = updated;
    unawaited(
      sr.updatePreferences(sr.preferences.copyWith(customTemplate: updated)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.controller.smartRename]),
      builder: (context, _) {
        final isDark = widget.controller.isDarkMode;
        final reduceTransparency = widget.controller.reduceTransparency;
        final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
        final sr = widget.controller.smartRename;
        final prefs = sr.preferences;
        final liveExample = sr.previewExample();
        final bottomPad = MediaQuery.paddingOf(context).bottom + 24;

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
                          Text(
                            'Naming Preferences',
                            style: _IosTypography.title(isDark),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: EdgeInsets.fromLTRB(16, 6, 16, bottomPad),
                        children: [
                          Text(
                            'LIVE EXAMPLE PREVIEW',
                            style: _IosTypography.microLabel(isDark),
                          ),
                          const SizedBox(height: 8),
                          _IosGroupedCard(
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Document (1).pdf →',
                                  style: _IosTypography.secondary(isDark),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  liveExample,
                                  style: _IosTypography.mono(
                                    isDark,
                                    fontSize: 13.5,
                                    color: c.accentBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          Text(
                            'STYLE & FORMAT',
                            style: _IosTypography.microLabel(isDark),
                          ),
                          const SizedBox(height: 8),
                          GlassGroupedSection(
                            surfaceStyle: GlassSurfaceStyle.solid,
                            color: c.cardSurface,
                            margin: EdgeInsets.zero,
                            children: [
                              GlassListTile(
                                title: Text(
                                  'Naming Style',
                                  style: _IosTypography.body(isDark),
                                ),
                                subtitle: Text(
                                  prefs.namingStyle.example,
                                  style: _IosTypography.secondary(isDark),
                                ),
                                trailing: _IosPullDownButton<NamingStyle>(
                                  isDark: isDark,
                                  reduceTransparency: reduceTransparency,
                                  insideSolidCard: true,
                                  icon: CupertinoIcons.textformat,
                                  label: prefs.namingStyle.label,
                                  selectedValue: prefs.namingStyle,
                                  menuWidth: 250,
                                  options: [
                                    for (final style in NamingStyle.values)
                                      _PullDownOption(
                                        value: style,
                                        label: style.label,
                                      ),
                                  ],
                                  onSelected: (v) => sr.updatePreferences(
                                    prefs.copyWith(namingStyle: v),
                                  ),
                                ),
                              ),
                              GlassListTile(
                                title: Text(
                                  'Date Format',
                                  style: _IosTypography.body(isDark),
                                ),
                                trailing: _IosPullDownButton<DateFormatPreference>(
                                  isDark: isDark,
                                  reduceTransparency: reduceTransparency,
                                  insideSolidCard: true,
                                  icon: CupertinoIcons.calendar,
                                  label: prefs.dateFormat.label,
                                  selectedValue: prefs.dateFormat,
                                  menuWidth: 190,
                                  options: [
                                    for (final df in DateFormatPreference.values)
                                      _PullDownOption(value: df, label: df.label),
                                  ],
                                  onSelected: (v) => sr.updatePreferences(
                                    prefs.copyWith(dateFormat: v),
                                  ),
                                ),
                              ),
                              GlassListTile(
                                title: Text(
                                  'Separator',
                                  style: _IosTypography.body(isDark),
                                ),
                                trailing: _IosPullDownButton<SeparatorStyle>(
                                  isDark: isDark,
                                  reduceTransparency: reduceTransparency,
                                  insideSolidCard: true,
                                  icon: CupertinoIcons.minus,
                                  label: prefs.separator.label,
                                  selectedValue: prefs.separator,
                                  menuWidth: 190,
                                  options: [
                                    for (final s in SeparatorStyle.values)
                                      _PullDownOption(value: s, label: s.label),
                                  ],
                                  onSelected: (v) => sr.updatePreferences(
                                    prefs.copyWith(separator: v),
                                  ),
                                ),
                              ),
                              GlassListTile(
                                title: Text(
                                  'Capitalization',
                                  style: _IosTypography.body(isDark),
                                ),
                                trailing: _IosPullDownButton<CapitalizationStyle>(
                                  isDark: isDark,
                                  reduceTransparency: reduceTransparency,
                                  insideSolidCard: true,
                                  icon: CupertinoIcons.textformat_abc,
                                  label: prefs.capitalization.label,
                                  selectedValue: prefs.capitalization,
                                  menuWidth: 190,
                                  options: [
                                    for (final cap in CapitalizationStyle.values)
                                      _PullDownOption(
                                        value: cap,
                                        label: cap.label,
                                      ),
                                  ],
                                  onSelected: (v) => sr.updatePreferences(
                                    prefs.copyWith(capitalization: v),
                                  ),
                                ),
                              ),
                              GlassListTile(
                                title: Text(
                                  'Max Filename Length',
                                  style: _IosTypography.body(isDark),
                                ),
                                trailing: _IosPullDownButton<int>(
                                  isDark: isDark,
                                  reduceTransparency: reduceTransparency,
                                  insideSolidCard: true,
                                  icon: CupertinoIcons.resize_h,
                                  label: '${prefs.maxLength} chars',
                                  selectedValue: prefs.maxLength,
                                  menuWidth: 160,
                                  options: const [
                                    _PullDownOption(value: 32, label: '32 chars'),
                                    _PullDownOption(value: 48, label: '48 chars'),
                                    _PullDownOption(value: 64, label: '64 chars'),
                                    _PullDownOption(value: 80, label: '80 chars'),
                                  ],
                                  onSelected: (v) => sr.updatePreferences(
                                    prefs.copyWith(maxLength: v),
                                  ),
                                ),
                              ),
                              GlassListTile(
                                title: Text(
                                  'Include Category Prefix',
                                  style: _IosTypography.body(isDark),
                                ),
                                subtitle: Text(
                                  'Prepend domain (e.g. Finance, Education)',
                                  style: _IosTypography.secondary(isDark),
                                ),
                                trailing: GlassSwitch(
                                  value: prefs.includeCategory,
                                  onChanged: (v) {
                                    HapticFeedback.selectionClick();
                                    sr.updatePreferences(
                                      prefs.copyWith(includeCategory: v),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),

                          if (prefs.namingStyle == NamingStyle.customTemplate) ...[
                            const SizedBox(height: 18),
                            Text(
                              'CUSTOM TEMPLATE',
                              style: _IosTypography.microLabel(isDark),
                            ),
                            const SizedBox(height: 8),
                            _IosGroupedCard(
                              isDark: isDark,
                              reduceTransparency: reduceTransparency,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  CupertinoTextField(
                                    controller: _templateCtrl,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.inputFill,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    style: _IosTypography.mono(isDark),
                                    onChanged: (v) => sr.updatePreferences(
                                      prefs.copyWith(customTemplate: v),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final tok in const [
                                        '{category}',
                                        '{entity}',
                                        '{subject}',
                                        '{type}',
                                        '{date}',
                                      ])
                                        GestureDetector(
                                          onTap: () =>
                                              _appendTemplateToken(tok),
                                          child: _MutedPill(
                                            label: tok,
                                            bgColor: c.categoryBg,
                                            fgColor: c.categoryFg,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 18),
                          Text(
                            'PERSONALIZED NAMING',
                            style: _IosTypography.microLabel(isDark),
                          ),
                          const SizedBox(height: 8),
                          _IosGroupedCard(
                            isDark: isDark,
                            reduceTransparency: reduceTransparency,
                            child: Column(
                              children: [
                                GlassListTile(
                                  title: Text(
                                    'Learn From Your Edits',
                                    style: _IosTypography.body(isDark),
                                  ),
                                  subtitle: Text(
                                    'Remembers consistent abbreviations locally on-device (never personal info)',
                                    style: _IosTypography.secondary(isDark),
                                  ),
                                  trailing: GlassSwitch(
                                    value: sr.personalizationEnabled,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      sr.setPersonalizationEnabled(v);
                                    },
                                  ),
                                ),
                                for (final rule in sr.personalizationRules)
                                  GlassListTile(
                                    title: Text(
                                      '${rule.sourcePhrase} -> ${rule.preferredToken}',
                                      style: _IosTypography.body(isDark),
                                    ),
                                    subtitle: Text(
                                      rule.isPinned
                                          ? 'Custom rule'
                                          : 'Learned from ${rule.hitCount} edits',
                                      style: _IosTypography.secondary(isDark),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _IosCircleIconButton(
                                          icon: CupertinoIcons.pencil,
                                          isDark: isDark,
                                          onPressed: () => _openRuleDialog(
                                            context,
                                            existing: rule,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        _IosCircleIconButton(
                                          icon: CupertinoIcons.trash,
                                          isDark: isDark,
                                          isDestructive: true,
                                          onPressed: () {
                                            HapticFeedback.selectionClick();
                                            sr.deletePersonalizationRule(rule.id);
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                GlassListTile(
                                  title: Text(
                                    'Add Naming Shortcut',
                                    style: _IosTypography.body(isDark).copyWith(
                                      color: c.accentBlue,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'e.g. Operating Systems -> OS',
                                    style: _IosTypography.secondary(isDark),
                                  ),
                                  trailing: Icon(
                                    CupertinoIcons.plus_circle_fill,
                                    size: 20,
                                    color: c.accentBlue,
                                  ),
                                  onTap: () => _openRuleDialog(context),
                                ),
                                if (sr.personalizationRules.isNotEmpty)
                                  GlassListTile(
                                    title: Text(
                                      'Reset Learned Rules',
                                      style: _IosTypography.body(isDark)
                                          .copyWith(color: c.destructiveRed),
                                    ),
                                    onTap: () async {
                                      HapticFeedback.selectionClick();
                                      await sr.clearPersonalizationRules();
                                      if (context.mounted) {
                                        GlassToast.show(
                                          context,
                                          message: 'Cleared personalized rules',
                                          type: GlassToastType.info,
                                        );
                                      }
                                    },
                                  ),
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
          ],
        );
      },
    );
  }

  Future<void> _openRuleDialog(
    BuildContext context, {
    PersonalizationRule? existing,
  }) async {
    final sr = widget.controller.smartRename;
    final srcCtrl = TextEditingController(text: existing?.sourcePhrase ?? '');
    final dstCtrl =
        TextEditingController(text: existing?.preferredToken ?? '');
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);

    await GlassDialog.show<void>(
      context: context,
      quality: reduceTransparency ? GlassQuality.minimal : null,
      settings: c.overlaySettings,
      title: existing == null ? 'Add Naming Shortcut' : 'Edit Naming Shortcut',
      content: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GlassTextField(
              controller: srcCtrl,
              placeholder: 'Replace phrase (e.g. Operating Systems)',
              surfaceStyle: GlassSurfaceStyle.solid,
              color: c.inputFill,
              textStyle: _IosTypography.body(isDark),
              placeholderStyle: _IosTypography.secondary(isDark),
            ),
            const SizedBox(height: 10),
            GlassTextField(
              controller: dstCtrl,
              placeholder: 'Preferred short token (e.g. OS)',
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
          onPressed: () async {
            final ok = existing == null
                ? await sr.addManualPersonalizationRule(
                    sourcePhrase: srcCtrl.text,
                    preferredToken: dstCtrl.text,
                  )
                : await sr.updatePersonalizationRule(
                    id: existing.id,
                    sourcePhrase: srcCtrl.text,
                    preferredToken: dstCtrl.text,
                  );
            if (!context.mounted) return;
            Navigator.of(context).pop();
            if (!ok) {
              GlassToast.show(
                context,
                message: 'Use safe non-personal words (2+ chars)',
                type: GlassToastType.warning,
              );
            }
          },
        ),
      ],
    ).whenComplete(() {
      srcCtrl.dispose();
      dstCtrl.dispose();
    });
  }
}

class _RenameHistorySheetBody extends StatelessWidget {
  const _RenameHistorySheetBody({required this.controller});

  final MobileController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller.smartRename,
      builder: (context, _) {
        final isDark = controller.isDarkMode;
        final c = _IosColors(
          isDark,
          reduceTransparency: controller.reduceTransparency,
        );
        final sr = controller.smartRename;
        final batches = sr.historyBatches;
        final maxH = MediaQuery.sizeOf(context).height * 0.82;

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Rename History & Undo',
                      style: _IosTypography.title(isDark),
                    ),
                    const Spacer(),
                    _IosCircleIconButton(
                      icon: CupertinoIcons.xmark,
                      isDark: isDark,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (batches.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'No smart renames recorded yet.',
                        style: _IosTypography.secondary(isDark),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: batches.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) {
                        final b = batches[i];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: c.inputFill,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: c.cardBorder, width: 0.75),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${CleanerController.pluralize(b.operations.length, 'file')} · ${b.undone ? 'Undone' : 'Active'}',
                                      style: _IosTypography.body(isDark),
                                    ),
                                  ),
                                  if (b.canUndo)
                                    GestureDetector(
                                      onTap: () async {
                                        HapticFeedback.mediumImpact();
                                        final res = await sr.undoBatch(b.batchId);
                                        if (context.mounted) {
                                          GlassToast.show(
                                            context,
                                            message:
                                                'Restored ${CleanerController.pluralize(res.restoredCount, 'file')}',
                                            type: res.failedCount == 0
                                                ? GlassToastType.info
                                                : GlassToastType.warning,
                                          );
                                        }
                                      },
                                      child: _MutedPill(
                                        label: 'Undo Batch',
                                        bgColor: c.offlineBg,
                                        fgColor: c.offlineFg,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              for (final op in b.operations.take(5)) ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            op.targetFileName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: _IosTypography.body(isDark),
                                          ),
                                          Text(
                                            'was ${op.originalFileName}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: _IosTypography.mono(
                                              isDark,
                                              fontSize: 11,
                                              color: c.secondaryText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (op.status ==
                                        RenameOperationStatus.completed)
                                      _IosCircleIconButton(
                                        icon: CupertinoIcons.arrow_uturn_left,
                                        isDark: isDark,
                                        onPressed: () async {
                                          HapticFeedback.selectionClick();
                                          final res = await sr
                                              .undoSingleOperation(
                                            b.batchId,
                                            op.operationId,
                                          );
                                          if (context.mounted) {
                                            GlassToast.show(
                                              context,
                                              message: res.success
                                                  ? 'Restored ${res.originalFileName}'
                                                  : (res.errorMessage ??
                                                      'Could not undo'),
                                              type: res.success
                                                  ? GlassToastType.info
                                                  : GlassToastType.warning,
                                            );
                                          }
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                              ],
                              if (b.operations.length > 5)
                                Text(
                                  '+ ${b.operations.length - 5} more in batch',
                                  style: _IosTypography.secondary(isDark),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
