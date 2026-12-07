import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Chooses the fastest available Android platform-view rendering strategy and
/// exposes a single policy for overlays that are drawn above GeckoView.
///
/// Classic Hybrid Composition synchronizes Flutter's surface with the native
/// view hierarchy every frame. Any Flutter animation above GeckoView (chrome,
/// menus, sheets, toasts, route transitions) therefore pays a full-frame
/// native/Flutter sync. HCPP (Android 14+/Vulkan/Impeller) lets SurfaceFlinger
/// composite both surfaces directly and keeps those animations cheap.
class PlatformViewRendering {
  PlatformViewRendering._();

  /// Set `DAB_DISABLE_HCPP=true` to force the legacy path for debugging.
  static const bool _disabledByBuild = bool.fromEnvironment('DAB_DISABLE_HCPP');

  static bool _hcppSupported = false;

  static bool get useHcpp => !_disabledByBuild && _hcppSupported;

  /// On classic HC, animations above GeckoView are replaced by an instant
  /// transition. That is always smoother than a visibly janky animation.
  static bool get useHeavyOverlayAnimations => useHcpp;

  /// A bottom-sheet/dialog animation style that snaps on classic HC.
  static AnimationStyle? get overlayAnimationStyle =>
      useHeavyOverlayAnimations ? null : AnimationStyle.noAnimation;

  static Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (_disabledByBuild) {
      if (kDebugMode) debugPrint('[PlatformView] HCPP disabled by build flag');
      return;
    }
    try {
      _hcppSupported = await HybridAndroidViewController.checkIfSupported()
          .timeout(const Duration(milliseconds: 750), onTimeout: () => false);
    } catch (_) {
      _hcppSupported = false;
    }
    if (kDebugMode) {
      debugPrint('[PlatformView] HCPP supported: $_hcppSupported');
    }
  }
}
