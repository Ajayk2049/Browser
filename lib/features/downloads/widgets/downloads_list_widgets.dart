import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';

import '../services/download_preferences_service.dart';
import '../utils/download_list_grouping.dart';
import 'add_download_dialog.dart';
import 'download_detail_components.dart';

/// Reads the clipboard for a valid HTTP(S)/magnet link and opens [AddDownloadDialog].
Future<void> openDownloadFromClipboard(BuildContext context) async {
  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    final lower = text.toLowerCase();
    final isValid = lower.startsWith('http://') || lower.startsWith('https://') || lower.startsWith('magnet:');
    if (text.isEmpty || !isValid) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('No valid download link on clipboard'), duration: Duration(seconds: 2)));
      }
      return;
    }
    if (context.mounted) await AddDownloadDialog.show(context, initialUrl: text);
  } catch (_) {}
}

PreferredSizeWidget buildDownloadsAppBar({
  required Color bgColor,
  required Color fgColor,
  required bool isDark,
  required bool isSelectionMode,
  required int selectedCount,
  required VoidCallback onLeadingPressed,
  required VoidCallback onBulkDeletePressed,
  required ValueChanged<String> onMenuSelected,
}) =>
    AppBar(
      backgroundColor: bgColor,
      elevation: 0,
      centerTitle: true,
      leading: Center(
        child: DownloadDetailComponents.buildCircleButton(
          isSelectionMode ? PhosphorIcons.x : PhosphorIcons.caretLeft,
          fgColor,
          isDark,
          onLeadingPressed,
        ),
      ),
      title: Text(
        isSelectionMode ? '$selectedCount selected' : 'Downloads',
        style: AppTypography.bodyLg.copyWith(fontWeight: FontWeight.w700, fontSize: 18, color: fgColor),
      ),
      actions: [
        Center(
          child: Padding(
            padding: const EdgeInsets.only(right: AppSpacing.x4),
            child: isSelectionMode
                ? DownloadDetailComponents.buildCircleButton(
                    PhosphorIcons.trash,
                    fgColor,
                    isDark,
                    onBulkDeletePressed,
                  )
                : DownloadDetailComponents.buildMenuCircleButton<String>(
                    icon: PhosphorIcons.dotsThreeVertical,
                    fg: fgColor,
                    isDark: isDark,
                    items: buildDownloadsMenuItems(fgColor, isDark),
                    onSelected: onMenuSelected,
                  ),
          ),
        ),
      ],
    );

/// Builds the top-right 3-dots menu items for DownloadsScreen.
List<PopupMenuEntry<String>> buildDownloadsMenuItems(Color fgColor, bool isDark) {
  final prefs = DownloadPreferencesService.instance;
  final labelStyle = TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600, color: fgColor);
  return [
    PopupMenuItem(value: 'download_parts', child: Text('Download parts (${prefs.parts})', style: labelStyle)),
    PopupMenuItem(value: 'download_concurrency', child: Text('Concurrent downloads (${prefs.maxConcurrentLabel})', style: labelStyle)),
    PopupMenuItem(value: 'download_limit', child: Text('Download speed limit', style: labelStyle)),
    for (final option in DownloadSortBy.values)
      PopupMenuItem<String>(
        value: 'sort_${option.name}',
        child: Row(
          children: [
            Expanded(child: Text(option.label, style: labelStyle)),
            if (prefs.sortBy == option) Icon(PhosphorIcons.check, size: 16, color: fgColor),
          ],
        ),
      ),
  ];
}

/// Date section header rendered above each day's grouped download cards.
class DownloadDateSectionHeader extends StatelessWidget {
  final String label;
  final int count;
  final bool isFirst;
  final bool isDark;

  const DownloadDateSectionHeader({
    super.key,
    required this.label,
    required this.count,
    required this.isFirst,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    return Padding(
      padding: EdgeInsets.only(left: 4, right: 4, top: isFirst ? 0 : AppSpacing.x3, bottom: AppSpacing.x2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTypography.bodySm.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: color,
            ),
          ),
          Text(
            '$count',
            style: AppTypography.bodySm.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal category filter chips for DownloadsScreen.
class DownloadFilterChipsBar extends StatelessWidget {
  final DownloadFilter selectedFilter;
  final int totalCount;
  final bool isDark;
  final ValueChanged<DownloadFilter> onSelected;

  const DownloadFilterChipsBar({
    super.key,
    required this.selectedFilter,
    required this.totalCount,
    required this.isDark,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildChip(DownloadFilter.all, 'All ($totalCount)'),
          const SizedBox(width: AppSpacing.x2),
          _buildChip(DownloadFilter.completed, 'Completed'),
          const SizedBox(width: AppSpacing.x2),
          _buildChip(DownloadFilter.pending, 'Pending'),
          const SizedBox(width: AppSpacing.x2),
          _buildChip(DownloadFilter.media, 'Media'),
          const SizedBox(width: AppSpacing.x2),
          _buildChip(DownloadFilter.documents, 'Documents'),
          const SizedBox(width: AppSpacing.x2),
          _buildChip(DownloadFilter.archives, 'Archives'),
        ],
      ),
    );
  }

  Widget _buildChip(DownloadFilter filter, String label) {
    final isSelected = selectedFilter == filter;
    final activeBg = isDark ? Colors.white : const Color(0xFF0F172A);
    final activeFg = isDark ? const Color(0xFF0B0E14) : Colors.white;
    final inactiveBg = isDark ? const Color(0xFF131722) : Colors.white;
    final inactiveFg = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFEDF0F5);

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      onTap: () => onSelected(filter),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : inactiveBg,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: isSelected ? activeBg : borderColor, width: 1),
        ),
        child: Text(
          label,
          style: AppTypography.bodySm.copyWith(
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? activeFg : inactiveFg,
          ),
        ),
      ),
    );
  }
}

/// Empty-state placeholder when there are no downloads matching the active filter.
class DownloadsEmptyState extends StatelessWidget {
  final bool isDark;

  const DownloadsEmptyState({super.key, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(PhosphorIcons.tray, size: 56, color: subColor.withValues(alpha: 0.6)),
            const SizedBox(height: AppSpacing.x3),
            Text(
              'No downloads yet',
              style: AppTypography.bodyLg.copyWith(fontWeight: FontWeight.w700, color: textColor),
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(
              'Tap + to add a link or copy from clipboard',
              style: AppTypography.bodySm.copyWith(color: subColor),
            ),
          ],
        ),
      ),
    );
  }
}
