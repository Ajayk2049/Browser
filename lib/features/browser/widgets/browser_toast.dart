import 'dart:async';
import 'package:flutter/material.dart';
import '../../../theme/tokens/app_typography.dart';
import '../utils/platform_view_rendering.dart';

/// Monochrome floating toast matching the app UI, rendered on the root overlay
/// so it appears cleanly above webpages and modal bottom sheets and vanishes
/// automatically after [duration] (default 3 seconds).
class BrowserToast {
  BrowserToast._();

  static OverlayEntry? _activeEntry;

  static void dismiss() {
    _activeEntry?.remove();
    _activeEntry = null;
  }

  static void show(
    BuildContext context, {
    required String message,
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
    bool top = false,
    Duration duration = const Duration(seconds: 3),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    dismiss();

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayCtx) => _BrowserToastOverlay(
        message: message,
        icon: icon,
        actionLabel: actionLabel,
        onAction: onAction,
        top: top,
        duration: duration,
        onDismissed: () {
          if (_activeEntry == entry) {
            entry.remove();
            _activeEntry = null;
          }
        },
      ),
    );
    _activeEntry = entry;
    overlay.insert(entry);
  }
}

class _BrowserToastOverlay extends StatefulWidget {
  final String message;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool top;
  final Duration duration;
  final VoidCallback onDismissed;

  const _BrowserToastOverlay({
    required this.message,
    required this.icon,
    required this.actionLabel,
    required this.onAction,
    required this.top,
    required this.duration,
    required this.onDismissed,
  });

  @override
  State<_BrowserToastOverlay> createState() => _BrowserToastOverlayState();
}

class _BrowserToastOverlayState extends State<_BrowserToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  Timer? _autoDismissTimer;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 150),
    );
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: Offset(0, widget.top ? -0.35 : 0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    if (PlatformViewRendering.useHcpp) {
      _controller.forward();
    } else {
      // Snap over GeckoView on classic HC; the slide/fade would force a
      // full-frame native surface sync for every frame.
      _controller.value = 1.0;
    }
    _autoDismissTimer = Timer(widget.duration, _close);
  }

  Future<void> _close() async {
    if (_isClosing || !mounted) return;
    _isClosing = true;
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    if (!PlatformViewRendering.useHcpp) {
      widget.onDismissed();
      return;
    }
    await _controller.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final padding = MediaQuery.paddingOf(context);
    final insets = MediaQuery.viewInsetsOf(context);

    final bg = isDark ? const Color(0xFF131722) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF272E3F) : const Color(0xFFE2E8F0);
    final fg = isDark ? Colors.white : const Color(0xFF0F172A);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final pillBg = isDark ? Colors.white : const Color(0xFF0F172A);
    final pillFg = isDark ? const Color(0xFF0C0E14) : Colors.white;

    return Positioned(
      top: widget.top ? padding.top + 12.0 : null,
      bottom: widget.top
          ? null
          : (insets.bottom > 0 ? insets.bottom + 12.0 : padding.bottom + 76.0),
      left: 16.0,
      right: 16.0,
      child: IgnorePointer(
        ignoring: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420.0),
            child: SlideTransition(
              position: _slide,
              child: FadeTransition(
                opacity: _opacity,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14.0, 10.0, 10.0, 10.0),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(16.0),
                      border: Border.all(color: border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.12),
                          blurRadius: 18.0,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, size: 18.0, color: muted),
                          const SizedBox(width: 10.0),
                        ],
                        Expanded(
                          child: Text(
                            widget.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyMd.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w500,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (widget.actionLabel != null && widget.onAction != null) ...[
                          const SizedBox(width: 10.0),
                          InkWell(
                            onTap: () {
                              widget.onAction?.call();
                              _close();
                            },
                            borderRadius: BorderRadius.circular(999.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12.0,
                                vertical: 6.0,
                              ),
                              decoration: BoxDecoration(
                                color: pillBg,
                                borderRadius: BorderRadius.circular(999.0),
                              ),
                              child: Text(
                                widget.actionLabel!,
                                style: AppTypography.bodySm.copyWith(
                                  color: pillFg,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ] else
                          const SizedBox(width: 4.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
