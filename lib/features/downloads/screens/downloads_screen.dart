import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/utils/responsive_layout.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../models/download_task.dart';
import '../services/download_preferences_service.dart';
import '../services/download_service.dart';
import '../utils/download_list_grouping.dart';
import '../utils/url_metadata_helper.dart';
import '../widgets/add_download_dialog.dart';
import '../widgets/delete_download_dialog.dart';
import '../widgets/download_parts_dialog.dart';
import '../widgets/download_speed_dial_fab.dart';
import '../widgets/download_status_badge.dart';
import '../widgets/download_storage_card.dart';
import '../widgets/download_task_card.dart';
import '../widgets/downloads_list_widgets.dart';
import '../widgets/speed_limit_dialog.dart';
import 'direct_download_details_screen.dart';
import 'torrent_details_screen.dart';

/// Revamped B&W 1DM+ download manager displaying real user downloads grouped by date.
/// Complies with rules.md §13, §25.1, §25.2, §25.7, and §29.2 (< 300 lines).
class DownloadsScreen extends StatefulWidget {
  final bool embedded;

  const DownloadsScreen({super.key, this.embedded = false});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  final DownloadService _service = DownloadService();
  final Map<String, DownloadTask> _tasks = {};
  final Set<String> _probedTasks = {};
  final Set<String> _selectedIds = {};
  StreamSubscription<DownloadTask>? _sub;
  bool _isLoading = true;
  bool _isSpeedDialOpen = false;
  DownloadFilter _selectedFilter = DownloadFilter.all;
  String? _selectedTaskId;

  bool get _isSelectionMode => _selectedIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadInitialTasks();
    _sub = _service.downloadUpdates.listen(_onTaskUpdate);
    unawaited(_service.setMaxConcurrentDownloads(DownloadPreferencesService.instance.maxConcurrent));
  }

  void _onTaskUpdate(DownloadTask task) {
    if (!mounted) return;
    setState(() {
      if (task.status == DownloadStatus.canceled) {
        _tasks.remove(task.id);
        _probedTasks.remove(task.id);
        _selectedIds.remove(task.id);
      } else {
        _tasks[task.id] = task;
      }
    });
    if (task.status != DownloadStatus.canceled) _ensureTaskMetadata(task);
  }

  void _ensureTaskMetadata(DownloadTask task) {
    if (task.status == DownloadStatus.completed || task.status == DownloadStatus.failed) return;
    if (_probedTasks.contains(task.id)) return;
    final name = (task.destinationPath.isNotEmpty ? task.destinationPath : task.url).split('/').last;
    final needsName = name.startsWith('download_') || name.startsWith('Resolving') || !name.contains('.');
    final needsSize = task.totalBytes <= 0;
    if (!needsName && !needsSize) return;

    _probedTasks.add(task.id);
    UrlMetadataHelper.resolve(task.url).then((meta) {
      if (!mounted) return;
      final current = _tasks[task.id];
      if (current != null) {
        final curName = (current.destinationPath.isNotEmpty ? current.destinationPath : current.url).split('/').last;
        final shouldName = curName.startsWith('download_') || curName.startsWith('Resolving') || !curName.contains('.');
        final shouldSize = current.totalBytes <= 0 && meta.totalBytes > 0;
        if (shouldName || shouldSize) {
          setState(() {
            _tasks[task.id] = current.copyWith(
              totalBytes: shouldSize ? meta.totalBytes : current.totalBytes,
              destinationPath: shouldName ? meta.fileName : current.destinationPath,
            );
          });
        }
      }
    });
  }

  Future<void> _loadInitialTasks() async {
    final nativeTasks = await _service.getActiveTasks();
    if (mounted) {
      setState(() {
        for (final t in nativeTasks) {
          if (t.status != DownloadStatus.canceled) {
            _tasks[t.id] = t;
            _ensureTaskMetadata(t);
            if (t.status == DownloadStatus.linkExpired) _service.handleLinkExpired(t);
          }
        }
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _handleAddLink() { setState(() => _isSpeedDialOpen = false); AddDownloadDialog.show(context); }
  Future<void> _handleFromClipboard() async { setState(() => _isSpeedDialOpen = false); await openDownloadFromClipboard(context); }
  void _toggleSelected(String id) => setState(() { if (!_selectedIds.add(id)) _selectedIds.remove(id); });

  Future<void> _confirmBulkDelete() async {
    final selected = [for (final id in _selectedIds) if (_tasks[id] != null) _tasks[id]!];
    if (selected.isEmpty) {
      setState(() => _selectedIds.clear());
      return;
    }
    final deleted = await DeleteDownloadDialog.showMultiple(context, tasks: selected, service: _service);
    if (deleted == true && mounted) {
      setState(() {
        for (final t in selected) {
          _tasks.remove(t.id);
        }
        _selectedIds.clear();
      });
    }
  }

  Future<void> _onMenuSelected(String value) async {
    if (value.startsWith('sort_')) {
      final next = DownloadSortBy.fromKey(value.substring(5));
      await DownloadPreferencesService.instance.setSortBy(next);
      if (mounted) setState(() {});
      return;
    }
    if (value == 'download_parts') {
      await DownloadPartsDialog.show(context);
      if (mounted) setState(() {});
      return;
    }
    if (value == 'download_concurrency') {
      await DownloadConcurrencyDialog.show(context);
      if (mounted) setState(() {});
      return;
    }
    final limits = await DownloadService().getGlobalSpeedLimits();
    if (!mounted) return;
    await SpeedLimitDialog.show(context, taskId: null, currentLimitBytes: limits.downloadBytesPerSec);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0B0E14) : const Color(0xFFF8FAFC);
    final fgColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final entries = buildGroupedDownloadEntries(
      filterDownloadTasks(_tasks.values, _selectedFilter),
      sortBy: DownloadPreferencesService.instance.sortBy,
    );
    final queuePositions = buildQueuedTaskPositions(_tasks.values);

    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSelectionMode) setState(() => _selectedIds.clear());
      },
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: widget.embedded && !_isSelectionMode
            ? null
            : buildDownloadsAppBar(
          bgColor: bgColor,
          fgColor: fgColor,
          isDark: isDark,
          isSelectionMode: _isSelectionMode,
          selectedCount: _selectedIds.length,
          onLeadingPressed: () {
            if (_isSelectionMode) {
              setState(() => _selectedIds.clear());
            } else if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
          onBulkDeletePressed: _confirmBulkDelete,
          onMenuSelected: _onMenuSelected,
        ),
      body: ResponsiveLayout.isTabletLandscape(context)
          ? Row(
              children: [
                SizedBox(
                  width: ResponsiveLayout.downloadsLeftPaneWidth,
                  child: _buildListStack(context, isDark, entries, queuePositions),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _buildDetailsPane()),
              ],
            )
          : _buildListStack(context, isDark, entries, queuePositions),
      ),
    );
  }

  Widget _buildDetailsPane() {
    final task = _selectedTaskId != null ? _tasks[_selectedTaskId] : null;
    if (task == null) {
      return Center(
        child: Text(
          'Select a download to view details',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      );
    }
    return KeyedSubtree(
      key: ValueKey(task.id),
      child: task.isTorrent
          ? TorrentDetailsScreen(initialTask: task)
          : DirectDownloadDetailsScreen(initialTask: task),
    );
  }

  Widget _buildListStack(
    BuildContext context,
    bool isDark,
    List<DownloadListEntry> entries,
    Map<String, int> queuePositions,
  ) {
    return Stack(
      children: [
        CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.x4, AppSpacing.x3, AppSpacing.x4, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const DownloadStorageCard(),
                      const SizedBox(height: AppSpacing.x4),
                      DownloadFilterChipsBar(
                        selectedFilter: _selectedFilter,
                        totalCount: _tasks.length,
                        isDark: isDark,
                        onSelected: (f) => setState(() => _selectedFilter = f),
                      ),
                      const SizedBox(height: AppSpacing.x4),
                      if (queuePositions.isNotEmpty)
                        DownloadsQueueBanner(
                          queuedCount: queuePositions.length,
                          maxConcurrentLabel: DownloadPreferencesService.instance.maxConcurrentLabel,
                          isDark: isDark,
                        ),
                    ],
                  ),
                ),
              ),
              if (_isLoading)
                const SliverToBoxAdapter(
                  child: Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
                )
              else if (entries.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.x4, 0, AppSpacing.x4, 96),
                  sliver: SliverToBoxAdapter(child: DownloadsEmptyState(isDark: isDark)),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.x4, 0, AppSpacing.x4, 96),
                  sliver: SliverList.builder(
                    addAutomaticKeepAlives: false,
                    itemCount: entries.length,
                    itemBuilder: (context, index) => _buildEntryRow(entries[index], index == 0, isDark, queuePositions),
                  ),
                ),
            ],
          ),
          if (!_isSelectionMode)
            Positioned(
              right: 16,
              bottom: 16,
              child: DownloadSpeedDialFab(
                isOpen: _isSpeedDialOpen,
                onToggle: () => setState(() => _isSpeedDialOpen = !_isSpeedDialOpen),
                onAddLink: _handleAddLink,
                onFromClipboard: _handleFromClipboard,
              ),
            ),
        ],
      );
  }

  Widget _buildEntryRow(DownloadListEntry entry, bool isFirst, bool isDark, Map<String, int> queuePositions) {
    if (entry is DownloadDateHeader) {
      return DownloadDateSectionHeader(
        label: entry.label,
        count: entry.count,
        isFirst: isFirst,
        isDark: isDark,
      );
    }
    final task = (entry as DownloadTaskEntry).task;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x3),
      child: DownloadTaskCard(
        task: task,
        selectionMode: _isSelectionMode,
        isSelected: _selectedIds.contains(task.id),
        queuePosition: queuePositions[task.id],
        onTap: () async {
          if (_isSelectionMode) {
            _toggleSelected(task.id);
            return;
          }
          if (ResponsiveLayout.isTabletLandscape(context)) {
            setState(() => _selectedTaskId = task.id);
            return;
          }
          final deleted = await Navigator.of(context).push<bool>(MaterialPageRoute(
            builder: (_) => task.isTorrent ? TorrentDetailsScreen(initialTask: task) : DirectDownloadDetailsScreen(initialTask: task),
          ));
          if (deleted == true && mounted) {
            setState(() {
              _tasks.remove(task.id);
              _selectedIds.remove(task.id);
            });
          }
        },
        onDelete: () => _confirmBulkDelete(),
        onLongPress: () => _toggleSelected(task.id),
      ),
    );
  }
}
