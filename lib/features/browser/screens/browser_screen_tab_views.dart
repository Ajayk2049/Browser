part of 'browser_screen.dart';

/// Cached tab viewport and error/home view builders.
mixin _BrowserTabViewsMixin on
    _BrowserCoreMixin,
    _BrowserChromeMixin,
    _BrowserTabsMixin,
    _BrowserMediaMixin,
    _BrowserNavigationMixin,
    State<BrowserScreen> {
  Widget _cachedTabView(BrowserTabSession tab, {bool keyboardOpen = false, double bottomInset = 0}) {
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
        (!isHome ||
            (cached.keyboardOpen == keyboardOpen &&
                cached.isFullScreen == _isFullScreen &&
                cached.bottomInset == bottomInset))) {
      return cached.view;
    }

    final view = _buildTabView(tab, keyboardOpen: keyboardOpen, bottomInset: bottomInset);
    _tabViewCache[tab.id] = _CachedTabView(
      view: view,
      isActive: isActive,
      isLoaded: tab.isLoaded,
      isHome: isHome,
      isDesktopMode: tab.isDesktopMode,
      hasError: hasError,
      keyboardOpen: keyboardOpen,
      isFullScreen: _isFullScreen,
      bottomInset: bottomInset,
    );
    return view;
  }

  Widget _buildTabView(BrowserTabSession tab, {bool keyboardOpen = false, double bottomInset = 0}) {
    if (tab.isHome) {
      final home = tab.isPrivate
          ? PrivateHomeView(onOpenUrl: _handleSubmit)
          : BrowserHomeView(
              onOpenUrl: _handleSubmit,
              onSeeAllBookmarks: _openBookmarks,
              onAddQuickLink: () => BrowserShortcutHelper.openAddQuickLink(context),
              onRemoveQuickLink: (item) => BrowserShortcutHelper.confirmRemoveQuickLink(context, item),
              quickLinks: QuickLinksService.instance.quickLinks,
              bookmarks: BookmarksService.instance.bookmarks,
            );
      if (_isFullScreen) return KeyedSubtree(key: ValueKey(tab.id), child: home);
      return Padding(
        key: ValueKey(tab.id),
        padding: EdgeInsets.only(
          top: _topBarHeight,
          bottom: keyboardOpen ? 0.0 : _bottomBarHeight + bottomInset,
        ),
        child: home,
      );
    }
    if (!tab.isLoaded) return SizedBox.shrink(key: ValueKey(tab.id));
    final isActive = tab.id == _activeTabId;
    return Stack(
      key: ValueKey(tab.id),
      children: [
        RepaintBoundary(
          child: BrowserTabViewport(
            key: ValueKey(tab.id),
            tab: tab,
            isActive: isActive,
            onUrlChanged: _onUrlUpdated,
            onDownloadPrompt: _promptDownload,
            onMediaDetected: _handleMediaDetected,
            onFinderResult: (cur, tot) => setState(() {
              _findCurrent = cur;
              _findTotal = tot;
            }),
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
          ),
        ),
        if (tab.pageError != null)
          BrowserErrorView(
            error: tab.pageError!,
            onReload: () {
              setState(() => tab.pageError = null);
              if (tab.url.isNotEmpty) {
                unawaited(tab.controller.loadUrl(tab.url));
              } else {
                unawaited(tab.controller.reload());
              }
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
