part of 'browser_screen.dart';

/// Shared state and helpers used by every browser-screen concern.
///
/// This mixin owns the tab pools, controllers, notifiers and the small
/// cross-cutting helpers (persistence, cache pruning, toasts) that the
/// chrome, media, navigation and view mixins all need.
mixin _BrowserCoreMixin on State<BrowserScreen> {
  late final TextEditingController _urlController;
  late final FocusNode _urlFocusNode;
  late final AnimationController _chromeController;
  late final Animation<double> _chromeAnimation;
  final List<BrowserTabSession> _normalTabs = [], _privateTabs = [];
  final List<DetectedMedia> _detectedMedia = [];

  /// Reuse tab platform-view widgets while their structural inputs are
  /// unchanged. Page progress/title/media events then cost one small chrome
  /// rebuild instead of rebuilding every mounted GeckoView.
  final Map<String, _CachedTabView> _tabViewCache = {};
  final ValueNotifier<double?> _loadProgressNotifier = ValueNotifier<double?>(null);
  final ValueNotifier<int> _mediaVersionNotifier = ValueNotifier<int>(0);
  Timer? _mediaSyncTimer;
  Timer? _persistTabsTimer;
  bool _isPrivateMode = false, _isFindInPageVisible = false, _isFullScreen = false, _isAppFullScreen = false;
  bool _isChromeVisible = true, _isAddressBarFocused = false, _isTabsSheetOpen = false;
  bool _isMenuOpen = false;
  bool _menuCardMounted = false;
  bool _menuPaintWarmup = false;
  Widget? _menuOverlayWidget;
  String _menuOverlayKey = '';
  late String _activeTabId;
  String? _lastCheckedVideoId;
  String? _detectingVideoId;
  bool _isDetectingMedia = false;
  int _tabSequence = 0, _findCurrent = 0, _findTotal = 0;
  String _findQuery = '';
  double? _fullscreenAspect;
  String? _fullscreenOrientation;
  double? _lastChromeMetricsInset;
  bool? _lastChromeMetricsKeyboardOpen;

  SearchEngine get _selectedEngine => SearchEngineSettingsService.instance.settings.defaultEngine;
  List<BrowserTabSession> get _activeTabs => _isPrivateMode ? _privateTabs : _normalTabs;
  BrowserTabSession get _activeTab => _activeTabs.firstWhere(
        (t) => t.id == _activeTabId,
        orElse: () => _activeTabs.isNotEmpty ? _activeTabs.first : _createTab(_homeUrl, _isPrivateMode),
      );

  BrowserTabSession _createTab([String url = _homeUrl, bool isPrivate = false, bool isDesktopMode = false]) {
    final tab = BrowserTabSession(id: 'tab-${_tabSequence++}', controller: GeckoBrowserController(), url: url, isPrivate: isPrivate)
      ..isDesktopMode = isDesktopMode;
    if (isPrivate) {
      _privateTabs.add(tab);
      _notifyPrivateCount();
    } else {
      _normalTabs.add(tab);
    }
    return tab;
  }

  void _persistTabs() {
    _persistTabsTimer?.cancel();
    TabPersistenceService.instance.saveSession(
      [
        for (final t in _normalTabs)
          if (!t.isHome && UrlHelper.isDisplayableWebUrl(t.url))
            TabPersistenceRecord(
              id: t.id,
              url: t.url,
              title: t.title,
              lastAccessedAtMs: t.lastAccessedAtMs,
            ),
      ],
      activeTabUrl: _isPrivateMode || _activeTab.isHome || !UrlHelper.isDisplayableWebUrl(_activeTab.url) ? null : _activeTab.url,
    );
  }

  void _schedulePersistTabs() {
    if (_isPrivateMode) return;
    _persistTabsTimer?.cancel();
    _persistTabsTimer = Timer(const Duration(milliseconds: 150), () {
      if (mounted && !_isPrivateMode) _persistTabs();
    });
  }

  void _notifyPrivateCount() => _channel.invokeMethod('updatePrivateNotification', {'count': _privateTabs.length});

  void _syncLoadProgress() {
    _loadProgressNotifier.value = _activeTab.isLoading ? _activeTab.progress.clamp(0.05, 1.0) : null;
  }

  /// Push the current system-navigation/keyboard metrics to every live
  /// GeckoView so its page viewport matches the area between the app's bars.
  void _syncChromeMetrics() {
    if (!mounted) return;
    final mq = MediaQuery.of(context);
    final inset = mq.padding.bottom;
    final keyboardOpen = mq.viewInsets.bottom > 0;
    if (_lastChromeMetricsInset == inset && _lastChromeMetricsKeyboardOpen == keyboardOpen) return;
    _lastChromeMetricsInset = inset;
    _lastChromeMetricsKeyboardOpen = keyboardOpen;
    for (final tab in <BrowserTabSession>[..._normalTabs, ..._privateTabs]) {
      unawaited(tab.controller.setChromeMetrics(inset, keyboardOpen: keyboardOpen));
    }
  }

  void _syncData() {
    // Only home content changed; keep live GeckoView widgets cached.
    _tabViewCache.removeWhere((_, cached) => cached.isHome);
    if (mounted) setState(() {});
  }

  void _showToast(String message, {IconData? icon}) {
    if (!mounted) return;
    BrowserToast.show(context, message: message, icon: icon);
  }

  Future<void> _promptDownload(String url) async => BrowserShortcutHelper.promptDownload(context, url);

  void _pruneTabViewCache() {
    final liveIds = <String>{
      for (final t in _normalTabs) t.id,
      for (final t in _privateTabs) t.id,
    };
    _tabViewCache.removeWhere((id, _) => !liveIds.contains(id));
  }
}

/// Structural inputs that require rebuilding a tab's platform-view widget.
class _CachedTabView {
  final Widget view;
  final bool isActive;
  final bool isLoaded;
  final bool isHome;
  final bool isDesktopMode;
  final bool hasError;
  final bool keyboardOpen;
  final bool isFullScreen;
  final double bottomInset;

  const _CachedTabView({
    required this.view,
    required this.isActive,
    required this.isLoaded,
    required this.isHome,
    required this.isDesktopMode,
    required this.hasError,
    required this.keyboardOpen,
    required this.isFullScreen,
    required this.bottomInset,
  });
}
