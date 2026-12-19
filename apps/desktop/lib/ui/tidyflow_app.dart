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
    final lightScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0E7490),
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF22D3EE),
      brightness: Brightness.dark,
    );

    return MaterialApp(
      title: 'TidyFlow',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        cardTheme: const CardThemeData(elevation: 0),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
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
                      isLabelVisible:
                          ctrl.historyEntries.any((e) => !e.undone),
                      label: Text(
                        '${ctrl.historyEntries.where((e) => !e.undone).length}',
                      ),
                      child: const Icon(Icons.history),
                    ),
                    selectedIcon: const Icon(Icons.history),
                    label: const Text('History'),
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
                  onSubmitted: (val) => ctrl.setTargetDirectory(val),
                  onChanged: (val) => ctrl.setTargetDirectory(val),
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
                label: const Text('Scan (Dry Run)'),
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
                    : const Icon(Icons.play_arrow_rounded),
                label: Text('Organize (${ctrl.selectedActionableCount})'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                avatar: Icon(
                  Icons.visibility,
                  size: 16,
                  color: ctrl.isWatching ? colors.onPrimaryContainer : null,
                ),
                label: Text(ctrl.isWatching ? 'Watching Active' : 'Watch Mode'),
                selected: ctrl.isWatching,
                onSelected: (_) => ctrl.toggleWatchMode(),
              ),
              FilterChip(
                avatar: const Icon(Icons.psychology_outlined, size: 16),
                label: Text('Local AI (${ctrl.ollamaModel})'),
                selected: ctrl.useAi,
                onSelected: (v) => ctrl.setAiEnabled(v),
              ),
              FilterChip(
                avatar: const Icon(Icons.drive_file_rename_outline, size: 16),
                label: const Text('AI Auto-Rename'),
                selected: ctrl.allowAutoRename,
                onSelected: ctrl.useAi ? (v) => ctrl.setAllowAutoRename(v) : null,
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
                          'Choose a folder and click "Scan (Dry Run)" to preview moves safely.',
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
                        child: ListView.separated(
                          itemCount: ctrl.filteredOperations.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final op = ctrl.filteredOperations[index];
                            final isSkip = op.action == OperationAction.skip;
                            final isChecked =
                                ctrl.selectedSourcePaths.contains(op.sourcePath);
                            final relDest = isSkip
                                ? '—'
                                : p.relative(
                                    op.destinationPath,
                                    from: plan.targetDirectory,
                                  );

                            return ListTile(
                              dense: true,
                              leading: Checkbox(
                                value: isSkip ? false : isChecked,
                                onChanged: isSkip
                                    ? null
                                    : (val) => ctrl.toggleOperationSelected(
                                          op.sourcePath,
                                          val ?? false,
                                        ),
                              ),
                              title: Row(
                                children: [
                                  _ActionPill(action: op.action),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      p.basename(op.sourcePath),
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (!isSkip) ...[
                                    const Padding(
                                      padding:
                                          EdgeInsets.symmetric(horizontal: 6),
                                      child: Icon(Icons.arrow_forward, size: 14),
                                    ),
                                    Flexible(
                                      child: Text(
                                        relDest,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: colors.primary,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              subtitle: Text(op.reason),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (op.usedAi)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Chip(
                                        label: const Text('AI'),
                                        visualDensity: VisualDensity.compact,
                                        backgroundColor:
                                            colors.tertiaryContainer,
                                      ),
                                    ),
                                  Chip(
                                    label: Text(op.category),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
          if (ctrl.watcherLogs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              height: 92,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: ListView.builder(
                itemCount: ctrl.watcherLogs.length,
                itemBuilder: (_, i) => Text(
                  ctrl.watcherLogs[i],
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ],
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
                'Batch History & Undo',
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
                                TextButton.icon(
                                  onPressed: () =>
                                      controller.undoBatch(entry.batchId),
                                  icon: const Icon(Icons.undo, size: 18),
                                  label: const Text('Undo'),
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
  late final TextEditingController _yamlController;
  late final TextEditingController _endpointController;
  late final TextEditingController _modelController;

  @override
  void initState() {
    super.initState();
    _yamlController = TextEditingController(
      text: widget.controller.config.toYamlString(),
    );
    _endpointController = TextEditingController(
      text: widget.controller.ollamaEndpoint,
    );
    _modelController = TextEditingController(
      text: widget.controller.ollamaModel,
    );
  }

  @override
  void dispose() {
    _yamlController.dispose();
    _endpointController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Rules & Local AI Settings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () async {
                  await ctrl.resetRulesToDefaults();
                  _yamlController.text = ctrl.config.toYamlString();
                },
                icon: const Icon(Icons.restore),
                label: const Text('Reset Defaults'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => ctrl.saveRulesYaml(_yamlController.text),
                icon: const Icon(Icons.save),
                label: const Text('Save rules.yaml'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Config file: ${ctrl.rulesFilePath}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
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
              FilledButton.tonal(
                onPressed: () {
                  ctrl.updateAiEndpointAndModel(
                    endpoint: _endpointController.text,
                    model: _modelController.text,
                  );
                  _yamlController.text = ctrl.config.toYamlString();
                },
                child: const Text('Apply AI Settings'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TextField(
              controller: _yamlController,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'rules.yaml',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
