import 'package:flutter/material.dart';
import '../models/app_link_prompt_request.dart';
import '../models/browser_context_element.dart';
import '../models/browser_page_error.dart';
import '../models/browser_tab.dart';
import '../services/history_service.dart';
import '../services/site_permissions_service.dart';
import '../utils/url_helper.dart';
import 'gecko_browser_view.dart';

export 'gecko_browser_view.dart';

/// Renders a single active or background GeckoView browser tab session.
/// Complies with rules.md §13, §25.1, §25.2, §25.7, and §29.2 (< 250 lines).
class BrowserTabViewport extends StatelessWidget {
  final BrowserTabSession tab;
  final bool isActive;
  final ValueChanged<String> onUrlChanged;
  final ValueChanged<String> onDownloadPrompt;
  final void Function(String url, String title, String type)? onMediaDetected;
  final void Function(int current, int total)? onFinderResult;
  final ValueChanged<BrowserContextElement>? onContextMenu;
  final ValueChanged<String>? onSearchSelectedText;
  final ValueChanged<bool>? onFullScreen;
  final ValueChanged<bool>? onChromeVisibilityChanged;
  final ValueChanged<double?>? onLoadingProgressChanged;
  final VoidCallback? onNavigationSettled;
  final Future<AppLinkPromptDecision?> Function(AppLinkPromptRequest request)? onAppLinkPrompt;
  final VoidCallback onSync;

  const BrowserTabViewport({
    super.key,
    required this.tab,
    required this.isActive,
    required this.onUrlChanged,
    required this.onDownloadPrompt,
    this.onMediaDetected,
    this.onFinderResult,
    this.onContextMenu,
    this.onSearchSelectedText,
    this.onFullScreen,
    this.onChromeVisibilityChanged,
    this.onLoadingProgressChanged,
    this.onNavigationSettled,
    this.onAppLinkPrompt,
    required this.onSync,
  });

  /// A location that may replace the tab's displayed URL. Transient engine
  /// documents (about:neterror, etc.) and external app schemes are rejected;
  /// about:blank is allowed only when the user explicitly navigated to it.
  bool _isDisplayableLocation(String url) {
    return UrlHelper.isDisplayableWebUrl(url) || (url == 'about:blank' && tab.requestedUrl == 'about:blank');
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: ValueKey(tab.id),
      child: GeckoBrowserView(
        initialUrl: tab.requestedUrl.isNotEmpty ? tab.requestedUrl : tab.url,
        controller: tab.controller,
        isPrivate: tab.isPrivate,
        isActive: isActive,
        isDesktopMode: tab.isDesktopMode,
        onPageStarted: (url) {
          if (!_isDisplayableLocation(url)) return;
          tab
            ..url = url
            ..requestedUrl = url
            ..isLoading = true
            ..error = null
            ..pageError = null;
          if (isActive) {
            onLoadingProgressChanged?.call(0.05);
            onUrlChanged(url);
          }
        },
        onPageFinished: (ok) {
          tab.isLoading = false;
          if (ok && tab.url.isNotEmpty && !tab.isHome && !tab.isPrivate && UrlHelper.isDisplayableWebUrl(tab.url)) {
            HistoryService.instance.recordVisit(url: tab.url, title: tab.title);
            onNavigationSettled?.call();
          }
          if (isActive) onLoadingProgressChanged?.call(null);
        },
        onProgressChanged: (p) {
          final newProgress = p / 100.0;
          final shouldNotify = (newProgress - tab.progress).abs() >= 0.05 || newProgress >= 1.0;
          tab.progress = newProgress;
          if (isActive && shouldNotify && tab.isLoading) {
            onLoadingProgressChanged?.call(newProgress.clamp(0.05, 1.0));
          }
        },
        onTitleChanged: (title) {
          if (title.isNotEmpty) {
            tab.title = title;
            if (!tab.isPrivate && !tab.isHome) onNavigationSettled?.call();
          }
        },
        onLocationChanged: (url) {
          if (url.isEmpty || !_isDisplayableLocation(url)) return;
          tab
            ..url = url
            ..requestedUrl = url;
          if (isActive) {
            onUrlChanged(url);
            if (UrlHelper.isDownloadable(url)) onDownloadPrompt(url);
          } else if (!tab.isPrivate && !tab.isHome) {
            onNavigationSettled?.call();
          }
        },
        onDownloadPrompt: (url) {
          if (isActive) onDownloadPrompt(url);
        },
        onMediaDetected: (url, title, type) {
          if (isActive) onMediaDetected?.call(url, title, type);
        },
        onFinderResult: (cur, tot) {
          if (isActive) onFinderResult?.call(cur, tot);
        },
        onCanGoBack: (can) {
          tab.canGoBack = can;
          if (isActive) onSync();
        },
        onCanGoForward: (can) {
          tab.canGoForward = can;
          if (isActive) onSync();
        },
        onWebResourceError: (uri, code, errorKey, categoryName) {
          if (tab.requestedUrl.isEmpty && uri.isNotEmpty && UrlHelper.isDisplayableWebUrl(uri)) {
            tab.requestedUrl = uri;
          }
          tab
            ..pageError = BrowserPageError(
              uri: uri.isNotEmpty ? uri : tab.requestedUrl.isNotEmpty ? tab.requestedUrl : tab.url,
              errorKey: errorKey,
              categoryName: categoryName,
              code: code,
            )
            ..error = null
            ..isLoading = false;
          if (isActive) onSync();
        },
        onContextMenu: (el) {
          if (isActive) onContextMenu?.call(el);
        },
        onSearchSelectedText: (text) {
          if (isActive) onSearchSelectedText?.call(text);
        },
        onFullScreen: (fullScreen) {
          if (isActive) onFullScreen?.call(fullScreen);
        },
        onChromeVisibilityChanged: (visible) {
          if (isActive) onChromeVisibilityChanged?.call(visible);
        },
        onAppLinkPrompt: isActive ? onAppLinkPrompt : null,
        onSitePermissionGranted: (host, permission) {
          if (!tab.isPrivate) {
            SitePermissionsService.instance.setPermission(host, permission, true);
          }
        },
      ),
    );
  }
}
