import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';
import '../models/browser_tab.dart';

/// Desktop-style top tab strip rendered on tablet devices.
class TabletTabStrip extends StatelessWidget {
  static const double height = 40.0;

  final List<BrowserTabInfo> tabs;
  final String activeTabId;
  final bool isPrivate;
  final ValueChanged<String> onSelectTab;
  final ValueChanged<String> onCloseTab;
  final VoidCallback onNewTab;
  final VoidCallback onTogglePrivate;

  const TabletTabStrip({
    super.key,
    required this.tabs,
    required this.activeTabId,
    required this.isPrivate,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onNewTab,
    required this.onTogglePrivate,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stripBg = isPrivate
        ? const Color(0xFF0E1118)
        : (isDark ? const Color(0xFF10131C) : colorScheme.surfaceContainerHighest);

    return Container(
      height: height,
      color: stripBg,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
      child: Row(
        children: [
          _PrivateToggleChip(
            isPrivate: isPrivate,
            onTap: onTogglePrivate,
          ),
          const SizedBox(width: AppSpacing.x2),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const maxTabWidth = 210.0;
                const minTabWidth = 52.0;
                const gap = AppSpacing.x1;
                const plusWidth = 40.0;
                final count = tabs.length;
                final availableForTabs = (constraints.maxWidth - plusWidth).clamp(0.0, double.infinity);
                final idealWidth = count > 0
                    ? ((availableForTabs - (count * gap)) / count).clamp(minTabWidth, maxTabWidth)
                    : maxTabWidth;
                final totalNeeded = count * (idealWidth + gap) + plusWidth;
                final needsScroll = totalNeeded > constraints.maxWidth + 0.5;
                final showCloseOnInactive = idealWidth >= 108.0;

                if (needsScroll) {
                  return Row(
                    children: [
                      Expanded(
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: count,
                          itemBuilder: (context, index) {
                            final tab = tabs[index];
                            final active = tab.id == activeTabId;
                            return Padding(
                              padding: const EdgeInsets.only(right: gap),
                              child: SizedBox(
                                width: minTabWidth,
                                child: _TabPill(
                                  tab: tab,
                                  isActive: active,
                                  isPrivate: isPrivate,
                                  showClose: active || showCloseOnInactive,
                                  onTap: () => onSelectTab(tab.id),
                                  onClose: () => onCloseTab(tab.id),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      IconButton(
                        onPressed: onNewTab,
                        tooltip: 'New tab',
                        icon: Icon(
                          PhosphorIcons.plus,
                          size: 18,
                          color: isPrivate ? Colors.white70 : colorScheme.onSurfaceVariant,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    for (final tab in tabs)
                      Padding(
                        padding: const EdgeInsets.only(right: gap),
                        child: SizedBox(
                          width: idealWidth,
                          child: _TabPill(
                            tab: tab,
                            isActive: tab.id == activeTabId,
                            isPrivate: isPrivate,
                            showClose: (tab.id == activeTabId) || showCloseOnInactive,
                            onTap: () => onSelectTab(tab.id),
                            onClose: () => onCloseTab(tab.id),
                          ),
                        ),
                      ),
                    IconButton(
                      onPressed: onNewTab,
                      tooltip: 'New tab',
                      icon: Icon(
                        PhosphorIcons.plus,
                        size: 18,
                        color: isPrivate ? Colors.white70 : colorScheme.onSurfaceVariant,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivateToggleChip extends StatelessWidget {
  final bool isPrivate;
  final VoidCallback onTap;

  const _PrivateToggleChip({required this.isPrivate, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.m3Sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2, vertical: 5),
        decoration: BoxDecoration(
          color: isPrivate ? colorScheme.primary.withValues(alpha: 0.22) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.m3Sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              PhosphorIcons.detective,
              size: 16,
              color: isPrivate ? Colors.white : colorScheme.onSurfaceVariant,
            ),
            if (isPrivate) ...[
              const SizedBox(width: AppSpacing.x1),
              Text(
                'Private',
                style: AppTypography.bodyXs.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final BrowserTabInfo tab;
  final bool isActive;
  final bool isPrivate;
  final bool showClose;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _TabPill({
    required this.tab,
    required this.isActive,
    required this.isPrivate,
    this.showClose = true,
    required this.onTap,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = isPrivate
        ? const Color(0xFF1A2030)
        : (isDark ? const Color(0xFF1A1F2C) : colorScheme.surface);
    final fg = isPrivate
        ? (isActive ? Colors.white : Colors.white70)
        : (isActive ? colorScheme.onSurface : colorScheme.onSurfaceVariant);

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 120, maxWidth: 210),
      child: Material(
        color: isActive ? activeBg : Colors.transparent,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.m3Sm)),
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.m3Sm)),
          child: Padding(
            padding: EdgeInsets.only(
              left: showClose ? AppSpacing.x2 : 6,
              right: showClose ? 2 : 6,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildLeadingIcon(fg),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    tab.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyXs.copyWith(
                      color: fg,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (showClose)
                  InkWell(
                    onTap: onClose,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(PhosphorIcons.x, size: 13, color: fg),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeadingIcon(Color fg) {
    switch (tab.url) {
      case 'dab://settings':
        return Icon(PhosphorIcons.gear, size: 14, color: fg);
      case 'dab://downloads':
        return Icon(PhosphorIcons.downloadSimple, size: 14, color: fg);
      case 'dab://bookmarks':
        return Icon(PhosphorIcons.bookmarksSimple, size: 14, color: fg);
      case 'dab://history':
        return Icon(PhosphorIcons.clockCounterClockwise, size: 14, color: fg);
    }
    if (isPrivate) {
      return Icon(PhosphorIcons.detective, size: 14, color: fg);
    }
    final host = Uri.tryParse(tab.url)?.host ?? '';
    if (host.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Image.network(
          'https://www.google.com/s2/favicons?domain=$host&sz=64',
          width: 14,
          height: 14,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(PhosphorIcons.globe, size: 14, color: fg),
        ),
      );
    }
    return Icon(PhosphorIcons.globe, size: 14, color: fg);
  }
}
