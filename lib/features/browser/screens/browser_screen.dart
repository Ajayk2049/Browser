import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../shared/utils/responsive_layout.dart';
import '../../../theme/tokens/app_colors.dart';
import '../../downloads/downloads.dart';
import '../../settings/settings.dart';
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
import '../widgets/tablet_tab_strip.dart';
import '../widgets/tablet_toolbar.dart';
import 'bookmarks_screen.dart';
import 'history_screen.dart';
import '../widgets/private_home_view.dart';

part 'browser_screen_core.dart';
part 'browser_screen_chrome.dart';
part 'browser_screen_tabs.dart';
part 'browser_screen_media.dart';
part 'browser_screen_navigation.dart';
part 'browser_screen_tab_views.dart';
part 'browser_screen_view.dart';

const String _homeUrl = 'Welcome to Dab Browser';
const MethodChannel _channel = MethodChannel('com.dab/downloader');
const double _topBarHeight = 60.0;
const double _bottomBarHeight = 65.0;

/// Pure native GeckoView browser screen with direct delegate control.
/// Governed by rules.md Â§13, Â§25.1, Â§25.2, Â§25.7, and Â§29.2 (< 300 lines).
class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

/// Orchestrates the browser screen. The behaviour is split into part-file
/// mixins by concern:
/// - core: shared fields and small cross-cutting helpers
/// - chrome: fullscreen, immersive UI and chrome visibility
/// - tabs: tab pools, selection, restore and the tabs sheet
/// - media: media sniffing, YouTube resolution and the grabber
/// - navigation: address-bar navigation, menus and page actions
/// - tab_views: cached tab viewport, home and error view builders
/// - view: layout and the overflow-menu overlay
class _BrowserScreenState extends State<BrowserScreen>
    with
        WidgetsBindingObserver,
        TickerProviderStateMixin,
        _BrowserCoreMixin,
        _BrowserChromeMixin,
        _BrowserTabsMixin,
        _BrowserMediaMixin,
        _BrowserNavigationMixin,
        _BrowserTabViewsMixin,
        _BrowserViewMixin {
  StreamSubscription<Map<String, dynamic>>? _fullscreenSub;
  StreamSubscription<GenericSniffedMedia>? _genericMediaSub;
  StreamSubscription<SniffedMedia>? _youtubeMediaSub;
  StreamSubscription<String>? _removedMediaSub;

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
        if (url.isNotEmpty) _handleExternalUrl(url);
      }
    });
    unawaited(_consumePendingExternalUrl());
    _genericMediaSub = MediaSnifferService.instance.genericStream.listen(_onGenericSniffedMedia);
    _removedMediaSub = MediaSnifferService.instance.removedUrlStream.listen(_onRemovedSniffedUrl);
    _youtubeMediaSub = MediaSnifferService.instance.stream.listen(_onSniffedMedia);
    _fullscreenSub = WebExtensionService.instance.fullscreenStream.listen(_onFullscreenChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mediaSyncTimer?.cancel();
    _persistTabsTimer?.cancel();
    _loadProgressNotifier.dispose();
    _mediaVersionNotifier.dispose();
    _fullscreenSub?.cancel();
    _genericMediaSub?.cancel();
    _youtubeMediaSub?.cancel();
    _removedMediaSub?.cancel();
    _channel.setMethodCallHandler(null);
    if (_isFullScreen || _isAppFullScreen) {
      unawaited(_setSystemImmersive(false));
      SystemChrome.setPreferredOrientations(const []);
    }
    _fullscreenOrientation = null;
    _isAppFullScreen = false;
    BookmarksService.instance.removeListener(_syncData);
    QuickLinksService.instance.removeListener(_syncData);
    SearchEngineSettingsService.instance.removeListener(_syncData);
    _chromeController.dispose();
    _urlFocusNode.dispose();
    _urlController.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    // Navigation mode, rotation, IME or immersive changes alter the usable
    // viewport; resize Gecko's page metrics after the new MediaQuery lands.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncChromeMetrics();
    });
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
}
