part of 'ordo_app.dart';

Future<bool> _confirmAndDeleteProposedFile({
  required BuildContext context,
  required OrdoController controller,
  required MoveOperation operation,
  int? knownSizeBytes,
}) async {
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;
  final c = _MacColors(isDark, reduceTransparency: reduceTransparency);
  final fileName = p.basename(operation.sourcePath);

  var resolvedSize = knownSizeBytes;
  if (resolvedSize == null) {
    try {
      final stat = await File(operation.sourcePath).stat();
      if (stat.type == FileSystemEntityType.file) {
        resolvedSize = stat.size;
      }
    } catch (_) {
      resolvedSize = null;
    }
  }
  if (!context.mounted) return false;

  final sizeSuffix = resolvedSize != null
      ? ' (${DesktopCleanerController.formatBytes(resolvedSize)})'
      : '';
  final confirmed = await GlassDialog.show<bool>(
    context: context,
    quality: reduceTransparency ? GlassQuality.minimal : null,
    settings: c.overlaySettings,
    title: 'Delete File?',
    message:
        'Permanently delete "$fileName"$sizeSuffix? Permanent deletion cannot be undone.',
    actions: [
      GlassDialogAction(
        label: 'Cancel',
        onPressed: () => Navigator.of(context).pop(false),
      ),
      GlassDialogAction(
        label: 'Delete',
        isDestructive: true,
        isPrimary: true,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );

  if (confirmed != true || !context.mounted) return false;

  return showDesktopOperationHud<bool>(
    context: context,
    appController: controller,
    activeTitle: 'Deleting...',
    initialTotal: 1,
    accentColor: c.destructiveRed,
    task: (_) => controller.deleteSingleProposedFile(operation.sourcePath),
    onResult: (ok, hud) {
      if (ok) {
        hud.markCompleted(
          title: 'Cleaned',
          subtitle: resolvedSize != null
              ? 'Freed ${DesktopCleanerController.formatBytes(resolvedSize)}'
              : 'Deleted $fileName',
        );
      } else {
        hud.markPartialError(
          title: 'Delete Failed',
          subtitle: controller.errorMessage ?? 'Could not delete $fileName',
        );
      }
    },
  );
}

void _showDesktopFileDetailsSheet({
  required BuildContext context,
  required OrdoController controller,
  required MoveOperation operation,
  required String targetDirectory,
}) {
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;

  GlassModalSheet.show<void>(
    context: context,
    detents: const {GlassSheetDetent.fitted},
    surfaceStyle: GlassSurfaceStyle.solid,
    expandedColor: const Color(0xFFF6F6F9),
    expandedDarkColor: const Color(0xFF1C1C1E),
    quality: reduceTransparency ? GlassQuality.minimal : null,
    builder: (sheetCtx) => DefaultTextStyle(
      style: _MacTypography.base(isDark),
      child: _DesktopFileDetailsSheetBody(
        controller: controller,
        operation: operation,
        targetDirectory: targetDirectory,
        onCloseSheet: () {
          if (sheetCtx.mounted) {
            Navigator.of(sheetCtx).pop();
          }
        },
      ),
    ),
  );
}

class _DesktopFileDetailsSheetBody extends StatefulWidget {
  const _DesktopFileDetailsSheetBody({
    required this.controller,
    required this.operation,
    required this.targetDirectory,
    required this.onCloseSheet,
  });

  final OrdoController controller;
  final MoveOperation operation;
  final String targetDirectory;
  final VoidCallback onCloseSheet;

  @override
  State<_DesktopFileDetailsSheetBody> createState() =>
      _DesktopFileDetailsSheetBodyState();
}

class _DesktopFileDetailsSheetBodyState
    extends State<_DesktopFileDetailsSheetBody> {
  FileStat? _fileStat;
  bool _loadingStat = true;
  String? _sha256Hash;
  bool _hashing = false;
  String? _hashError;

  @override
  void initState() {
    super.initState();
    _sha256Hash = widget.operation.fileHash;
    unawaited(_loadFileStat());
  }

  Future<void> _loadFileStat() async {
    try {
      final stat = await File(widget.operation.sourcePath).stat();
      if (!mounted) return;
      setState(() {
        _fileStat = stat.type == FileSystemEntityType.notFound ? null : stat;
        _loadingStat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingStat = false);
    }
  }

  Future<void> _calculateSha256() async {
    if (_hashing) return;
    setState(() {
      _hashing = true;
      _hashError = null;
    });
    final digest =
        await widget.controller.computeFileSha256(widget.operation.sourcePath);
    if (!mounted) return;
    setState(() {
      _hashing = false;
      if (digest == null) {
        _hashError = 'Unable to compute hash';
      } else {
        _sha256Hash = digest;
      }
    });
  }

  Future<void> _copyText(String text, String toastMessage) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    GlassToast.show(
      context,
      message: toastMessage,
      type: GlassToastType.info,
    );
  }

  Future<void> _handleDeleteFromSheet() async {
    final deleted = await _confirmAndDeleteProposedFile(
      context: context,
      controller: widget.controller,
      operation: widget.operation,
      knownSizeBytes: _fileStat?.size,
    );
    if (deleted && mounted) {
      widget.onCloseSheet();
    }
  }

  static String _formatExactBytes(int bytes) {
    final raw = bytes.toString();
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final reverseIndex = raw.length - i;
      if (i > 0 && reverseIndex % 3 == 0) {
        buf.write(',');
      }
      buf.write(raw[i]);
    }
    return '${buf.toString()} bytes';
  }

  static String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final month = months[local.month - 1];
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$month ${local.day}, ${local.year} at $hh:$mm:$ss';
  }

  static ({String label, IconData icon, Color color}) _kindMeta(String name) {
    final dot = name.lastIndexOf('.');
    final ext = (dot > 0 && dot < name.length - 1)
        ? name.substring(dot + 1).toLowerCase()
        : '';
    return switch (ext) {
      'pdf' => (
          label: 'PDF Document',
          icon: CupertinoIcons.doc_richtext,
          color: const Color(0xFFFF453A),
        ),
      'doc' || 'docx' || 'odt' || 'rtf' => (
          label: 'Word Document',
          icon: CupertinoIcons.doc_text_fill,
          color: _kMacBlue,
        ),
      'txt' || 'md' => (
          label: 'Plain Text Document',
          icon: CupertinoIcons.doc_plaintext,
          color: const Color(0xFF64D2FF),
        ),
      'xls' || 'xlsx' || 'csv' => (
          label: 'Spreadsheet',
          icon: CupertinoIcons.table_fill,
          color: const Color(0xFF30D158),
        ),
      'jpg' || 'jpeg' || 'png' || 'webp' || 'gif' || 'heic' || 'svg' => (
          label: '${ext.toUpperCase()} Image',
          icon: CupertinoIcons.photo_fill,
          color: const Color(0xFF30B0C7),
        ),
      'mp4' || 'mkv' || 'mov' || 'avi' || 'webm' => (
          label: '${ext.toUpperCase()} Video',
          icon: CupertinoIcons.film_fill,
          color: const Color(0xFFBF5AF2),
        ),
      'mp3' || 'wav' || 'flac' || 'ogg' || 'm4a' || 'aac' => (
          label: '${ext.toUpperCase()} Audio',
          icon: CupertinoIcons.music_note_2,
          color: const Color(0xFFFF375F),
        ),
      'zip' || 'tar' || 'gz' || 'rar' || '7z' || 'xz' => (
          label: '${ext.toUpperCase()} Archive',
          icon: CupertinoIcons.archivebox_fill,
          color: _kMacAmber,
        ),
      'deb' || 'rpm' || 'appimage' || 'flatpakref' || 'snap' || 'run' => (
          label: 'Linux Installer Package',
          icon: CupertinoIcons.cube_box_fill,
          color: _kMacAmber,
        ),
      'dart' || 'py' || 'js' || 'ts' || 'json' || 'yaml' || 'yml' || 'sql' => (
          label: '${ext.toUpperCase()} Source File',
          icon: CupertinoIcons.chevron_left_slash_chevron_right,
          color: const Color(0xFF5E5CE6),
        ),
      _ => (
          label: ext.isEmpty ? 'File' : '${ext.toUpperCase()} File',
          icon: CupertinoIcons.doc_fill,
          color: const Color(0xFF8E8E93),
        ),
    };
  }

  static String _formatPermissions(FileStat stat) {
    final permBits = stat.mode & 0x1FF;
    final ownerRead = (permBits & 0x100) != 0;
    final ownerWrite = (permBits & 0x80) != 0;
    final accessLabel = ownerWrite
        ? (ownerRead ? 'Read & Write' : 'Write Only')
        : (ownerRead ? 'Read Only' : 'No Access');
    final modeStr = stat.modeString();
    final octal = permBits.toRadixString(8).padLeft(4, '0');
    return '$accessLabel · $modeStr ($octal)';
  }

  @override
  Widget build(BuildContext context) {
    final op = widget.operation;
    final isDark = widget.controller.isDarkMode;
    final reduceTransparency = widget.controller.reduceTransparency;
    final c = _MacColors(isDark, reduceTransparency: reduceTransparency);

    final fileName = p.basename(op.sourcePath);
    final dot = fileName.lastIndexOf('.');
    final ext = (dot > 0 && dot < fileName.length - 1)
        ? '.${fileName.substring(dot + 1).toLowerCase()}'
        : '';
    final kind = _kindMeta(fileName);
    final stat = _fileStat;
    final sizeHuman = stat != null
        ? DesktopCleanerController.formatBytes(stat.size)
        : null;

    final isSkip = op.action == OperationAction.skip;
    final isDuplicate = op.action == OperationAction.moveDuplicate;
    final isArchive = op.action == OperationAction.archive;
    final plannedRel = isSkip
        ? 'No move (skipped)'
        : p.relative(op.destinationPath, from: widget.targetDirectory);
    final (badgeBg, badgeFg) = isDuplicate
        ? (c.duplicateBg, c.duplicateFg)
        : isSkip
            ? (c.skipBg, c.skipFg)
            : isArchive
                ? (c.archiveBg, c.archiveFg)
                : (c.categoryBg, c.categoryFg);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.84,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: kind.color.withValues(alpha: isDark ? 0.18 : 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(kind.icon, size: 24, color: kind.color),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        fileName,
                        style: _MacTypography.title(isDark),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sizeHuman != null
                            ? '${kind.label} · $sizeHuman'
                            : kind.label,
                        style: _MacTypography.secondary(isDark).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _MacCircleIconButton(
                  icon: CupertinoIcons.xmark,
                  isDark: isDark,
                  onPressed: widget.onCloseSheet,
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: c.hairlineDivider),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
              child: GlassGroupedSection(
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.cardSurface,
                margin: EdgeInsets.zero,
                children: [
                  _DetailRowTile(
                    label: 'Kind',
                    isDark: isDark,
                    value: Text(
                      ext.isEmpty ? kind.label : '${kind.label} ($ext)',
                      style: _MacTypography.body(isDark),
                    ),
                  ),
                  _DetailRowTile(
                    label: 'Size',
                    isDark: isDark,
                    value: _loadingStat
                        ? Row(
                            children: [
                              CupertinoActivityIndicator(
                                radius: 7,
                                color: c.secondaryText,
                              ),
                              const SizedBox(width: 8),
                              Text('Reading...',
                                  style: _MacTypography.secondary(isDark)),
                            ],
                          )
                        : Text(
                            stat != null
                                ? '${DesktopCleanerController.formatBytes(stat.size)} (${_formatExactBytes(stat.size)})'
                                : 'Unavailable',
                            style: _MacTypography.body(isDark).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                  ),
                  _DetailRowTile(
                    label: 'Location',
                    isDark: isDark,
                    value: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SelectableText(
                            op.sourcePath,
                            style: _MacTypography.mono(isDark, fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _MacCircleIconButton(
                          icon: CupertinoIcons.doc_on_clipboard,
                          isDark: isDark,
                          onPressed: () =>
                              _copyText(op.sourcePath, 'Path copied'),
                        ),
                      ],
                    ),
                  ),
                  _DetailRowTile(
                    label: 'Planned Move',
                    isDark: isDark,
                    value: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                plannedRel,
                                style:
                                    _MacTypography.mono(isDark, fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _MutedPill(
                              label: isDuplicate
                                  ? 'Duplicate'
                                  : isSkip
                                      ? 'Skipped'
                                      : op.category,
                              bgColor: badgeBg,
                              fgColor: badgeFg,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          op.reason,
                          style: _MacTypography.secondary(isDark),
                        ),
                      ],
                    ),
                  ),
                  _DetailRowTile(
                    label: 'Modified',
                    isDark: isDark,
                    value: Text(
                      _loadingStat
                          ? 'Loading...'
                          : (stat != null
                              ? _formatTimestamp(stat.modified)
                              : 'Unavailable'),
                      style: _MacTypography.body(isDark).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  _DetailRowTile(
                    label: 'Changed / Accessed',
                    isDark: isDark,
                    value: _loadingStat
                        ? Text('Loading...',
                            style: _MacTypography.secondary(isDark))
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                stat != null
                                    ? 'Changed: ${_formatTimestamp(stat.changed)}'
                                    : 'Changed: Unavailable',
                                style: _MacTypography.secondary(isDark)
                                    .copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                stat != null
                                    ? 'Accessed: ${_formatTimestamp(stat.accessed)}'
                                    : 'Accessed: Unavailable',
                                style: _MacTypography.secondary(isDark)
                                    .copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                  _DetailRowTile(
                    label: 'Permissions',
                    isDark: isDark,
                    value: Text(
                      _loadingStat
                          ? 'Loading...'
                          : (stat != null
                              ? _formatPermissions(stat)
                              : 'Unavailable'),
                      style: _MacTypography.mono(isDark, fontSize: 12),
                    ),
                  ),
                  _DetailRowTile(
                    label: 'SHA-256 Hash',
                    isDark: isDark,
                    value: _sha256Hash != null
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: SelectableText(
                                  _sha256Hash!,
                                  style: _MacTypography.mono(
                                    isDark,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _MacCircleIconButton(
                                icon: CupertinoIcons.doc_on_clipboard,
                                isDark: isDark,
                                onPressed: () =>
                                    _copyText(_sha256Hash!, 'SHA-256 copied'),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              GlassButton.custom(
                                onTap: _calculateSha256,
                                enabled: !_hashing,
                                surfaceStyle: GlassSurfaceStyle.solid,
                                color: c.inputFill,
                                size: GlassButtonSize.small,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_hashing) ...[
                                      CupertinoActivityIndicator(
                                        radius: 6,
                                        color: c.primaryText,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Text(
                                      _hashing
                                          ? 'Computing...'
                                          : 'Calculate SHA-256',
                                      style: _MacTypography.button(isDark)
                                          .copyWith(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              if (_hashError != null) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _hashError!,
                                    style: _MacTypography.secondary(isDark)
                                        .copyWith(color: c.destructiveRed),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, thickness: 1, color: c.hairlineDivider),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: GlassButton.custom(
                      onTap: () => _copyText(op.sourcePath, 'Path copied'),
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      shape: const LiquidRoundedSuperellipse(borderRadius: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            CupertinoIcons.doc_on_clipboard,
                            size: 14,
                            color: c.iconPrimary,
                          ),
                          const SizedBox(width: 6),
                          Text('Copy Path', style: _MacTypography.button(isDark)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: GlassButton.custom(
                      onTap: () async {
                        final ok = await widget.controller
                            .revealInFileManager(op.sourcePath);
                        if (!ok && context.mounted) {
                          GlassToast.show(
                            context,
                            message: 'Could not open file manager',
                            type: GlassToastType.warning,
                          );
                        }
                      },
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.inputFill,
                      shape: const LiquidRoundedSuperellipse(borderRadius: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            CupertinoIcons.folder_open,
                            size: 14,
                            color: c.iconPrimary,
                          ),
                          const SizedBox(width: 6),
                          Text('Reveal', style: _MacTypography.button(isDark)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: GlassButton.custom(
                      onTap: _handleDeleteFromSheet,
                      surfaceStyle: GlassSurfaceStyle.solid,
                      color: c.destructiveRed.withValues(
                        alpha: isDark ? 0.22 : 0.14,
                      ),
                      shape: const LiquidRoundedSuperellipse(borderRadius: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            CupertinoIcons.trash,
                            size: 14,
                            color: c.destructiveRed,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Delete File',
                            style: _MacTypography.button(
                              isDark,
                              color: c.destructiveRed,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRowTile extends StatelessWidget {
  const _DetailRowTile({
    required this.label,
    required this.isDark,
    required this.value,
  });

  final String label;
  final bool isDark;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 142,
            child: Text(
              label,
              style: _MacTypography.secondary(isDark).copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: value),
        ],
      ),
    );
  }
}
