import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../theme/tokens/app_motion.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';

/// Actions exposed by the browser's menu.
enum BrowserMenuAction {
  forward(PhosphorIcons.arrowRight, 'Forward'),
  findInPage(PhosphorIcons.magnifyingGlassPlus, 'Find in page'),
  desktopMode(PhosphorIcons.desktop, 'Desktop mode'),
  fullScreen(PhosphorIcons.arrowsOut, 'Full screen'),
  saveAsPdf(PhosphorIcons.filePdf, 'Save as PDF'),
  printPage(PhosphorIcons.printer, 'Print'),
  addToHomeScreen(PhosphorIcons.appWindow, 'Add to Home screen'),
  history(PhosphorIcons.clockCounterClockwise, 'History'),
  bookmarks(PhosphorIcons.bookmarksSimple, 'Bookmarks'),
  settings(PhosphorIcons.gearSix, 'Settings');

  const BrowserMenuAction(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// Material 3 Expressive popup menu trigger anchored to the bottom bar Menu button.
/// Animates floating above the bottom bar without obscuring the menu button.
/// Complies with rules.md §13, §25.1, §25.2, §25.7, and §29.2 (< 250 lines).
class BrowserMenuPopup extends StatelessWidget {
  final ValueChanged<BrowserMenuAction> onSelected;
  final Widget child;
  final bool canGoForward;
  final bool isAppFullScreen;
  final bool isHome;
  final bool isDesktopMode;

  const BrowserMenuPopup({
    super.key,
    required this.onSelected,
    required this.child,
    this.canGoForward = false,
    this.isAppFullScreen = false,
    this.isHome = false,
    this.isDesktopMode = false,
  });

  /// Opens the animated browser menu floating directly above the Menu button.
  static Future<BrowserMenuAction?> show(
    BuildContext context, {
    required ValueChanged<BrowserMenuAction> onSelected,
    bool canGoForward = false,
    bool isAppFullScreen = false,
    bool isHome = false,
    bool isDesktopMode = false,
  }) {
    final renderBox = context.findRenderObject() as RenderBox?;
    final size = MediaQuery.sizeOf(context);
    final buttonRect = renderBox != null
        ? renderBox.localToGlobal(Offset.zero) & renderBox.size
        : Rect.fromLTWH(size.width * 0.8, size.height - 64, size.width * 0.2, 64);
    final theme = Theme.of(context);

    return Navigator.of(context).push<BrowserMenuAction>(
      _BrowserMenuRoute(
        buttonRect: buttonRect,
        onSelected: onSelected,
        canGoForward: canGoForward,
        isAppFullScreen: isAppFullScreen,
        isHome: isHome,
        isDesktopMode: isDesktopMode,
        isDark: theme.brightness == Brightness.dark,
        colorScheme: theme.colorScheme,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (ctx) => InkWell(
        borderRadius: BorderRadius.circular(AppRadius.m3Sm),
        onTap: () => show(
          ctx,
          onSelected: onSelected,
          canGoForward: canGoForward,
          isAppFullScreen: isAppFullScreen,
          isHome: isHome,
          isDesktopMode: isDesktopMode,
        ),
        child: child,
      ),
    );
  }
}

class _BrowserMenuRoute extends PopupRoute<BrowserMenuAction> {
  final Rect buttonRect;
  final ValueChanged<BrowserMenuAction> onSelected;
  final bool canGoForward;
  final bool isAppFullScreen;
  final bool isHome;
  final bool isDesktopMode;
  final bool isDark;
  final ColorScheme colorScheme;

  _BrowserMenuRoute({
    required this.buttonRect,
    required this.onSelected,
    required this.canGoForward,
    required this.isAppFullScreen,
    required this.isHome,
    required this.isDesktopMode,
    required this.isDark,
    required this.colorScheme,
  });

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.15);
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Dismiss menu';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 240);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final size = MediaQuery.sizeOf(context);
    const menuWidth = 224.0;
    const rightMargin = 12.0;
    final menuLeft = (size.width - rightMargin - menuWidth).clamp(0.0, size.width);
    final originX = ((buttonRect.center.dx - menuLeft) / menuWidth).clamp(0.0, 1.0);

    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
        reverseCurve: Curves.easeIn,
      ),
      child: ScaleTransition(
        alignment: Alignment(originX * 2 - 1, 1.0),
        scale: Tween<double>(begin: 0.15, end: 1.0).animate(
          CurvedAnimation(
            parent: animation,
            curve: AppMotion.spring,
            reverseCurve: Curves.easeInCubic,
          ),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final size = MediaQuery.sizeOf(context);
    return Stack(
      children: [
        Positioned(
          bottom: size.height - buttonRect.top + 8.0,
          right: 12.0,
          width: 224.0,
          child: _BrowserMenuCard(
            isDark: isDark,
            colorScheme: colorScheme,
            canGoForward: canGoForward,
            isAppFullScreen: isAppFullScreen,
            isHome: isHome,
            isDesktopMode: isDesktopMode,
            onAction: (a) {
              Navigator.of(context).pop();
              onSelected(a);
            },
          ),
        ),
      ],
    );
  }
}

class _BrowserMenuCard extends StatelessWidget {
  final bool isDark;
  final ColorScheme colorScheme;
  final bool canGoForward;
  final bool isAppFullScreen;
  final bool isHome;
  final bool isDesktopMode;
  final ValueChanged<BrowserMenuAction> onAction;

  const _BrowserMenuCard({
    required this.isDark,
    required this.colorScheme,
    required this.canGoForward,
    required this.isAppFullScreen,
    required this.isHome,
    required this.isDesktopMode,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF161B26) : const Color(0xFFFFFFFF);
    final border = isDark
        ? const Color(0xFF263042)
        : colorScheme.outlineVariant.withValues(alpha: 0.55);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.m3Lg),
          border: Border.all(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildItem(BrowserMenuAction.forward, enabled: canGoForward),
              _buildItem(BrowserMenuAction.findInPage),
              if (!isHome) _buildItem(BrowserMenuAction.desktopMode),
              _buildItem(BrowserMenuAction.fullScreen),
              if (!isHome) ...[
                Divider(height: 1, thickness: 1, color: border),
                _buildItem(BrowserMenuAction.saveAsPdf),
                _buildItem(BrowserMenuAction.printPage),
                _buildItem(BrowserMenuAction.addToHomeScreen),
              ],
              Divider(height: 1, thickness: 1, color: border),
              for (final a in const [
                BrowserMenuAction.history,
                BrowserMenuAction.bookmarks,
              ])
                _buildItem(a),
              Divider(height: 1, thickness: 1, color: border),
              _buildItem(BrowserMenuAction.settings),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItem(BrowserMenuAction action, {bool enabled = true}) {
    final iconColor = enabled ? colorScheme.onSurfaceVariant : colorScheme.onSurface.withValues(alpha: 0.3);
    final textColor = enabled ? colorScheme.onSurface : colorScheme.onSurface.withValues(alpha: 0.35);
    final isFullScreenAction = action == BrowserMenuAction.fullScreen;
    final isDesktopAction = action == BrowserMenuAction.desktopMode;
    final label = isFullScreenAction && isAppFullScreen
        ? 'Exit full screen'
        : (isDesktopAction && isDesktopMode ? 'Mobile mode' : action.label);
    final icon = isFullScreenAction && isAppFullScreen
        ? PhosphorIcons.arrowsIn
        : (isDesktopAction && isDesktopMode ? PhosphorIcons.deviceMobile : action.icon);
    return InkWell(
      onTap: enabled ? () => onAction(action) : null,
      child: SizedBox(
        height: 44,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x3),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: AppSpacing.x3),
              Expanded(
                child: Text(
                  label,
                  style: AppTypography.bodyMd.copyWith(
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Backwards-compatibility alias.
typedef BrowserOverflowMenu = BrowserMenuPopup;
