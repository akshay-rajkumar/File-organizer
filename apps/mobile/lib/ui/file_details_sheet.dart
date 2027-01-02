part of 'ordo_mobile_app.dart';

Future<bool> _confirmAndDeleteProposedFile({
  required BuildContext context,
  required MobileController controller,
  required MoveOperation operation,
  int? knownSizeBytes,
}) async {
  final isDark = controller.isDarkMode;
  final reduceTransparency = controller.reduceTransparency;
  final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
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
      ? ' (${CleanerController.formatBytes(resolvedSize)})'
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

  return showIosOperationHud<bool>(
    context: context,
    appController: controller,
    activeTitle: 'Deleting...',
    initialTotal: 1,
    accentColor: c.destructiveRed,
    task: (_) => controller.deleteSingleProposedFile(
      operation.sourcePath,
    ),
    onResult: (ok, hud) {
      if (ok) {
        hud.markCompleted(
          title: 'Cleaned',
          subtitle: resolvedSize != null
              ? 'Freed ${CleanerController.formatBytes(resolvedSize)}'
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

void _showFileDetailsSheet({
  required BuildContext context,
  required MobileController controller,
  required MoveOperation operation,
  required String targetDirectory,
  VoidCallback? onDeleted,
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
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: DefaultTextStyle(
        style: _IosTypography.base(isDark),
        child: _FileDetailsSheetBody(
          controller: controller,
          operation: operation,
          targetDirectory: targetDirectory,
          onDeleted: onDeleted,
          onCloseSheet: () {
            if (sheetCtx.mounted) {
              Navigator.of(sheetCtx).pop();
            }
          },
        ),
      ),
    ),
  );
}

class _FileDetailsSheetBody extends StatefulWidget {
  const _FileDetailsSheetBody({
    required this.controller,
    required this.operation,
    required this.targetDirectory,
    required this.onCloseSheet,
    this.onDeleted,
  });

  final MobileController controller;
  final MoveOperation operation;
  final String targetDirectory;
  final VoidCallback onCloseSheet;
  final VoidCallback? onDeleted;

  @override
  State<_FileDetailsSheetBody> createState() => _FileDetailsSheetBodyState();
}

class _FileDetailsSheetBodyState extends State<_FileDetailsSheetBody> {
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
    HapticFeedback.selectionClick();
    setState(() {
      _hashing = true;
      _hashError = null;
    });
    try {
      final hash = await widget.controller
          .computeFileSha256(widget.operation.sourcePath);
      if (!mounted) return;
      setState(() {
        _sha256Hash = hash;
        _hashError = hash == null ? 'Unavailable' : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _hashError = 'Calculation failed');
    } finally {
      if (mounted) {
        setState(() => _hashing = false);
      }
    }
  }

  void _copyValue(String text, String toastMessage) {
    HapticFeedback.selectionClick();
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    GlassToast.show(
      context,
      message: toastMessage,
      type: GlassToastType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final op = widget.operation;
    final isDark = ctrl.isDarkMode;
    final reduceTransparency = ctrl.reduceTransparency;
    final c = _IosColors(isDark, reduceTransparency: reduceTransparency);
    final fileName = p.basename(op.sourcePath);
    final ext = p.extension(op.sourcePath).replaceFirst('.', '').toLowerCase();
    final kindInfo = _FileKindMeta.fromExtension(ext);
    final stat = _fileStat;
    final sizeBytes = stat?.size;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    final relDest =
        p.relative(op.destinationPath, from: widget.targetDirectory);
    final isDup = op.action == OperationAction.moveDuplicate;
    final isArchive = op.action == OperationAction.archive;
    final pillLabel = isDup
        ? 'Duplicate'
        : (isArchive ? 'Archive' : op.category);
    final (pillBg, pillFg) = isDup
        ? (c.duplicateBg, c.duplicateFg)
        : isArchive
            ? (c.archiveBg, c.archiveFg)
            : (c.categoryBg, c.categoryFg);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Summary Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: ShapeDecoration(
                    color: kindInfo.color,
                    shape: ContinuousRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: Icon(kindInfo.icon, size: 22, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        fileName,
                        style: _IosTypography.title(isDark)
                            .copyWith(fontSize: 17, height: 1.25),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _loadingStat
                            ? '${kindInfo.label} · Reading size...'
                            : sizeBytes != null
                                ? '${kindInfo.label} · ${CleanerController.formatBytes(sizeBytes)}'
                                : kindInfo.label,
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
                  onPressed: widget.onCloseSheet,
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Grouped Details Card
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: GlassGroupedSection(
                  surfaceStyle: GlassSurfaceStyle.solid,
                  color: c.inputFill,
                  margin: EdgeInsets.zero,
                  children: [
                    _DetailRowTile(
                      label: 'Kind',
                      value: ext.isEmpty
                          ? kindInfo.label
                          : '${kindInfo.label} (.$ext)',
                      isDark: isDark,
                    ),
                    _DetailRowTile(
                      label: 'Size',
                      value: _loadingStat
                          ? 'Calculating...'
                          : sizeBytes != null
                              ? '${CleanerController.formatBytes(sizeBytes)} (${_formatWithCommas(sizeBytes)} bytes)'
                              : 'Unavailable',
                      isDark: isDark,
                      tabular: true,
                    ),
                    _DetailCopyableTile(
                      label: 'Location',
                      value: op.sourcePath,
                      isDark: isDark,
                      mono: true,
                      onCopy: () => _copyValue(op.sourcePath, 'Path copied'),
                    ),
                    GlassListTile(
                      title: Text(
                        'Planned Move',
                        style: _IosTypography.secondary(isDark)
                            .copyWith(fontSize: 12),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _MutedPill(
                                  label: pillLabel,
                                  bgColor: pillBg,
                                  fgColor: pillFg,
                                ),
                                if (op.usedAi)
                                  _MutedPill(
                                    label: 'AI',
                                    bgColor: c.aiBg,
                                    fgColor: c.aiFg,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '→ $relDest',
                              style: _IosTypography.mono(isDark, fontSize: 12),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              op.reason,
                              style: _IosTypography.secondary(isDark),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _DetailRowTile(
                      label: 'Modified',
                      value: stat != null
                          ? _formatDateTime(stat.modified)
                          : (_loadingStat ? 'Loading...' : 'Unavailable'),
                      isDark: isDark,
                      tabular: true,
                    ),
                    _DetailRowTile(
                      label: 'Changed / Accessed',
                      value: stat != null
                          ? 'Changed: ${_formatDateTime(stat.changed)}\nAccessed: ${_formatDateTime(stat.accessed)}'
                          : (_loadingStat ? 'Loading...' : 'Unavailable'),
                      isDark: isDark,
                      tabular: true,
                    ),
                    _DetailRowTile(
                      label: 'Permissions',
                      value: stat != null
                          ? _formatPermissions(stat)
                          : (_loadingStat ? 'Loading...' : 'Unavailable'),
                      isDark: isDark,
                      mono: stat != null,
                    ),
                    GlassListTile(
                      title: Text(
                        'SHA-256 Hash',
                        style: _IosTypography.secondary(isDark)
                            .copyWith(fontSize: 12),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: _sha256Hash != null
                            ? SelectableText(
                                _sha256Hash!,
                                style: _IosTypography.mono(
                                  isDark,
                                  fontSize: 11.5,
                                ),
                              )
                            : Text(
                                _hashError ??
                                    (_hashing
                                        ? 'Computing SHA-256 in isolate...'
                                        : 'Not computed yet'),
                                style: _IosTypography.secondary(isDark),
                              ),
                      ),
                      trailing: _sha256Hash != null
                          ? _IosCircleIconButton(
                              icon: CupertinoIcons.doc_on_doc,
                              isDark: isDark,
                              onPressed: () =>
                                  _copyValue(_sha256Hash!, 'SHA-256 copied'),
                            )
                          : (_hashing
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: CupertinoActivityIndicator(radius: 9),
                                )
                              : GlassButton.custom(
                                  onTap: _calculateSha256,
                                  surfaceStyle: GlassSurfaceStyle.solid,
                                  color: c.cardSurface,
                                  size: GlassButtonSize.small,
                                  shape: const LiquidRoundedSuperellipse(
                                    borderRadius: 1000,
                                  ),
                                  child: Text(
                                    'Calculate SHA-256',
                                    style: _IosTypography.button(
                                      isDark,
                                      fontSize: 12,
                                      color: c.accentBlue,
                                    ),
                                  ),
                                )),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Bottom Action Row
            if (SmartRenameRuleCatalog.isSupportedExtension(ext) &&
                stat != null) ...[
              GlassButton.custom(
                onTap: () {
                  HapticFeedback.selectionClick();
                  showSmartRenameSheet(
                    context: context,
                    controller: ctrl,
                    sourcePath: op.sourcePath,
                  ).then((renamed) {
                    if (renamed && context.mounted) {
                      widget.onCloseSheet();
                    }
                  });
                },
                height: 48,
                useOwnLayer: false,
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.aiBg,
                shape: const LiquidRoundedSuperellipse(borderRadius: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      CupertinoIcons.wand_stars,
                      size: 16,
                      color: c.aiFg,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Smart Rename',
                      style: _IosTypography.button(
                        isDark,
                        fontSize: 14.5,
                        color: c.aiFg,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if ((AppMediaScanner.isImagePath(op.sourcePath) ||
                    AppMediaScanner.isVideoPath(op.sourcePath)) &&
                stat != null) ...[
              GlassButton.custom(
                onTap: () {
                  HapticFeedback.selectionClick();
                  showCompressionOptionsSheet(
                    context: context,
                    controller: ctrl,
                    cleaner: ctrl.cleaner,
                    items: [
                      CleanableItem(
                        path: op.sourcePath,
                        name: fileName,
                        sizeBytes: stat.size,
                        modifiedAt: stat.modified.toUtc(),
                        category: CleanCategory.largeFiles,
                        reason: op.reason,
                      ),
                    ],
                    onCompressed: () => unawaited(_loadFileStat()),
                  );
                },
                height: 48,
                useOwnLayer: false,
                surfaceStyle: GlassSurfaceStyle.solid,
                color: c.accentBlue.withValues(alpha: 0.14),
                shape: const LiquidRoundedSuperellipse(borderRadius: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      CupertinoIcons.arrow_down_right_arrow_up_left,
                      size: 16,
                      color: c.accentBlue,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Compress Media',
                      style: _IosTypography.button(
                        isDark,
                        fontSize: 14.5,
                        color: c.accentBlue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: GlassButton.custom(
                    onTap: () => _copyValue(op.sourcePath, 'Path copied'),
                    height: 48,
                    useOwnLayer: false,
                    surfaceStyle: GlassSurfaceStyle.solid,
                    color: c.inputFill,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.doc_on_doc,
                          size: 16,
                          color: c.primaryText,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Copy Path',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.button(isDark, fontSize: 14.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GlassButton.custom(
                    onTap: () async {
                      HapticFeedback.selectionClick();
                      final deleted = await _confirmAndDeleteProposedFile(
                        context: context,
                        controller: ctrl,
                        operation: op,
                        knownSizeBytes: sizeBytes,
                      );
                      if (deleted) {
                        widget.onDeleted?.call();
                        widget.onCloseSheet();
                      }
                    },
                    height: 48,
                    useOwnLayer: false,
                    surfaceStyle: GlassSurfaceStyle.solid,
                    style: GlassButtonStyle.prominent,
                    tintColor: c.destructiveRed,
                    color: c.destructiveRed,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          CupertinoIcons.trash_fill,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Delete File',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _IosTypography.button(
                              isDark,
                              fontSize: 14.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRowTile extends StatelessWidget {
  const _DetailRowTile({
    required this.label,
    required this.value,
    required this.isDark,
    this.mono = false,
    this.tabular = false,
  });

  final String label;
  final String value;
  final bool isDark;
  final bool mono;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final baseStyle = mono
        ? _IosTypography.mono(isDark, fontSize: 12.5)
        : _IosTypography.body(isDark).copyWith(
            fontSize: 13.5,
            fontFeatures:
                tabular ? const [FontFeature.tabularFigures()] : null,
          );
    return GlassListTile(
      title: Text(
        label,
        style: _IosTypography.secondary(isDark).copyWith(fontSize: 12),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(value, style: baseStyle),
      ),
    );
  }
}

class _DetailCopyableTile extends StatelessWidget {
  const _DetailCopyableTile({
    required this.label,
    required this.value,
    required this.isDark,
    required this.onCopy,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool isDark;
  final VoidCallback onCopy;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return GlassListTile(
      title: Text(
        label,
        style: _IosTypography.secondary(isDark).copyWith(fontSize: 12),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: SelectableText(
          value,
          style: mono
              ? _IosTypography.mono(isDark, fontSize: 12)
              : _IosTypography.body(isDark).copyWith(fontSize: 13.5),
        ),
      ),
      trailing: _IosCircleIconButton(
        icon: CupertinoIcons.doc_on_doc,
        isDark: isDark,
        onPressed: onCopy,
      ),
    );
  }
}

class _FileKindMeta {
  const _FileKindMeta({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  static _FileKindMeta fromExtension(String ext) {
    switch (ext) {
      case 'pdf':
        return const _FileKindMeta(
          label: 'PDF Document',
          icon: CupertinoIcons.doc_richtext,
          color: Color(0xFFFF453A),
        );
      case 'doc':
      case 'docx':
      case 'odt':
      case 'rtf':
        return const _FileKindMeta(
          label: 'Word Document',
          icon: CupertinoIcons.doc_text_fill,
          color: Color(0xFF0A84FF),
        );
      case 'txt':
      case 'md':
      case 'log':
        return const _FileKindMeta(
          label: 'Plain Text Document',
          icon: CupertinoIcons.doc_plaintext,
          color: Color(0xFF30B0C7),
        );
      case 'csv':
      case 'xls':
      case 'xlsx':
      case 'ods':
        return const _FileKindMeta(
          label: 'Spreadsheet',
          icon: CupertinoIcons.table_fill,
          color: Color(0xFF30D158),
        );
      case 'ppt':
      case 'pptx':
      case 'odp':
        return const _FileKindMeta(
          label: 'Presentation',
          icon: CupertinoIcons.rectangle_on_rectangle_angled,
          color: Color(0xFFFF9F0A),
        );
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'webp':
      case 'gif':
      case 'svg':
      case 'heic':
      case 'bmp':
        return _FileKindMeta(
          label: (ext == 'jpg' || ext == 'jpeg')
              ? 'JPEG Image'
              : '${ext.toUpperCase()} Image',
          icon: CupertinoIcons.photo_fill,
          color: const Color(0xFF0A84FF),
        );
      case 'mp4':
      case 'mkv':
      case 'mov':
      case 'avi':
      case 'webm':
        return const _FileKindMeta(
          label: 'Video File',
          icon: CupertinoIcons.film_fill,
          color: Color(0xFFFF375F),
        );
      case 'mp3':
      case 'wav':
      case 'flac':
      case 'm4a':
      case 'aac':
      case 'ogg':
      case 'opus':
        return const _FileKindMeta(
          label: 'Audio File',
          icon: CupertinoIcons.music_note_2,
          color: Color(0xFFBF5AF2),
        );
      case 'zip':
      case 'tar':
      case 'gz':
      case 'rar':
      case '7z':
      case 'bz2':
      case 'xz':
        return _FileKindMeta(
          label: '${ext.toUpperCase()} Archive',
          icon: CupertinoIcons.archivebox_fill,
          color: const Color(0xFFFF9F0A),
        );
      case 'apk':
      case 'apks':
      case 'xapk':
      case 'deb':
      case 'rpm':
      case 'appimage':
      case 'exe':
      case 'msi':
        return const _FileKindMeta(
          label: 'Installer Package',
          icon: CupertinoIcons.cube_box_fill,
          color: Color(0xFFFF9F0A),
        );
      case 'dart':
      case 'py':
      case 'js':
      case 'ts':
      case 'java':
      case 'kt':
      case 'cpp':
      case 'c':
      case 'h':
      case 'json':
      case 'yaml':
      case 'yml':
      case 'xml':
      case 'sql':
      case 'sh':
        return const _FileKindMeta(
          label: 'Source Code File',
          icon: CupertinoIcons.chevron_left_slash_chevron_right,
          color: Color(0xFF30D158),
        );
      default:
        return _FileKindMeta(
          label: ext.isEmpty ? 'File' : '${ext.toUpperCase()} File',
          icon: CupertinoIcons.doc_fill,
          color: const Color(0xFF8E8E93),
        );
    }
  }
}

String _formatWithCommas(int n) {
  final str = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < str.length; i++) {
    final posFromRight = str.length - i;
    if (i > 0 && posFromRight % 3 == 0) {
      buf.write(',');
    }
    buf.write(str[i]);
  }
  return buf.toString();
}

String _formatDateTime(DateTime dt) {
  final local = dt.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

String _formatPermissions(FileStat stat) {
  final mode = stat.mode & 0x1FF;
  final octal = mode.toRadixString(8).padLeft(4, '0');
  final canRead = (stat.mode & 0x100) != 0;
  final canWrite = (stat.mode & 0x80) != 0;
  final access = canRead && canWrite
      ? 'Read & Write'
      : (canRead ? 'Read Only' : 'Restricted');
  return '$access · ${stat.modeString()} ($octal)';
}
