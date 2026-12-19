import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tidyflow_core/tidyflow_core.dart';

import '../controllers/tidyflow_controller.dart';

class TidyFlowApp extends StatelessWidget {
  const TidyFlowApp({super.key, required this.controller});

  final TidyFlowController controller;

  @override
  Widget build(BuildContext context) {
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF22D3EE),
      brightness: Brightness.dark,
    );
    final lightScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0E7490),
      brightness: Brightness.light,
    );

    return MaterialApp(
      title: 'TidyFlow',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        cardTheme: const CardThemeData(elevation: 0),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: const Color(0xFF0F141A),
        cardTheme: const CardThemeData(elevation: 0),
      ),
      home: _TidyFlowShell(controller: controller),
    );
  }
}

class _TidyFlowShell extends StatefulWidget {
  const _TidyFlowShell({required this.controller});

  final TidyFlowController controller;

  @override
  State<_TidyFlowShell> createState() => _TidyFlowShellState();
}

class _TidyFlowShellState extends State<_TidyFlowShell> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final colorScheme = Theme.of(context).colorScheme;
        final activeBatches =
            ctrl.historyEntries.where((e) => !e.undone).length;

        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: _selectedTab,
                onDestinationSelected: (index) =>
                    setState(() => _selectedTab = index),
                labelType: NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.auto_awesome_motion_rounded,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'TidyFlow',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                ),
                destinations: [
                  const NavigationRailDestination(
                    icon: Icon(Icons.folder_open_outlined),
                    selectedIcon: Icon(Icons.folder_open),
                    label: Text('Organize'),
                  ),
                  NavigationRailDestination(
                    icon: Badge(
                      isLabelVisible: ctrl.isWatching,
                      backgroundColor: Colors.green,
                      child: const Icon(Icons.visibility_outlined),
                    ),
                    selectedIcon: const Icon(Icons.visibility),
                    label: const Text('Watch Mode'),
                  ),
                  NavigationRailDestination(
                    icon: Badge(
                      isLabelVisible: activeBatches > 0,
                      label: Text('$activeBatches'),
                      child: const Icon(Icons.history),
                    ),
                    selectedIcon: const Icon(Icons.history),
                    label: const Text('History & Undo'),
                  ),
                  const NavigationRailDestination(
                    icon: Icon(Icons.tune_outlined),
                    selectedIcon: Icon(Icons.tune),
                    label: Text('Rules & AI'),
                  ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: Column(
                  children: [
                    if (ctrl.errorMessage != null || ctrl.statusMessage != null)
                      _StatusBanner(
                        statusMessage: ctrl.statusMessage,
                        errorMessage: ctrl.errorMessage,
                      ),
                    Expanded(
                      child: IndexedStack(
                        index: _selectedTab,
                        children: [
                          _OrganizePage(controller: ctrl),
                          _WatchModePage(controller: ctrl),
                          _HistoryPage(controller: ctrl),
                          _RulesPage(controller: ctrl),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({this.statusMessage, this.errorMessage});

  final String? statusMessage;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final isError = errorMessage != null;
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: isError
          ? colors.errorContainer
          : colors.surfaceContainerHighest,
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            size: 18,
            color: isError ? colors.onErrorContainer : colors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              errorMessage ?? statusMessage ?? '',
              style: TextStyle(
                color: isError
                    ? colors.onErrorContainer
                    : colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrganizePage extends StatefulWidget {
  const _OrganizePage({required this.controller});

  final TidyFlowController controller;

  @override
  State<_OrganizePage> createState() => _OrganizePageState();
}

class _OrganizePageState extends State<_OrganizePage> {
  late final TextEditingController _dirController;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _dirController = TextEditingController(
      text: widget.controller.targetDirectory,
    );
    _searchController = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant _OrganizePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dirController.text != widget.controller.targetDirectory) {
      _dirController.text = widget.controller.targetDirectory;
    }
  }

  @override
  void dispose() {
    _dirController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select folder to organize',
      initialDirectory: widget.controller.targetDirectory,
    );
    if (selected != null && selected.isNotEmpty) {
      _dirController.text = selected;
      widget.controller.setTargetDirectory(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final plan = ctrl.currentPlan;
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _dirController,
                  decoration: const InputDecoration(
                    labelText: 'Target Directory',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.folder),
                    isDense: true,
                  ),
                  onSubmitted: ctrl.setTargetDirectory,
                  onChanged: ctrl.setTargetDirectory,
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _pickFolder,
                icon: const Icon(Icons.folder_open),
                label: const Text('Browse'),
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                onPressed: ctrl.isScanning ? null : ctrl.scan,
                icon: ctrl.isScanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: const Text('Scan / Preview (Dry Run)'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: (ctrl.isExecuting || ctrl.selectedActionableCount == 0)
                    ? null
                    : ctrl.executeSelected,
                icon: ctrl.isExecuting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text('Apply Selected Moves (${ctrl.selectedActionableCount})'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                avatar: const Icon(Icons.psychology_outlined, size: 16),
                label: Text('Local AI Smart Sort (${ctrl.ollamaModel})'),
                selected: ctrl.useAi,
                onSelected: ctrl.setAiEnabled,
              ),
              _OllamaStatusBadge(
                online: ctrl.ollamaOnline,
                checking: ctrl.checkingOllama,
                onRefresh: ctrl.checkOllamaStatus,
              ),
              FilterChip(
                avatar: const Icon(Icons.drive_file_rename_outline, size: 16),
                label: const Text('AI Auto-Rename'),
                selected: ctrl.allowAutoRename,
                onSelected: ctrl.useAi ? ctrl.setAllowAutoRename : null,
              ),
              DropdownButton<int?>(
                value: ctrl.coldArchiveDays,
                hint: const Text('Cold Archive: Off'),
                items: const [
                  DropdownMenuItem(value: null, child: Text('Cold Archive: Off')),
                  DropdownMenuItem(value: 30, child: Text('Archive > 30 days')),
                  DropdownMenuItem(value: 90, child: Text('Archive > 90 days')),
                  DropdownMenuItem(value: 180, child: Text('Archive > 180 days')),
                ],
                onChanged: ctrl.setColdArchiveDays,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (plan != null) ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _SummaryStatCard(
                  label: 'Move',
                  count: plan.moveCount - plan.archiveCount,
                  icon: Icons.drive_file_move_outline,
                  selected: ctrl.filterAction == OperationAction.move,
                  onTap: () => ctrl.setFilterAction(OperationAction.move),
                ),
                _SummaryStatCard(
                  label: 'Duplicates',
                  count: plan.duplicateCount,
                  icon: Icons.content_copy,
                  selected: ctrl.filterAction == OperationAction.moveDuplicate,
                  onTap: () =>
                      ctrl.setFilterAction(OperationAction.moveDuplicate),
                ),
                _SummaryStatCard(
                  label: 'Archive',
                  count: plan.archiveCount,
                  icon: Icons.archive_outlined,
                  selected: ctrl.filterAction == OperationAction.archive,
                  onTap: () => ctrl.setFilterAction(OperationAction.archive),
                ),
                _SummaryStatCard(
                  label: 'Skipped',
                  count: plan.skipCount,
                  icon: Icons.shield_outlined,
                  selected: ctrl.filterAction == OperationAction.skip,
                  onTap: () => ctrl.setFilterAction(OperationAction.skip),
                ),
                SizedBox(
                  width: 240,
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Filter files or categories...',
                      prefixIcon: Icon(Icons.filter_list, size: 18),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: ctrl.setSearchQuery,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                TextButton(
                  onPressed: ctrl.selectAllActionable,
                  child: const Text('Select All Actionable'),
                ),
                TextButton(
                  onPressed: ctrl.deselectAll,
                  child: const Text('Deselect All'),
                ),
                const Spacer(),
                Text(
                  '${ctrl.filteredOperations.length} shown',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Expanded(
            child: plan == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cleaning_services_outlined,
                          size: 56,
                          color: colors.outline,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Choose a folder and click "Scan / Preview (Dry Run)" to inspect proposed moves.',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ],
                    ),
                  )
                : ctrl.filteredOperations.isEmpty
                    ? const Center(child: Text('No matching operations.'))
                    : Card(
                        clipBehavior: Clip.antiAlias,
                        color: colors.surfaceContainerLow,
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              color: colors.surfaceContainerHigh,
                              child: const Row(
                                children: [
                                  SizedBox(width: 44),
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      'Source -> Destination',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      'Category / Flags',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      'Reason',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 1),
                            Expanded(
                              child: ListView.separated(
                                itemCount: ctrl.filteredOperations.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(height: 1),
                                itemBuilder: (context, index) {
                                  final op = ctrl.filteredOperations[index];
                                  final isSkip =
                                      op.action == OperationAction.skip;
                                  final isDuplicate =
                                      op.action == OperationAction.moveDuplicate;
                                  final isChecked = ctrl.selectedSourcePaths
                                      .contains(op.sourcePath);
                                  final relDest = isSkip
                                      ? '—'
                                      : p.relative(
                                          op.destinationPath,
                                          from: plan.targetDirectory,
                                        );

                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 44,
                                          child: Checkbox(
                                            value: isSkip ? false : isChecked,
                                            onChanged: isSkip
                                                ? null
                                                : (val) =>
                                                    ctrl.toggleOperationSelected(
                                                      op.sourcePath,
                                                      val ?? false,
                                                    ),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 4,
                                          child: Row(
                                            children: [
                                              _ActionPill(action: op.action),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  p.basename(op.sourcePath),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              if (!isSkip) ...[
                                                const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                  ),
                                                  child: Icon(
                                                    Icons.arrow_forward,
                                                    size: 14,
                                                  ),
                                                ),
                                                Flexible(
                                                  child: Text(
                                                    relDest,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: colors.primary,
                                                      fontFamily: 'monospace',
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              Chip(
                                                label: Text(op.category),
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                              if (isDuplicate)
                                                Chip(
                                                  avatar: const Icon(
                                                    Icons.warning_amber_rounded,
                                                    size: 14,
                                                  ),
                                                  label: const Text('Duplicate'),
                                                  backgroundColor: colors
                                                      .secondaryContainer,
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                ),
                                              if (op.usedAi)
                                                Chip(
                                                  label: const Text('AI'),
                                                  backgroundColor:
                                                      colors.tertiaryContainer,
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                ),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            op.reason,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 2,
                                          ),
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
          ),
        ],
      ),
    );
  }
}

class _OllamaStatusBadge extends StatelessWidget {
  const _OllamaStatusBadge({
    required this.online,
    required this.checking,
    required this.onRefresh,
  });

  final bool online;
  final bool checking;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final bg = online
        ? Colors.green.withValues(alpha: 0.2)
        : Colors.red.withValues(alpha: 0.2);
    final fg = online ? Colors.greenAccent : Colors.redAccent;
    return InkWell(
      onTap: checking ? null : onRefresh,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: fg.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              checking
                  ? Icons.sync
                  : (online ? Icons.circle : Icons.circle_outlined),
              size: 10,
              color: fg,
            ),
            const SizedBox(width: 6),
            Text(
              checking
                  ? 'Ollama: Checking...'
                  : 'Ollama: ${online ? 'Online' : 'Offline'}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WatchModePage extends StatefulWidget {
  const _WatchModePage({required this.controller});

  final TidyFlowController controller;

  @override
  State<_WatchModePage> createState() => _WatchModePageState();
}

class _WatchModePageState extends State<_WatchModePage> {
  final TextEditingController _addFolderController = TextEditingController();

  @override
  void dispose() {
    _addFolderController.dispose();
    super.dispose();
  }

  Future<void> _pickAndAddFolder() async {
    final selected = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select folder to watch',
      initialDirectory: widget.controller.targetDirectory,
    );
    if (selected != null && selected.isNotEmpty) {
      widget.controller.addWatchedDirectory(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Watch Mode',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(width: 12),
              Chip(
                avatar: Icon(
                  ctrl.isWatching ? Icons.play_circle : Icons.pause_circle,
                  size: 16,
                  color: ctrl.isWatching ? Colors.greenAccent : null,
                ),
                label: Text(ctrl.isWatching ? 'Running' : 'Stopped'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: ctrl.toggleWatchMode,
                icon: Icon(ctrl.isWatching ? Icons.stop : Icons.play_arrow),
                label: Text(
                  ctrl.isWatching ? 'Stop Watcher' : 'Start Watcher',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _addFolderController,
                  enabled: !ctrl.isWatching,
                  decoration: const InputDecoration(
                    labelText: 'Add folder path to watch',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (val) {
                    ctrl.addWatchedDirectory(val);
                    _addFolderController.clear();
                  },
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: ctrl.isWatching ? null : _pickAndAddFolder,
                icon: const Icon(Icons.folder_open),
                label: const Text('Browse'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: ctrl.isWatching
                    ? null
                    : () {
                        ctrl.addWatchedDirectory(_addFolderController.text);
                        _addFolderController.clear();
                      },
                child: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Watched Folders',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final dir in ctrl.watchedDirectories)
                InputChip(
                  avatar: const Icon(Icons.folder, size: 16),
                  label: Text(dir),
                  onDeleted: ctrl.isWatching
                      ? null
                      : () => ctrl.removeWatchedDirectory(dir),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Live Activity Feed',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Card(
              color: colors.surfaceContainerLow,
              child: ctrl.watcherLogs.isEmpty
                  ? const Center(
                      child: Text(
                        'Start Watch Mode to automatically organize incoming stable files.',
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: ctrl.watcherLogs.length,
                      itemBuilder: (_, index) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          ctrl.watcherLogs[index],
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.label,
    required this.count,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? colors.primaryContainer
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                Text(label, style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.action});

  final OperationAction action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (label, bg, fg) = switch (action) {
      OperationAction.move => (
          'MOVE',
          colors.primaryContainer,
          colors.onPrimaryContainer,
        ),
      OperationAction.moveDuplicate => (
          'DUPE',
          colors.secondaryContainer,
          colors.onSecondaryContainer,
        ),
      OperationAction.archive => (
          'ARCH',
          colors.tertiaryContainer,
          colors.onTertiaryContainer,
        ),
      OperationAction.skip => (
          'SKIP',
          colors.surfaceContainerHighest,
          colors.onSurfaceVariant,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _HistoryPage extends StatelessWidget {
  const _HistoryPage({required this.controller});

  final TidyFlowController controller;

  @override
  Widget build(BuildContext context) {
    final entries = controller.historyEntries;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'History & Undo',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: controller.refreshHistory,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: entries.any((e) => !e.undone)
                    ? controller.undoLast
                    : null,
                icon: const Icon(Icons.undo),
                label: const Text('Undo Last Batch'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: entries.isEmpty
                ? const Center(child: Text('No batch history recorded yet.'))
                : ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final details = controller.getBatchDetails(entry.batchId);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ExpansionTile(
                          title: Text(
                            '${entry.moveCount} file(s) — ${entry.targetDirectory}',
                          ),
                          subtitle: Text(
                            '${entry.executedAt.toLocal().toString().split('.').first}  •  Batch ${entry.batchId.substring(0, 8)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Chip(
                                label: Text(entry.undone ? 'UNDONE' : 'ACTIVE'),
                              ),
                              const SizedBox(width: 8),
                              if (!entry.undone)
                                FilledButton.tonalIcon(
                                  onPressed: () =>
                                      controller.undoBatch(entry.batchId),
                                  icon: const Icon(Icons.undo, size: 18),
                                  label: const Text('Undo Batch'),
                                ),
                            ],
                          ),
                          children: [
                            if (details != null)
                              for (final move in details.moves)
                                ListTile(
                                  dense: true,
                                  leading: Icon(
                                    move.succeeded
                                        ? Icons.check_circle_outline
                                        : Icons.error_outline,
                                    size: 18,
                                  ),
                                  title: Text(
                                    '${p.basename(move.sourcePath)} -> ${p.relative(move.destinationPath, from: details.targetDirectory)}',
                                  ),
                                  subtitle: move.errorMessage != null
                                      ? Text(move.errorMessage!)
                                      : null,
                                ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _RulesPage extends StatefulWidget {
  const _RulesPage({required this.controller});

  final TidyFlowController controller;

  @override
  State<_RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<_RulesPage> {
  final TextEditingController _endpointController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _coldDaysController = TextEditingController();
  final TextEditingController _ignoredExtController = TextEditingController();
  final TextEditingController _newCategoryController = TextEditingController();
  final TextEditingController _newCategoryExtsController =
      TextEditingController();
  final TextEditingController _newRegexPatternController =
      TextEditingController();
  final TextEditingController _newRegexCategoryController =
      TextEditingController();
  final TextEditingController _newRegexPriorityController =
      TextEditingController(text: '90');
  bool _showRawYaml = false;
  final TextEditingController _rawYamlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncControllersFromConfig();
  }

  void _syncControllersFromConfig() {
    final cfg = widget.controller.config;
    _endpointController.text = cfg.aiConfig.endpoint;
    _modelController.text = cfg.aiConfig.model;
    _coldDaysController.text = cfg.coldArchiveDays?.toString() ?? '';
    _rawYamlController.text = cfg.toYamlString();
  }

  @override
  void dispose() {
    _endpointController.dispose();
    _modelController.dispose();
    _coldDaysController.dispose();
    _ignoredExtController.dispose();
    _newCategoryController.dispose();
    _newCategoryExtsController.dispose();
    _newRegexPatternController.dispose();
    _newRegexCategoryController.dispose();
    _newRegexPriorityController.dispose();
    _rawYamlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final cfg = ctrl.config;
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Rules & AI Settings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(width: 12),
              FilterChip(
                label: const Text('Raw YAML'),
                selected: _showRawYaml,
                onSelected: (v) {
                  setState(() {
                    _showRawYaml = v;
                    if (v) {
                      _rawYamlController.text = ctrl.config.toYamlString();
                    }
                  });
                },
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () async {
                  await ctrl.resetRulesToDefaults();
                  _syncControllersFromConfig();
                },
                icon: const Icon(Icons.restore),
                label: const Text('Reset Defaults'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () async {
                  if (_showRawYaml) {
                    await ctrl.saveRulesYaml(_rawYamlController.text);
                    _syncControllersFromConfig();
                  } else {
                    ctrl.updateAiSettings(
                      endpoint: _endpointController.text,
                      model: _modelController.text,
                    );
                    final cold = int.tryParse(_coldDaysController.text.trim());
                    ctrl.setColdArchiveDays(cold);
                    await ctrl.persistCurrentConfig();
                  }
                },
                icon: const Icon(Icons.save),
                label: const Text('Save rules.yaml'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Config path: ${ctrl.rulesFilePath}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _showRawYaml
                ? TextField(
                    controller: _rawYamlController,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'rules.yaml',
                    ),
                  )
                : ListView(
                    children: [
                      // Ollama & Cold Archive card
                      Card(
                        color: colors.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'Local AI (Ollama) & Archiving',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const Spacer(),
                                  _OllamaStatusBadge(
                                    online: ctrl.ollamaOnline,
                                    checking: ctrl.checkingOllama,
                                    onRefresh: () {
                                      ctrl.updateAiSettings(
                                        endpoint: _endpointController.text,
                                        model: _modelController.text,
                                      );
                                      ctrl.checkOllamaStatus();
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _endpointController,
                                      decoration: const InputDecoration(
                                        labelText: 'Ollama Endpoint',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _modelController,
                                      decoration: const InputDecoration(
                                        labelText: 'Ollama Model',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _coldDaysController,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Cold Archive (days)',
                                        hintText: 'Off',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Ignored extensions
                      Card(
                        color: colors.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ignored Extensions (SafetyGuard)',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final ext in cfg.ignoredExtensions)
                                    InputChip(
                                      label: Text('.$ext'),
                                      onDeleted: () =>
                                          ctrl.removeIgnoredExtension(ext),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  SizedBox(
                                    width: 220,
                                    child: TextField(
                                      controller: _ignoredExtController,
                                      decoration: const InputDecoration(
                                        labelText: 'Add ignored extension',
                                        hintText: 'e.g. part',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.tonal(
                                    onPressed: () {
                                      ctrl.addIgnoredExtension(
                                        _ignoredExtController.text,
                                      );
                                      _ignoredExtController.clear();
                                    },
                                    child: const Text('Add'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Extension Mappings
                      Card(
                        color: colors.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Extension Category Mappings',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 10),
                              for (final entry in cfg.extensionCategories.entries)
                                ListTile(
                                  dense: true,
                                  title: Text(
                                    entry.key,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(entry.value.join(', ')),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () =>
                                        ctrl.removeExtensionCategory(entry.key),
                                  ),
                                ),
                              const Divider(),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _newCategoryController,
                                      decoration: const InputDecoration(
                                        labelText: 'Category',
                                        hintText: 'e.g. Design',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _newCategoryExtsController,
                                      decoration: const InputDecoration(
                                        labelText: 'Extensions (comma-separated)',
                                        hintText: 'fig, psd, ai',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.tonal(
                                    onPressed: () {
                                      ctrl.upsertExtensionCategory(
                                        _newCategoryController.text,
                                        _newCategoryExtsController.text
                                            .split(','),
                                      );
                                      _newCategoryController.clear();
                                      _newCategoryExtsController.clear();
                                    },
                                    child: const Text('Add / Update'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Keyword Regex Rules
                      Card(
                        color: colors.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Keyword Regex Rules (Tier 1)',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 10),
                              for (var i = 0; i < cfg.keywordRules.length; i++)
                                ListTile(
                                  dense: true,
                                  title: Text(
                                    cfg.keywordRules[i].targetCategory,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Pattern: ${cfg.keywordRules[i].pattern}  •  Priority: ${cfg.keywordRules[i].priority}',
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => ctrl.removeKeywordRuleAt(i),
                                  ),
                                ),
                              const Divider(),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _newRegexPatternController,
                                      decoration: const InputDecoration(
                                        labelText: 'Regex Pattern',
                                        hintText: '(bank|tax)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _newRegexCategoryController,
                                      decoration: const InputDecoration(
                                        labelText: 'Category',
                                        hintText: 'Finance',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 90,
                                    child: TextField(
                                      controller: _newRegexPriorityController,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Priority',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.tonal(
                                    onPressed: () {
                                      final pattern =
                                          _newRegexPatternController.text.trim();
                                      final cat = _newRegexCategoryController
                                          .text
                                          .trim();
                                      final prio = int.tryParse(
                                            _newRegexPriorityController.text
                                                .trim(),
                                          ) ??
                                          50;
                                      if (pattern.isNotEmpty && cat.isNotEmpty) {
                                        ctrl.addKeywordRule(
                                          KeywordRule(
                                            pattern: pattern,
                                            targetCategory: cat,
                                            priority: prio,
                                          ),
                                        );
                                        _newRegexPatternController.clear();
                                        _newRegexCategoryController.clear();
                                      }
                                    },
                                    child: const Text('Add Rule'),
                                  ),
                                ],
                              ),
                            ],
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
