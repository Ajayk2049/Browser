import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_spacing.dart';
import 'browser_overflow_menu.dart';

/// Desktop-style navigation controls flanking the address bar on tablets.
class TabletNavigationBar extends StatelessWidget {
  final bool canGoBack;
  final bool canGoForward;
  final bool isHome;
  final bool isPrivate;
  final bool isAppFullScreen;
  final bool isDesktopMode;
  final bool canShare;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onHome;
  final VoidCallback onShare;
  final VoidCallback onDownloads;
  final VoidCallback onBookmarks;
  final ValueChanged<BrowserMenuAction> onMenuAction;
  final Widget addressBar;

  const TabletNavigationBar({
    super.key,
    required this.canGoBack,
    required this.canGoForward,
    required this.isHome,
    required this.isPrivate,
    required this.isAppFullScreen,
    required this.isDesktopMode,
    required this.canShare,
    required this.onBack,
    required this.onForward,
    required this.onHome,
    required this.onShare,
    required this.onDownloads,
    required this.onBookmarks,
    required this.onMenuAction,
    required this.addressBar,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fg = isPrivate ? Colors.white : colorScheme.onSurface;
    final disabledFg = isPrivate
        ? Colors.white.withValues(alpha: 0.35)
        : colorScheme.onSurfaceVariant.withValues(alpha: 0.38);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
      child: Row(
        children: [
          IconButton(
            onPressed: canGoBack ? onBack : null,
            tooltip: 'Back',
            icon: Icon(PhosphorIcons.arrowLeft, size: 20, color: canGoBack ? fg : disabledFg),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: canGoForward ? onForward : null,
            tooltip: 'Forward',
            icon: Icon(PhosphorIcons.arrowRight, size: 20, color: canGoForward ? fg : disabledFg),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: onHome,
            tooltip: 'Home',
            icon: Icon(
              PhosphorIcons.house,
              size: 20,
              color: isHome ? colorScheme.primary : fg,
            ),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: AppSpacing.x1),
          Expanded(child: addressBar),
          const SizedBox(width: AppSpacing.x1),
          IconButton(
            onPressed: canShare ? onShare : null,
            tooltip: 'Share',
            icon: Icon(PhosphorIcons.shareNetwork, size: 20, color: canShare ? fg : disabledFg),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: onDownloads,
            tooltip: 'Downloads',
            icon: Icon(PhosphorIcons.downloadSimple, size: 20, color: fg),
            visualDensity: VisualDensity.compact,
          ),
          BrowserMenuPopup(
            onSelected: onMenuAction,
            canGoForward: canGoForward,
            isAppFullScreen: isAppFullScreen,
            isHome: isHome,
            isDesktopMode: isDesktopMode,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(PhosphorIcons.dotsThreeVertical, size: 20, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
