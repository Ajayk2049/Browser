import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'dart:async';
import '../../../theme/tokens/app_motion.dart';
import '../../../theme/tokens/app_radius.dart';
import '../../../theme/tokens/app_spacing.dart';
import '../../../theme/tokens/app_typography.dart';
import '../utils/platform_view_rendering.dart';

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

/// In-tree browser menu overlay. Rendering the menu inside the browser's
/// existing Flutter scene avoids allocating a new Navigator route/overlay over
/// GeckoView, which was the source of the first-open hitch on classic HC.
class BrowserMenuOverlay extends StatelessWidget {
  final bool canGoForward;
  final bool isAppFullScreen;
  final bool isHome;
  final bool isDesktopMode;
  final double bottom;
  final VoidCallback onDismiss;
  final ValueChanged<BrowserMenuAction> onSelected;

  const BrowserMenuOverlay({
    super.key,
    required this.canGoForward,
    required this.isAppFullScreen,
    required this.isHome,
    required this.isDesktopMode,
    required this.onDismiss,
    required this.onSelected,
    this.bottom = 73.0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = _BrowserMenuCard(
      isDark: theme.brightness == Brightness.dark,
      colorScheme: theme.colorScheme,
      canGoForward: canGoForward,
      isAppFullScreen: isAppFullScreen,
      isHome: isHome,
      isDesktopMode: isDesktopMode,
      onAction: onSelected,
    );

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.15),
            ),
          ),
        ),
        Positioned(
          right: 12.0,
          bottom: bottom,
          width: 224.0,
          child: card,
        ),
      ],
    );
  }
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

  /// Builds and paints the menu route once, nearly invisibly, so the first
  /// real open does not pay the cold route/overlay/first-glyph cost.
  static Future<void> prewarm(
    BuildContext context, {
    required bool canGoForward,
    required bool isHome,
    required bool isDesktopMode,
    required bool isAppFullScreen,
  }) async {
    if (PlatformViewRendering.useHcpp) return;
    final size = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final navigator = Navigator.of(context);
    final route = _BrowserMenuRoute(
      buttonRect: Rect.fromLTWH(size.width - 236, size.height - 80, 224, 64),
      onSelected: (_) {},
      canGoForward: canGoForward,
      isAppFullScreen: isAppFullScreen,
      isHome: isHome,
      isDesktopMode: isDesktopMode,
      isDark: theme.brightness == Brightness.dark,
      colorScheme: theme.colorScheme,
      prewarm: true,
    );
    unawaited(navigator.push(route));
    await Future<void>.delayed(const Duration(milliseconds: 48));
    if (navigator.canPop()) navigator.pop();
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
  final bool prewarm;

  _BrowserMenuRoute({
    required this.buttonRect,
    required this.onSelected,
    required this.canGoForward,
    required this.isAppFullScreen,
    required this.isHome,
    required this.isDesktopMode,
    required this.isDark,
    required this.colorScheme,
    this.prewarm = false,
  });

  @override
  Color? get barrierColor => prewarm
      ? const Color(0x01000000)
      : Colors.black.withValues(alpha: 0.15);
  @override
  bool get barrierDismissible => !prewarm;
  @override
  String? get barrierLabel => 'Dismiss menu';
  @override
  Duration get transitionDuration => PlatformViewRendering.useHcpp
      ? AppMotion.fast
      : Duration.zero;
  @override
  Duration get reverseTransitionDuration => PlatformViewRendering.useHcpp
      ? const Duration(milliseconds: 90)
      : Duration.zero;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Classic HC synchronizes the whole Flutter surface with GeckoView on
    // every animated frame. Snap menu overlays there instead of animating;
    // HCPP keeps the short fade/scale.
    if (!PlatformViewRendering.useHcpp) return child;

    final size = MediaQuery.sizeOf(context);
    const menuWidth = 224.0;
    const rightMargin = 12.0;
    final menuLeft = (size.width - rightMargin - menuWidth).clamp(0.0, size.width);
    final originX = ((buttonRect.center.dx - menuLeft) / menuWidth).clamp(0.0, 1.0);

    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
        reverseCurve: Curves.easeIn,
      ),
      child: ScaleTransition(
        alignment: Alignment(originX * 2 - 1, 1.0),
        scale: Tween<double>(begin: 0.94, end: 1.0).animate(
          CurvedAnimation(
            parent: animation,
            curve: AppMotion.easeOut,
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
    final openDownward = buttonRect.top < size.height * 0.45;
    final page = Stack(
      children: [
        Positioned(
          top: openDownward ? buttonRect.bottom + 8.0 : null,
          bottom: openDownward ? null : size.height - buttonRect.top + 8.0,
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
              // Let the menu route leave the tree before building a heavy
              // destination (settings/downloads); otherwise both build in
              // the same frame and cause a visible hitch.
              WidgetsBinding.instance.addPostFrameCallback((_) => onSelected(a));
            },
          ),
        ),
      ],
    );
    if (!prewarm) return page;
    // Nearly invisible warm-up paint; IgnorePointer keeps it inert.
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Opacity(opacity: 0.01, child: page),
      ),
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

    final card = Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.m3Lg),
        side: BorderSide(color: border),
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
              _buildItem(BrowserMenuAction.saveAsPdf),
              _buildItem(BrowserMenuAction.printPage),
              _buildItem(BrowserMenuAction.addToHomeScreen),
            ],
            for (final a in const [
              BrowserMenuAction.history,
              BrowserMenuAction.bookmarks,
            ])
              _buildItem(a),
            _buildItem(BrowserMenuAction.settings),
          ],
        ),
      ),
    );

    if (PlatformViewRendering.useHcpp) return card;
    // No ripple animation over GeckoView on classic HC.
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: card,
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
