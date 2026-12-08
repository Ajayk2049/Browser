part of 'browser_screen.dart';

/// Screen layout, tab viewport composition and the overflow-menu overlay.
mixin _BrowserViewMixin on
    _BrowserCoreMixin,
    _BrowserChromeMixin,
    _BrowserTabsMixin,
    _BrowserMediaMixin,
    _BrowserNavigationMixin,
    State<BrowserScreen> {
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // Keep both pools mounted so switching normal/private does not tear down
    // the other pool's GeckoViews and reload every tab on return.
    final allTabs = [..._normalTabs, ..._privateTabs];
    final rawIndex = allTabs.indexWhere((t) => t.id == _activeTabId);
    final activeIndex = rawIndex < 0 ? 0 : rawIndex;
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
                  children: [for (final tab in allTabs) _cachedTabView(tab, keyboardOpen: keyboardOpen)],
                ),
              ),
              if (!hideChrome && !_activeTab.isHome)
                FloatingMediaGrabberButton(
                  count: _detectedMedia.length,
                  loading: _isDetecting,
                  forceVisible: YoutubeGrabberService.extractVideoId(_activeTab.url) != null,
                  chromeAnimation: keyboardOpen ? null : _chromeAnimation,
                  bottomBarHeight: _bottomBarHeight,
                  refreshListenable: _mediaVersionNotifier,
                  countBuilder: () => _detectedMedia.length,
                  forceVisibleBuilder: () => YoutubeGrabberService.extractVideoId(_activeTab.url) != null,
                  onTap: _openMediaGrabber,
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
                                  controller: _urlController,
                                  focusNode: _urlFocusNode,
                                  onSubmitted: _handleSubmit,
                                  isBookmarked: !_activeTab.isHome && isCurrentBookmarked,
                                  onToggleBookmark: _activeTab.isHome ? null : _toggleBookmark,
                                  onOpenPageInfo: _openPageSecurity,
                                  onReload: () {
                                    if (!_activeTab.isHome) {
                                      setState(() => _activeTab.pageError = null);
                                      _activeTab.controller.reload();
                                    }
                                  },
                                  isLoading: isLoading,
                                  selectedEngine: _selectedEngine,
                                  onEngineChanged: (e) => SearchEngineSettingsService.instance.updateSettings((c) => c.copyWith(defaultEngine: e)),
                                  isHome: _activeTab.isHome,
                                  isPrivate: _isPrivateMode,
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
                        canGoForward: _activeTab.canGoForward,
                        onForward: () => _activeTab.controller.goForward(),
                        onShare: _sharePage,
                        canShare: !_activeTab.isHome && _activeTab.url.isNotEmpty,
                        isHome: _activeTab.isHome,
                        onHome: _loadHome,
                        onDownloads: _openDownloads,
                        tabCount: _activeTabs.where((t) => !t.isHome).length,
                        isPrivate: _isPrivateMode,
                        isAppFullScreen: _isAppFullScreen,
                        isDesktopMode: _activeTab.isDesktopMode,
                        onOpenTabs: _openTabsSheet,
                        onNewTab: () => _newTab(),
                        onMenu: _openMenu,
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
                    currentMatch: _findCurrent,
                    totalMatches: _findTotal,
                    onQueryChanged: (q) {
                      _findQuery = q;
                      _activeTab.controller.findInPage(q, forward: true);
                    },
                    onNext: () => _findQuery.isNotEmpty ? _activeTab.controller.findInPage(_findQuery, forward: true) : null,
                    onPrevious: () => _findQuery.isNotEmpty ? _activeTab.controller.findInPage(_findQuery, forward: false) : null,
                    onClose: () {
                      setState(() => _isFindInPageVisible = false);
                      _activeTab.controller.clearFindInPage();
                    },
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

  Widget _buildTabView(BrowserTabSession tab, {bool keyboardOpen = false}) {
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
        padding: EdgeInsets.only(top: _topBarHeight, bottom: keyboardOpen ? 0.0 : _bottomBarHeight),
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
