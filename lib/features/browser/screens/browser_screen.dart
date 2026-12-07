import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../settings/services/browser_behavior_settings_service.dart';
import '../../settings/services/homepage_settings_service.dart';
import '../../settings/services/search_engine_settings_service.dart';
import '../../settings/services/tab_settings_service.dart';
import '../../settings/services/web_extension_service.dart';
import '../models/app_link_prompt_request.dart';
import '../models/browser_context_element.dart';
import '../models/browser_tab.dart';
import '../models/search_engine.dart';
import '../services/bookmarks_service.dart';
import '../services/media_sniffer_service.dart';
import '../services/quick_links_service.dart';
import '../services/tab_persistence_service.dart';
import '../services/youtube_grabber_service.dart';
import '../utils/platform_view_rendering.dart';
import '../utils/url_helper.dart';
import '../widgets/app_link_prompt_sheet.dart';
import '../widgets/browser_address_bar.dart';
import '../widgets/browser_bottom_bar.dart';
import '../widgets/browser_context_menu_sheet.dart';
import '../widgets/browser_error_view.dart';
import '../widgets/browser_home_view.dart';
import '../widgets/browser_overflow_menu.dart';
import '../widgets/browser_shortcut_helper.dart';
import '../widgets/browser_tab_viewport.dart';
import '../widgets/browser_toast.dart';
import '../widgets/find_in_page_bar.dart';
import '../widgets/floating_media_grabber_button.dart';
import '../widgets/page_security_sheet.dart';
import '../widgets/private_home_view.dart';

/// Pure native GeckoView browser screen with direct delegate control.
/// Governed by rules.md Â§13, Â§25.1, Â§25.2, Â§25.7, and Â§29.2 (< 300 lines).
class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> with WidgetsBindingObserver, TickerProviderStateMixin {
  static const String _homeUrl = 'Welcome to Dab Browser';
  static const MethodChannel _channel = MethodChannel('com.dab/downloader');
  static const double _topBarHeight = 60.0;
  static const double _bottomBarHeight = 65.0;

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
  StreamSubscription<Map<String, dynamic>>? _fullscreenSub;
  double? _fullscreenAspect;
  String? _fullscreenOrientation;

  SearchEngine get _selectedEngine => SearchEngineSettingsService.instance.settings.defaultEngine;
  List<BrowserTabSession> get _activeTabs => _isPrivateMode ? _privateTabs : _normalTabs;
  BrowserTabSession get _activeTab => _activeTabs.firstWhere((t) => t.id == _activeTabId, orElse: () => _activeTabs.isNotEmpty ? _activeTabs.first : _createTab(_homeUrl, _isPrivateMode));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _urlController = TextEditingController(text: '');
    _urlFocusNode = FocusNode();
    _chromeController = AnimationController(
      vsync: this,
      value: 1.0,
      duration: const Duration(milliseconds: 200),
    );
    _chromeAnimation = CurvedAnimation(
      parent: _chromeController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeOutCubic,
    );
    _activeTabId = _createTab().id;
    _initAndRestoreSession();
    BookmarksService.instance.addListener(_syncData);
    QuickLinksService.instance.addListener(_syncData);
    SearchEngineSettingsService.instance.addListener(_syncData);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'closeAllPrivateTabs') {
        _closeAllPrivateTabs();
      } else if (call.method == 'openExternalUrl') {
        final url = (call.arguments as String? ?? '').trim();
        if (url.isNotEmpty) _openInNewTab(url, isPrivate: false);
      }
    });
    unawaited(_consumePendingExternalUrl());
    MediaSnifferService.instance.genericStream.listen(_onGenericSniffedMedia);
    MediaSnifferService.instance.removedUrlStream.listen(_onRemovedSniffedUrl);
    MediaSnifferService.instance.stream.listen(_onSniffedMedia);
    _fullscreenSub = WebExtensionService.instance.fullscreenStream.listen(_onFullscreenChanged);
  }

  Future<void> _consumePendingExternalUrl() async {
    try {
      final url = await _channel.invokeMethod<String>('consumePendingExternalUrl');
      if (mounted && url != null && url.trim().isNotEmpty) {
        _openInNewTab(url.trim(), isPrivate: false);
      }
    } catch (_) {}
  }

  Future<void> _initAndRestoreSession() async {
    await Future.wait([
      HomepageSettingsService.instance.init(),
      TabSettingsService.instance.init(),
    ]);
    final autoCloseDays = TabSettingsService.instance.settings.autoClosePeriod.days;
    final snapshot = await TabPersistenceService.instance.loadSession(
      autoCloseAfterDays: autoCloseDays,
    );
    if (!mounted) return;
    setState(() {
      final hasExternalOrUserTab = _normalTabs.any((t) => !t.isHome);
      final restoredTabs = <BrowserTabSession>[];
      for (final rec in snapshot.tabs) {
        final tab = BrowserTabSession(
          id: 'tab-${_tabSequence++}',
          controller: GeckoBrowserController(),
          url: rec.url,
          lastAccessedAtMs: rec.lastAccessedAtMs,
        )..title = rec.title;
        _normalTabs.add(tab);
        restoredTabs.add(tab);
      }

      if (!hasExternalOrUserTab) {
        final hs = HomepageSettingsService.instance.settings;
        if (hs.startupMode == StartupMode.continueLast && restoredTabs.isNotEmpty) {
          final target = snapshot.activeTabUrl != null
              ? restoredTabs.firstWhere(
                  (t) => t.url == snapshot.activeTabUrl,
                  orElse: () => restoredTabs.last,
                )
              : restoredTabs.last;
          // Drop the initial blank placeholder home tab so restored tabs remain the session.
          _normalTabs.removeWhere((t) => t.isHome && t.id == _activeTabId);
          target.lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
          _activeTabId = target.id;
          _urlController.text = target.url;
        } else {
          final startupUrl = hs.resolvedStartupUrl;
          if (startupUrl != null && startupUrl.isNotEmpty) {
            _activeTab
              ..url = startupUrl
              ..lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
            _urlController.text = startupUrl;
          }
        }
      }
      _activeTab.isLoaded = true;
    });
  }

  void _persistTabs() {
    _persistTabsTimer?.cancel();
    TabPersistenceService.instance.saveSession(
      [
        for (final t in _normalTabs)
          if (!t.isHome)
            TabPersistenceRecord(
              id: t.id,
              url: t.url,
              title: t.title,
              lastAccessedAtMs: t.lastAccessedAtMs,
            ),
      ],
      activeTabUrl: _isPrivateMode || _activeTab.isHome ? null : _activeTab.url,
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

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mediaSyncTimer?.cancel();
    _persistTabsTimer?.cancel();
    _loadProgressNotifier.dispose();
    _mediaVersionNotifier.dispose();
    _fullscreenSub?.cancel();
    if (_isFullScreen || _isAppFullScreen) {
      unawaited(_setSystemImmersive(false));
      SystemChrome.setPreferredOrientations(const []);
    }
    _fullscreenOrientation = null;
    _isAppFullScreen = false;
    BookmarksService.instance.removeListener(_syncData); QuickLinksService.instance.removeListener(_syncData);
    SearchEngineSettingsService.instance.removeListener(_syncData);
    _chromeController.dispose();
    _urlFocusNode.dispose();
    _urlController.dispose(); super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving a fullscreen video alive in the background returns the user to a
    // black, chrome-less window with hidden system bars. Exit it while the
    // session is still around so the resume path can restore normal UI.
    final keepFullscreen = BrowserBehaviorSettingsService.instance.backgroundPlayEnabled;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (!_isPrivateMode) _persistTabs();
    }
    if ((state == AppLifecycleState.paused || state == AppLifecycleState.hidden) && _isMenuOpen) {
      _closeMenu();
    }
    if ((state == AppLifecycleState.paused || state == AppLifecycleState.hidden) && _isFullScreen && !keepFullscreen) {
      _activeTab.controller.exitFullScreen();
      if (mounted) _setFullScreen(false);
    } else if (state == AppLifecycleState.resumed && _isAppFullScreen) {
      // Re-apply the user-selected app fullscreen after Android restores the
      // window from the background. Wait for the first frame so the system-bar
      // transition does not race the Flutter/Gecko surface recovery.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isAppFullScreen) unawaited(_setSystemImmersive(true));
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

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

  void _syncData() {
    // Only home content changed; keep live GeckoView widgets cached.
    _tabViewCache.removeWhere((_, cached) => cached.isHome);
    if (mounted) setState(() {});
  }

  /// Media sniffers can emit bursts (especially after resume). Coalesce them
  /// into one rebuild instead of rebuilding the browser for every message.
  void _scheduleMediaSync() {
    if (!mounted) return;
    _mediaSyncTimer?.cancel();
    _mediaSyncTimer = Timer(const Duration(milliseconds: 50), () {
      if (mounted) _mediaVersionNotifier.value++;
    });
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

  Widget _menuOverlay() {
    final key = '${_activeTab.canGoForward}|$_isAppFullScreen|${_activeTab.isHome}|${_activeTab.isDesktopMode}';
    if (_menuOverlayWidget == null || _menuOverlayKey != key) {
      _menuOverlayKey = key;
      _menuOverlayWidget = BrowserMenuOverlay(
        canGoForward: _activeTab.canGoForward,
        isAppFullScreen: _isAppFullScreen,
        isHome: _activeTab.isHome,
        isDesktopMode: _activeTab.isDesktopMode,
        bottom: _bottomBarHeight + 8.0,
        onDismiss: _closeMenu,
        onSelected: (action) {
          _closeMenu();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _handleMenuAction(action);
          });
        },
      );
    }
    return _menuOverlayWidget!;
  }

  BrowserTabSession _createTab([String url = _homeUrl, bool isPrivate = false, bool isDesktopMode = false]) {
    final tab = BrowserTabSession(id: 'tab-${_tabSequence++}', controller: GeckoBrowserController(), url: url, isPrivate: isPrivate)
      ..isDesktopMode = isDesktopMode;
    if (isPrivate) { _privateTabs.add(tab); _notifyPrivateCount(); } else { _normalTabs.add(tab); }
    return tab;
  }

  void _handleSubmit(String rawInput) {
    if (rawInput == _homeUrl || rawInput == 'dab.app/home' || rawInput.trim().isEmpty) return _loadHome();
    final customUrl = SearchEngineSettingsService.instance.settings.customEngineUrl;
    final resolvedUrl = UrlHelper.resolveInput(rawInput, _selectedEngine, customQueryUrl: customUrl);
    if (resolvedUrl.isEmpty) return;
    if (UrlHelper.isDownloadable(resolvedUrl)) { _promptDownload(resolvedUrl); return; }
    if (Uri.tryParse(resolvedUrl) == null) return;
    _activeTab.controller.loadUrl(resolvedUrl);
    _lastCheckedVideoId = null;
    setState(() {
      _activeTab
        ..isLoaded = true
        ..error = null
        ..pageError = null
        ..url = resolvedUrl
        ..lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
      _urlController.text = resolvedUrl;
      _detectedMedia.clear();
    });
    _setChromeVisible(true);
    if (!_isPrivateMode) _persistTabs();
  }

  void _syncLoadProgress() {
    _loadProgressNotifier.value = _activeTab.isLoading ? _activeTab.progress.clamp(0.05, 1.0) : null;
  }

  void _loadHome() {
    _lastCheckedVideoId = null;
    setState(() {
      _activeTab..url = _homeUrl..title = 'Home'..error = null..pageError = null..isLoading = false..canGoForward = false;
      _urlController.text = ''; _detectedMedia.clear();
      if (!_isPrivateMode) _persistTabs();
    });
    _syncLoadProgress();
    _setChromeVisible(true);
  }

  Future<void> _promptDownload(String url) async => BrowserShortcutHelper.promptDownload(context, url);

  void _selectTab(String id, [bool? isPrivate]) {
    if (_isFindInPageVisible) { _isFindInPageVisible = false; _activeTab.controller.clearFindInPage(); }
    final oldTab = _activeTab;
    _lastCheckedVideoId = null;
    setState(() {
      if (isPrivate != null) _isPrivateMode = isPrivate;
      _activeTabId = id;
      _activeTab
        ..isLoaded = true
        ..lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
      _urlController.text = _activeTab.isHome ? '' : _activeTab.url;
      _detectedMedia..clear()..addAll(_activeTab.isHome ? const [] : MediaSnifferService.instance.buildGenericItemsForPage(_activeTab.url, pageTitle: _activeTab.title));
    });
    _syncLoadProgress();
    if (oldTab.id != _activeTab.id) {
      if (!oldTab.isHome) oldTab.controller.setActive(false);
      if (!_activeTab.isHome) _activeTab.controller.setActive(true);
      if (!_isPrivateMode) _persistTabs();
    }
    _setChromeVisible(true);
  }

  void _newTab([bool? isPrivate]) {
    if (_isFindInPageVisible) { _isFindInPageVisible = false; _activeTab.controller.clearFindInPage(); }
    final oldTab = _activeTab;
    _lastCheckedVideoId = null;
    setState(() {
      final priv = isPrivate ?? _isPrivateMode;
      _isPrivateMode = priv;
      final pool = priv ? _privateTabs : _normalTabs;
      final existingHome = pool.cast<BrowserTabSession?>().firstWhere((t) => t?.isHome ?? false, orElse: () => null);
      _activeTabId = (existingHome ?? _createTab(_homeUrl, priv)).id; _urlController.text = ''; _detectedMedia.clear();
    });
    _syncLoadProgress();
    if (oldTab.id != _activeTab.id && !oldTab.isHome) oldTab.controller.setActive(false);
    _setChromeVisible(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _urlFocusNode.requestFocus();
    });
  }

  void _openInNewTab(String url, {bool? isPrivate, bool isDesktopMode = false}) {
    if (url.trim().isEmpty) return;
    if (_isFindInPageVisible) { _isFindInPageVisible = false; _activeTab.controller.clearFindInPage(); }
    final oldTab = _activeTab;
    _lastCheckedVideoId = null;
    final priv = isPrivate ?? _isPrivateMode;
    setState(() {
      _isPrivateMode = priv;
      final tab = _createTab(url, priv, isDesktopMode)..isLoaded = true;
      _activeTabId = tab.id;
      _urlController.text = url;
      _detectedMedia.clear();
    });
    _syncLoadProgress();
    if (oldTab.id != _activeTab.id && !oldTab.isHome) oldTab.controller.setActive(false);
    _setChromeVisible(true);
    if (!priv) _persistTabs();
  }

  Future<void> _showContextMenu(BrowserContextElement element) async {
    final action = await BrowserContextMenuSheet.show(context, element: element, isPrivateMode: _isPrivateMode);
    if (!mounted || action == null) return;
    switch (action) {
      case BrowserContextAction.openInNewTab:
        _openInNewTab(element.linkUri);
        break;
      case BrowserContextAction.openInPrivateTab:
        _openInNewTab(element.linkUri, isPrivate: true);
        break;
      case BrowserContextAction.copyLinkAddress:
        await Clipboard.setData(ClipboardData(text: element.linkUri));
        _showToast('Link address copied');
        break;
      case BrowserContextAction.copyLinkText:
        await Clipboard.setData(ClipboardData(text: element.textContent.trim()));
        _showToast('Link text copied');
        break;
      case BrowserContextAction.downloadLink:
        _promptDownload(element.linkUri);
        break;
      case BrowserContextAction.shareLink:
        BrowserShortcutHelper.sharePage(element.linkUri, element.displayTitle);
        break;
      case BrowserContextAction.openMediaInNewTab:
        _openInNewTab(element.srcUri);
        break;
      case BrowserContextAction.saveMedia:
        _promptDownload(element.srcUri);
        break;
      case BrowserContextAction.copyImage:
        unawaited(_copyImageToClipboard(element.srcUri));
        break;
      case BrowserContextAction.copyMediaAddress:
        await Clipboard.setData(ClipboardData(text: element.srcUri));
        _showToast(element.isImage ? 'Image address copied' : 'Media address copied');
        break;
      case BrowserContextAction.shareMedia:
        BrowserShortcutHelper.sharePage(element.srcUri, element.displayTitle);
        break;
    }
  }

  Future<AppLinkPromptDecision?> _showAppLinkPrompt(AppLinkPromptRequest request) async {
    if (!mounted) return null;
    final decision = await AppLinkPromptSheet.show(context, request: request);
    if (decision != null && decision.makeDefault) {
      await BrowserBehaviorSettingsService.instance.setAppLinksMode(
        decision.openInApp ? AppLinksMode.always : AppLinksMode.browser,
      );
    }
    return decision ?? const AppLinkPromptDecision(openInApp: false, makeDefault: false);
  }

  void _showToast(String message, {IconData? icon}) {
    if (!mounted) return;
    BrowserToast.show(context, message: message, icon: icon);
  }

  Future<void> _copyImageToClipboard(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('copyImageToClipboard', {'url': url}) ?? false;
      _showToast(ok ? 'Image copied to clipboard' : 'Unable to copy image');
    } catch (_) {
      _showToast('Unable to copy image');
    }
  }

  void _closeTab(String id, [bool? isPrivate]) {
    _lastCheckedVideoId = null;
    RecentlyClosedTab? closedRecord;
    setState(() {
      final priv = isPrivate ?? _isPrivateMode;
      final pool = priv ? _privateTabs : _normalTabs;
      final idx = pool.indexWhere((t) => t.id == id);
      if (idx < 0) return;
      final closed = pool.removeAt(idx);
      if (!priv && !closed.isHome && closed.url.isNotEmpty) {
        closedRecord = RecentlyClosedTab(
          url: closed.url,
          title: closed.title,
          isDesktopMode: closed.isDesktopMode,
        );
      }
      if (priv) _notifyPrivateCount();
      if (pool.isEmpty) {
        if (priv) {
          _isPrivateMode = false; if (_normalTabs.isEmpty) _createTab();
          _activeTabId = _normalTabs.last.id;
        } else { _activeTabId = _createTab().id; }
      } else if (_activeTabId == id) {
        _activeTabId = pool[idx < pool.length ? idx : pool.length - 1].id;
      }
      _urlController.text = _activeTab.isHome ? '' : _activeTab.url; _detectedMedia.clear();
      if (!priv) _persistTabs();
    });
    _syncLoadProgress();
    _pruneTabViewCache();
    if (!_activeTab.isHome) _activeTab.controller.setActive(true);
    _setChromeVisible(true);
    if (closedRecord != null && mounted) {
      final rec = closedRecord!;
      BrowserToast.show(
        context,
        message: 'Closed "${rec.displayTitle}"',
        icon: PhosphorIcons.tabs,
        actionLabel: 'Undo',
        top: _isTabsSheetOpen,
        duration: const Duration(seconds: 3),
        onAction: () {
          if (_isTabsSheetOpen && mounted) {
            Navigator.of(context).maybePop();
          }
          _reopenClosedTab(rec);
        },
      );
    }
  }

  void _reopenClosedTab(RecentlyClosedTab rec) {
    _openInNewTab(rec.url, isPrivate: false, isDesktopMode: rec.isDesktopMode);
  }

  void _closeAllPrivateTabs() {
    setState(() {
      _privateTabs.clear(); _notifyPrivateCount();
      if (_isPrivateMode) {
        _isPrivateMode = false;
        if (_normalTabs.isEmpty) _createTab();
        _activeTabId = _normalTabs.last.id; _urlController.text = _activeTab.isHome ? '' : _activeTab.url;
      }
    });
    _pruneTabViewCache();
    _setChromeVisible(true);
  }

  Future<void> _openTabsSheet() async {
    _isTabsSheetOpen = true;
    try {
      await BrowserShortcutHelper.openTabsSheet(
        context,
        normalTabs: [for (final t in _normalTabs) if (!t.isHome) t.info(isActive: !_isPrivateMode && t.id == _activeTabId)],
        privateTabs: [for (final t in _privateTabs) if (!t.isHome) t.info(isActive: _isPrivateMode && t.id == _activeTabId)],
        initialSegment: _isPrivateMode ? 1 : 0,
        onSelect: (id, priv) => _selectTab(id, priv),
        onClose: (id, priv) => _closeTab(id, priv),
        onNewTab: (priv) => _newTab(priv),
      );
    } finally {
      _isTabsSheetOpen = false;
    }
  }

  Future<T?> _pushPausedRoute<T>(String route) async {
    if (!_activeTab.isHome) {
      _activeTab.controller.setActive(false, priorityHigh: true);
    }
    final res = await context.push<T>(route);
    if (mounted && !_activeTab.isHome) {
      _activeTab.controller.setActive(true, priorityHigh: true);
    }
    return res;
  }

  Future<void> _openBookmarks() async { final u = await _pushPausedRoute<String>('/bookmarks'); if (u != null && u.isNotEmpty) _handleSubmit(u); }
  Future<void> _openHistory() async { final u = await _pushPausedRoute<String>('/history'); if (u != null && u.isNotEmpty) _handleSubmit(u); }
  Future<void> _openSettings() async { final u = await _pushPausedRoute<String>('/settings'); if (u != null && u.isNotEmpty) _handleSubmit(u); }
  Future<void> _openDownloads() async => _pushPausedRoute<void>('/downloads');

  void _toggleDesktopMode() {
    if (_activeTab.isHome) return;
    final next = !_activeTab.isDesktopMode;
    setState(() => _activeTab.isDesktopMode = next);
    _activeTab.controller.setDesktopMode(next);
  }

  void _handleMenuAction(BrowserMenuAction action) {
    if (action == BrowserMenuAction.forward) {
      if (_activeTab.canGoForward) _activeTab.controller.goForward();
    } else if (action == BrowserMenuAction.findInPage) {
      if (_activeTab.isHome) {
        _showToast('Open a webpage to find text', icon: PhosphorIcons.magnifyingGlassPlus);
      } else { setState(() { _isFindInPageVisible = true; _findCurrent = 0; _findTotal = 0; }); _setChromeVisible(true); }
    } else if (action == BrowserMenuAction.desktopMode) _toggleDesktopMode();
    else if (action == BrowserMenuAction.fullScreen) _toggleAppFullScreen();
    else if (action == BrowserMenuAction.saveAsPdf) unawaited(_saveActivePageAsPdf());
    else if (action == BrowserMenuAction.printPage) unawaited(_printActivePage());
    else if (action == BrowserMenuAction.addToHomeScreen) unawaited(_addActivePageToHomeScreen());
    else if (action == BrowserMenuAction.settings) _openSettings();
    else if (action == BrowserMenuAction.bookmarks) _openBookmarks();
    else if (action == BrowserMenuAction.history) _openHistory();
  }

  Future<void> _saveActivePageAsPdf() async {
    if (_activeTab.isHome || _activeTab.url.isEmpty) return;
    _showToast('Saving page as PDF...');
    final fileName = await _activeTab.controller.saveAsPdf();
    if (!mounted) return;
    _showToast(fileName != null ? 'Saved $fileName to Downloads' : 'Unable to save page as PDF');
  }

  Future<void> _printActivePage() async {
    if (_activeTab.isHome || _activeTab.url.isEmpty) return;
    final ok = await _activeTab.controller.printPage();
    if (!mounted) return;
    if (!ok) _showToast('Unable to open print preview');
  }

  Future<void> _addActivePageToHomeScreen() async {
    if (_activeTab.isHome || _activeTab.url.isEmpty) return;
    try {
      final status = await _channel.invokeMethod<String>('addToHomeScreen', {
        'url': _activeTab.url,
        'title': _activeTab.title,
      });
      if (!mounted) return;
      if (status == 'requested') {
        _showToast('Shortcut prompt sent to home screen');
      } else if (status == 'unsupported') {
        _showToast('Your launcher does not support pinned shortcuts');
      } else {
        _showToast('Unable to create shortcut');
      }
    } catch (_) {
      _showToast('Unable to create shortcut');
    }
  }

  void _toggleBookmark() => BrowserShortcutHelper.toggleBookmark(context, _activeTab); void _sharePage() => BrowserShortcutHelper.sharePage(_activeTab.url, _activeTab.title);
  void _openPageSecurity() => PageSecuritySheet.show(context, url: _activeTab.url, title: _activeTab.title);
  Future<void> _openMediaGrabber() async {
    // Nothing resolved yet (yt-dlp still warming up, or the probe failed):
    // tapping the pill retries instead of opening an empty sheet.
    if (_detectedMedia.isEmpty) {
      final vid = YoutubeGrabberService.extractVideoId(_activeTab.url);
      if (vid != null) {
        if (_detectingVideoId == vid) return; // probe already running
        await _checkYouTube(_activeTab.url);
        if (!mounted) return;
        if (_detectedMedia.isEmpty) {
          _showToast('No downloadable streams found. Tap again to retry.');
          return;
        }
      }
    }
    if (!mounted) return;
    final isYt = YoutubeGrabberService.isYouTubeUrl(_activeTab.url) || YoutubeGrabberService.extractVideoId(_activeTab.url) != null;
    List<DetectedMedia> sheetItems = _detectedMedia;
    List<DetectedMedia> previews = const [];
    if (!isYt && !_activeTab.isHome) {
      final generic = MediaSnifferService.instance.buildGenericItemsForPage(_activeTab.url, pageTitle: _activeTab.title);
      previews = MediaSnifferService.instance.buildPreviewItemsForPage(_activeTab.url, pageTitle: _activeTab.title);
      final genericKeys = {for (final g in generic) MediaSnifferService.stripQuery(g.url)};
      final extras = _detectedMedia.where((m) => !m.sniffed && !genericKeys.contains(MediaSnifferService.stripQuery(m.url))).toList();
      sheetItems = [...generic, ...extras];
      setState(() => _detectedMedia..clear()..addAll(sheetItems));
    }
    BrowserShortcutHelper.openMediaGrabber(context, sheetItems, previews: previews);
  }
  void _handleMediaDetected(String u, String t, String typ) {
    if (YoutubeGrabberService.isYouTubeUrl(_activeTab.url)) return;
    if (!MediaSnifferService.isAllowedMedia(url: u, mediaType: typ)) return;
    final cleanU = MediaSnifferService.stripQuery(u);
    if (_detectedMedia.any((m) => MediaSnifferService.stripQuery(m.url) == cleanU && m.type == typ)) return;
    _detectedMedia.add(DetectedMedia(url: u, referer: _activeTab.url, title: t.isNotEmpty && t != _homeUrl ? t : 'Media Stream ${_detectedMedia.length + 1}', type: typ));
    _scheduleMediaSync();
  }
  void _onUrlUpdated(String u) {
    final prevBookmarked = BookmarksService.instance.isBookmarked(_urlController.text);
    final nextBookmarked = BookmarksService.instance.isBookmarked(u);
    final wasYt = YoutubeGrabberService.extractVideoId(_urlController.text) != null;
    _urlController.text = u;
    if (!_isPrivateMode && u.isNotEmpty && u != _homeUrl && u != 'about:blank') {
      _activeTab.url = u;
      _activeTab.lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
      _schedulePersistTabs();
    }
    final vid = YoutubeGrabberService.extractVideoId(u);
    if (prevBookmarked != nextBookmarked || wasYt != (vid != null)) {
      if (mounted) setState(() {});
    }
    // Same video (YouTube re-writes the query string on SPA navigation):
    // keep the streams we already resolved instead of clearing + re-probing.
    if (vid != null && vid == _lastCheckedVideoId) return;
    _lastCheckedVideoId = vid;
    if (vid == null) {
      final generic = MediaSnifferService.instance.buildGenericItemsForPage(u, pageTitle: _activeTab.title);
      _detectedMedia..clear()..addAll(generic);
      _mediaVersionNotifier.value++;
      return;
    }
    final cached = YoutubeGrabberService.instance.getCachedStreams(u);
    final sniffed = MediaSnifferService.instance.buildItems(vid, _activeTab.title.isNotEmpty ? _activeTab.title : u);
    _detectedMedia
      ..clear()
      ..addAll(sniffed)
      ..addAll(cached ?? const []);
    _mediaVersionNotifier.value++;
  }
  bool get _isDetecting => _isDetectingMedia && _detectingVideoId == YoutubeGrabberService.extractVideoId(_activeTab.url);
  Future<void> _checkYouTube(String u) async {
    final vid = YoutubeGrabberService.extractVideoId(u);
    if (vid == null) return;
    if (_detectingVideoId == vid) return; // probe already in flight
    _detectingVideoId = vid;
    _lastCheckedVideoId = vid;
    if (mounted) setState(() => _isDetectingMedia = true);
    List<DetectedMedia> list;
    try {
      list = await YoutubeGrabberService.instance.extractStreams(u);
    } catch (_) {
      list = const [];
    } finally {
      if (_detectingVideoId == vid) _detectingVideoId = null;
      if (mounted) setState(() => _isDetectingMedia = _detectingVideoId != null);
    }
    if (!mounted || list.isEmpty) return;
    // Results only apply while this is still the active video.
    if (YoutubeGrabberService.extractVideoId(_activeTab.url) != vid) return;
    setState(() {
      for (final i in list) {
        // Sniffed (page-session) items win over API-derived ones for the same itag.
        if (_detectedMedia.any((m) => m.sniffed && m.videoItag == i.videoItag && m.videoId == vid)) continue;
        // Replace a stale entry for the same stream with the freshly minted URL
        // instead of appending a duplicate row to the grabber.
        final idx = _detectedMedia.indexWhere(
          (m) => !m.sniffed && m.videoId == i.videoId && m.videoItag == i.videoItag,
        );
        if (idx >= 0) {
          _detectedMedia[idx] = i;
        } else if (i.videoId != null && i.videoItag != null) {
          // yt-dlp items all share the page URL, so (video, format) is the key.
          _detectedMedia.add(i);
        } else if (!_detectedMedia.any((m) => m.url == i.url)) {
          _detectedMedia.add(i);
        }
      }
    });
  }

  /// Stream URLs sniffed from the page's own player traffic arrive here while
  /// the video is playing. They replace any API-derived items for the same
  /// itag because these URLs are attested for the current device session.
  void _onSniffedMedia(SniffedMedia s) {
    if (!mounted) return;
    final vid = YoutubeGrabberService.extractVideoId(_activeTab.url);
    if (vid == null || s.videoId != vid) return;
    final title = _activeTab.title.isNotEmpty ? _activeTab.title : s.pageUrl;
    final items = MediaSnifferService.instance.buildItems(vid, title);
    if (items.isEmpty) return;
    _detectedMedia.removeWhere((m) => m.sniffed && m.videoId == vid);
    for (final i in items) {
      _detectedMedia.removeWhere((m) => !m.sniffed && m.videoId == vid && m.videoItag == i.videoItag);
      if (!_detectedMedia.any((m) => m.url == i.url)) _detectedMedia.add(i);
    }
    _scheduleMediaSync();
  }

  void _onRemovedSniffedUrl(String cleanUrl) {
    if (!mounted || YoutubeGrabberService.isYouTubeUrl(_activeTab.url)) return;
    if (_detectedMedia.any((m) => MediaSnifferService.stripQuery(m.url) == cleanUrl)) {
      _detectedMedia.removeWhere((m) => MediaSnifferService.stripQuery(m.url) == cleanUrl);
      _scheduleMediaSync();
    }
  }

  void _onGenericSniffedMedia(GenericSniffedMedia g) {
    if (!mounted || _activeTab.isHome) return;
    if (YoutubeGrabberService.extractVideoId(_activeTab.url) != null || YoutubeGrabberService.isYouTubeUrl(_activeTab.url)) return;
    final activeKey = MediaSnifferService.pageKey(_activeTab.url);
    final gKey = g.pageUrl.isNotEmpty ? MediaSnifferService.pageKey(g.pageUrl) : '';
    final activeHost = Uri.tryParse(_activeTab.url)?.host.toLowerCase() ?? '';
    final originHost = Uri.tryParse(g.originUrl)?.host.toLowerCase() ?? '';
    final matchesTab = gKey.isNotEmpty ? (gKey == activeKey) : (activeHost.isNotEmpty && originHost == activeHost);
    if (!matchesTab) return;
    final detected = MediaSnifferService.instance.toDetectedMedia(g, pageTitle: _activeTab.title);
    final cleanUrl = MediaSnifferService.stripQuery(detected.url);
    if (g.replacesUrl != null) {
      final cleanReplaced = MediaSnifferService.stripQuery(g.replacesUrl!);
      _detectedMedia.removeWhere((m) => m.type == 'stream' && MediaSnifferService.stripQuery(m.url) == cleanReplaced);
    }
    final idx = _detectedMedia.indexWhere((m) => MediaSnifferService.stripQuery(m.url) == cleanUrl && m.type == detected.type && (m.quality ?? '') == (detected.quality ?? ''));
    if (idx >= 0) _detectedMedia[idx] = detected;
    else _detectedMedia.add(detected);
    _scheduleMediaSync();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activeIndex = _activeTabs.indexWhere((t) => t.id == _activeTabId).clamp(0, _activeTabs.length - 1);
    final canHandleBack = _isMenuOpen || _isFullScreen || _isAppFullScreen || _activeTab.canGoBack || !_activeTab.isHome;
    final isCurrentBookmarked = BookmarksService.instance.isBookmarked(_activeTab.url);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final barBgColor = _isPrivateMode ? const Color(0xFF0C0E14) : colorScheme.surface;
    final hideChrome = _isFullScreen;

    final screen = PopScope(
      canPop: !canHandleBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_isMenuOpen) {
            _closeMenu();
          } else if (_isFullScreen) {
            _activeTab.controller.exitFullScreen();
            _setFullScreen(false);
          } else if (_isAppFullScreen) {
            _toggleAppFullScreen();
          } else if (_activeTab.canGoBack) {
            _activeTab.controller.goBack();
          } else if (!_activeTab.isHome) {
            _loadHome();
          }
        }
      },
      child: Scaffold(
        backgroundColor: hideChrome ? Colors.black : barBgColor,
        body: SafeArea(
          top: !hideChrome,
          bottom: !hideChrome,
          left: !hideChrome,
          right: !hideChrome,
          child: Stack(
            children: [
              Positioned.fill(
                child: IndexedStack(
                  index: activeIndex,
                  children: [for (final tab in _activeTabs) _cachedTabView(tab, keyboardOpen: keyboardOpen)],
                ),
              ),
              if (!hideChrome && !_activeTab.isHome)
                ValueListenableBuilder<int>(
                  valueListenable: _mediaVersionNotifier,
                  builder: (context, _, __) {
                    final hasYtVid = YoutubeGrabberService.extractVideoId(_activeTab.url) != null;
                    if (_detectedMedia.isEmpty && !hasYtVid) return const SizedBox.shrink();
                    return FloatingMediaGrabberButton(
                      count: _detectedMedia.length,
                      loading: _isDetecting,
                      forceVisible: hasYtVid,
                      chromeAnimation: keyboardOpen ? null : _chromeAnimation,
                      bottomBarHeight: _bottomBarHeight,
                      onTap: _openMediaGrabber,
                    );
                  },
                ),
              if (!hideChrome)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _chromeAnimation,
                      builder: (context, child) {
                        final t = _shouldPinChrome ? 1.0 : _chromeAnimation.value;
                        return Transform.translate(
                          offset: Offset(0, -_topBarHeight * (1.0 - t)),
                          child: child,
                        );
                      },
                      child: ColoredBox(
                        color: barBgColor,
                        child: ValueListenableBuilder<double?>(
                          valueListenable: _loadProgressNotifier,
                          builder: (context, loadProgress, _) {
                            final isLoading = loadProgress != null || _activeTab.isLoading;
                            final barValue = (loadProgress ?? (_activeTab.isLoading ? _activeTab.progress : 0.0)).clamp(0.05, 1.0);
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                BrowserAddressBar(
                                  controller: _urlController, focusNode: _urlFocusNode, onSubmitted: _handleSubmit, isBookmarked: !_activeTab.isHome && isCurrentBookmarked,
                                  onToggleBookmark: _activeTab.isHome ? null : _toggleBookmark, onOpenPageInfo: _openPageSecurity,
                                  onReload: () { if (!_activeTab.isHome) { setState(() => _activeTab.pageError = null); _activeTab.controller.reload(); } }, isLoading: isLoading,
                                  selectedEngine: _selectedEngine, onEngineChanged: (e) => SearchEngineSettingsService.instance.updateSettings((c) => c.copyWith(defaultEngine: e)),
                                  isHome: _activeTab.isHome, isPrivate: _isPrivateMode,
                                  onFocusChanged: (focused) {
                                    _isAddressBarFocused = focused;
                                    if (focused) _setChromeVisible(true);
                                  },
                                ),
                                if (isLoading)
                                  RepaintBoundary(
                                    child: LinearProgressIndicator(
                                      value: barValue,
                                      minHeight: 2,
                                      color: colorScheme.primary,
                                      backgroundColor: colorScheme.surfaceContainerHighest,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              if (!hideChrome && !keyboardOpen)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _chromeAnimation,
                      builder: (context, child) {
                        final t = _shouldPinChrome ? 1.0 : _chromeAnimation.value;
                        return Transform.translate(
                          offset: Offset(0, _bottomBarHeight * (1.0 - t)),
                          child: child,
                        );
                      },
                      child: BrowserBottomBar(
                        canGoForward: _activeTab.canGoForward, onForward: () => _activeTab.controller.goForward(),
                        onShare: _sharePage, canShare: !_activeTab.isHome && _activeTab.url.isNotEmpty,
                        isHome: _activeTab.isHome, onHome: _loadHome, onDownloads: _openDownloads,
                        tabCount: _activeTabs.where((t) => !t.isHome).length,
                        isPrivate: _isPrivateMode, isAppFullScreen: _isAppFullScreen,
                        isDesktopMode: _activeTab.isDesktopMode,
                        onOpenTabs: _openTabsSheet, onNewTab: () => _newTab(), onMenu: _openMenu,
                      ),
                    ),
                  ),
                ),
              if (!hideChrome && _isFindInPageVisible)
                Positioned(
                  bottom: keyboardOpen ? 0.0 : _bottomBarHeight,
                  left: 0,
                  right: 0,
                  child: FindInPageBar(
                    currentMatch: _findCurrent, totalMatches: _findTotal,
                    onQueryChanged: (q) { _findQuery = q; _activeTab.controller.findInPage(q, forward: true); },
                    onNext: () => _findQuery.isNotEmpty ? _activeTab.controller.findInPage(_findQuery, forward: true) : null,
                    onPrevious: () => _findQuery.isNotEmpty ? _activeTab.controller.findInPage(_findQuery, forward: false) : null,
                    onClose: () { setState(() => _isFindInPageVisible = false); _activeTab.controller.clearFindInPage(); },
                  ),
                ),
              if (_menuCardMounted)
                Positioned.fill(
                  child: Offstage(
                    offstage: !_isMenuOpen && !_menuPaintWarmup,
                    child: IgnorePointer(
                      ignoring: !_isMenuOpen,
                      child: Opacity(
                        opacity: _isMenuOpen ? 1.0 : 0.01,
                        child: _menuOverlay(),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (PlatformViewRendering.useHcpp) return screen;
    // No ripple/highlight animations over GeckoView on classic HC.
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: screen,
    );
  }

  Widget _cachedTabView(BrowserTabSession tab, {bool keyboardOpen = false}) {
    final isActive = tab.id == _activeTabId;
    final isHome = tab.isHome;
    final hasError = tab.pageError != null;
    final cached = _tabViewCache[tab.id];
    if (cached != null &&
        cached.isActive == isActive &&
        cached.isLoaded == tab.isLoaded &&
        cached.isHome == isHome &&
        cached.isDesktopMode == tab.isDesktopMode &&
        cached.hasError == hasError &&
        (!isHome || (cached.keyboardOpen == keyboardOpen && cached.isFullScreen == _isFullScreen))) {
      return cached.view;
    }

    final view = _buildTabView(tab, keyboardOpen: keyboardOpen);
    _tabViewCache[tab.id] = _CachedTabView(
      view: view,
      isActive: isActive,
      isLoaded: tab.isLoaded,
      isHome: isHome,
      isDesktopMode: tab.isDesktopMode,
      hasError: hasError,
      keyboardOpen: keyboardOpen,
      isFullScreen: _isFullScreen,
    );
    return view;
  }

  void _pruneTabViewCache() {
    final liveIds = <String>{
      for (final t in _normalTabs) t.id,
      for (final t in _privateTabs) t.id,
    };
    _tabViewCache.removeWhere((id, _) => !liveIds.contains(id));
  }

  Widget _buildTabView(BrowserTabSession tab, {bool keyboardOpen = false}) {
    if (tab.isHome) {
      final home = tab.isPrivate ? PrivateHomeView(onOpenUrl: _handleSubmit) : BrowserHomeView(
        onOpenUrl: _handleSubmit, onSeeAllBookmarks: _openBookmarks,
        onAddQuickLink: () => BrowserShortcutHelper.openAddQuickLink(context),
        onRemoveQuickLink: (item) => BrowserShortcutHelper.confirmRemoveQuickLink(context, item),
        quickLinks: QuickLinksService.instance.quickLinks, bookmarks: BookmarksService.instance.bookmarks,
      );
      if (_isFullScreen) return KeyedSubtree(key: ValueKey(tab.id), child: home);
      return Padding(
        key: ValueKey(tab.id),
        padding: EdgeInsets.only(top: _topBarHeight, bottom: keyboardOpen ? 0.0 : _bottomBarHeight),
        child: home,
      );
    }
    if (!tab.isLoaded) return SizedBox.shrink(key: ValueKey(tab.id));
    final isActive = tab.id == _activeTabId;
    return Stack(
      key: ValueKey(tab.id),
      children: [
        RepaintBoundary(child: BrowserTabViewport(
          key: ValueKey(tab.id), tab: tab, isActive: isActive, onUrlChanged: _onUrlUpdated,
          onDownloadPrompt: _promptDownload, onMediaDetected: _handleMediaDetected,
          onFinderResult: (cur, tot) => setState(() { _findCurrent = cur; _findTotal = tot; }),
          onContextMenu: _showContextMenu,
          onSearchSelectedText: (text) {
            final customUrl = SearchEngineSettingsService.instance.settings.customEngineUrl;
            final searchUrl = UrlHelper.resolveInput(text, _selectedEngine, customQueryUrl: customUrl);
            if (searchUrl.isNotEmpty) _openInNewTab(searchUrl);
          },
          onFullScreen: _setFullScreen,
          onChromeVisibilityChanged: _setChromeVisible,
          onLoadingProgressChanged: (progress) => _loadProgressNotifier.value = progress,
          onNavigationSettled: _schedulePersistTabs,
          onAppLinkPrompt: _showAppLinkPrompt,
          onSync: () {
            if (_activeTab.pageError != null) _setChromeVisible(true);
            setState(() {});
          },
        )),
        if (tab.pageError != null)
          BrowserErrorView(
            error: tab.pageError!,
            onReload: () {
              setState(() => tab.pageError = null);
              if (tab.url.isNotEmpty) tab.controller.loadUrl(tab.url);
              else tab.controller.reload();
            },
            onGoHome: _loadHome,
            onProceedAnyway: tab.pageError!.isSecurityError
                ? () {
                    final target = tab.pageError!.insecureFallbackUrl;
                    setState(() {
                      tab.pageError = null;
                      if (target.isNotEmpty) {
                        tab.url = target;
                        if (isActive) _urlController.text = target;
                      }
                    });
                    tab.controller.proceedInsecure(target);
                  }
                : null,
          ),
      ],
    );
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

  const _CachedTabView({
    required this.view,
    required this.isActive,
    required this.isLoaded,
    required this.isHome,
    required this.isDesktopMode,
    required this.hasError,
    required this.keyboardOpen,
    required this.isFullScreen,
  });
}
