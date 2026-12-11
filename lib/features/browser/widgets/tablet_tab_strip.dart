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
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.x1),
              itemBuilder: (context, index) {
                final tab = tabs[index];
                final active = tab.id == activeTabId;
                return _TabPill(
                  tab: tab,
                  isActive: active,
                  isPrivate: isPrivate,
                  onTap: () => onSelectTab(tab.id),
                  onClose: () => onCloseTab(tab.id),
                );
              },
            ),
          ),
          const SizedBox(width: AppSpacing.x1),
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
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _TabPill({
    required this.tab,
    required this.isActive,
    required this.isPrivate,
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
            padding: const EdgeInsets.only(left: AppSpacing.x3, right: AppSpacing.x1),
            child: Row(
              children: [
                Icon(
                  isPrivate ? PhosphorIcons.detective : PhosphorIcons.globe,
                  size: 14,
                  color: fg,
                ),
                const SizedBox(width: AppSpacing.x2),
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
}
