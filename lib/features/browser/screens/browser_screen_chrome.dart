part of 'browser_screen.dart';

/// Fullscreen, immersive system UI and browser chrome visibility state.
mixin _BrowserChromeMixin on _BrowserCoreMixin, State<BrowserScreen> {
  void _setFullScreen(bool fullScreen) {
    if (_isFullScreen != fullScreen) {
      setState(() => _isFullScreen = fullScreen);
    }
    if (!fullScreen) _setChromeVisible(true);
    // Always re-apply, even when the flag is already false: this also repairs
    // system bars left hidden by a previous immersive/fullscreen session.
    unawaited(_setSystemImmersive(fullScreen || _isAppFullScreen));
    if (!fullScreen) {
      _fullscreenAspect = null;
      _applyFullscreenOrientation(null);
    } else if (_fullscreenAspect != null) {
      _applyFullscreenOrientation(_fullscreenAspect);
    }
  }

  bool get _shouldPinChrome =>
      _activeTab.isHome ||
      _activeTab.isInternalPage ||
      _activeTab.pageError != null ||
      _isFindInPageVisible ||
      _isFullScreen ||
      _isAddressBarFocused;

  void _setChromeVisible(bool visible) {
    _ensureMenuCardMounted();
    final target = _shouldPinChrome ? true : visible;
    if (_isChromeVisible == target) return;
    // The bars are driven by _chromeController; avoid a full BrowserScreen
    // rebuild on every scroll-driven chrome toggle.
    _isChromeVisible = target;
    // Classic HC synchronizes the whole Flutter surface with GeckoView on
    // every animation frame. Snap the chrome there; the native page
    // translation still animates smoothly. HCPP keeps the animation.
    if (PlatformViewRendering.useHcpp) {
      _chromeController.animateTo(target ? 1.0 : 0.0);
    } else {
      _chromeController.value = target ? 1.0 : 0.0;
    }
    if (!_activeTab.isHome) {
      _activeTab.controller.setChromeVisible(target);
    }
  }

  void _toggleAppFullScreen() {
    final enabled = !_isAppFullScreen;
    setState(() => _isAppFullScreen = enabled);
    unawaited(_setSystemImmersive(enabled || _isFullScreen));
  }

  Future<void> _setSystemImmersive(bool immersive) async {
    try {
      await SystemChrome.setEnabledSystemUIMode(
        immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } catch (_) {}
    // Flutter does not always clear immersiveSticky on newer Android builds,
    // so also let the native insets controller show/hide the bars explicitly.
    try {
      await _channel.invokeMethod('setImmersiveSystemUi', {'enabled': immersive});
    } catch (_) {}
  }

  void _onFullscreenChanged(Map<String, dynamic> event) {
    if (!mounted) return;
    debugPrint('[Fullscreen] native event: $event');
    final isFullscreen = event['fullscreen'] as bool? ?? false;
    if (!isFullscreen) {
      // Some sites exit fullscreen without Gecko's onFullScreen(false) reaching
      // us; treat the page event as the authoritative cleanup in that case.
      _setFullScreen(false);
      return;
    }
    final width = (event['width'] as num?)?.toDouble() ?? 0;
    final height = (event['height'] as num?)?.toDouble() ?? 0;
    if (width <= 0 || height <= 0) return;
    _fullscreenAspect = width / height;
    if (_isFullScreen) _applyFullscreenOrientation(_fullscreenAspect);
  }

  Future<void> _applyFullscreenOrientation(double? aspectRatio) async {
    String? target;
    if (aspectRatio != null && aspectRatio > 0) {
      const landscapeThreshold = 16 / 9;
      const portraitThreshold = 9 / 16;
      if (aspectRatio >= landscapeThreshold - 0.01) {
        target = 'landscape';
      } else if (aspectRatio <= portraitThreshold + 0.01) {
        target = 'portrait';
      }
    }
    if (_fullscreenOrientation == target) return;
    _fullscreenOrientation = target;
    debugPrint('[Fullscreen] orientation=$target ratio=$aspectRatio');
    if (target == 'landscape') {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else if (target == 'portrait') {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations(const []);
    }
  }

  void _openMenu() {
    if (_isMenuOpen) return;
    setState(() {
      _isMenuOpen = true;
      // Fallback: if the offstage warm-up did not run, mount now so the tap
      // always shows the menu.
      _menuCardMounted = true;
    });
  }

  void _closeMenu() {
    if (!_isMenuOpen) return;
    setState(() => _isMenuOpen = false);
  }

  /// Mount the menu offstage as soon as a web tab is active so its first
  /// layout/text pass happens during page setup, not on the user's first tap.
  void _ensureMenuCardMounted() {
    if (_menuCardMounted || _activeTab.isHome || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _menuCardMounted || _activeTab.isHome) return;
      final warmPaint = !PlatformViewRendering.useHcpp;
      setState(() {
        _menuCardMounted = true;
        _menuPaintWarmup = warmPaint;
      });
      if (warmPaint) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _menuPaintWarmup) {
            setState(() => _menuPaintWarmup = false);
          }
        });
      }
    });
  }
}
