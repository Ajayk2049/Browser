part of 'browser_screen.dart';

/// Screen layout, tab viewport composition and the overflow-menu overlay.
mixin _BrowserViewMixin on
    _BrowserCoreMixin,
    _BrowserChromeMixin,
    _BrowserTabsMixin,
    _BrowserMediaMixin,
    _BrowserNavigationMixin,
    _BrowserTabViewsMixin,
    State<BrowserScreen> {
  Widget _menuOverlay() {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final key = '${_activeTab.canGoForward}|$_isAppFullScreen|${_activeTab.isHome}|${_activeTab.isDesktopMode}|$bottomInset';
    if (_menuOverlayWidget == null || _menuOverlayKey != key) {
      _menuOverlayKey = key;
      _menuOverlayWidget = BrowserMenuOverlay(
        canGoForward: _activeTab.canGoForward,
        isAppFullScreen: _isAppFullScreen,
        isHome: _activeTab.isHome,
        isDesktopMode: _activeTab.isDesktopMode,
        bottom: _bottomBarHeight + bottomInset + 8.0,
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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final isTablet = ResponsiveLayout.isTablet(context);
    final effectiveBottomBarHeight = isTablet ? 0.0 : _bottomBarHeight;
    final effectiveTopBarHeight = _topBarHeight + (isTablet ? TabletTabStrip.height : 0.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final homeCanvas = isDark ? AppColors.homeBackgroundDark : AppColors.homeBackgroundLight;
    // The start page and the error page paint [homeCanvas] themselves, so the
    // status/address-bar strip must use the same color to avoid a visible seam.
    final usesCanvasBody = _activeTab.isHome || _activeTab.pageError != null;
    final barBgColor = _isPrivateMode ? AppColors.homeBackgroundDark : (usesCanvasBody ? homeCanvas : colorScheme.surface);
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
          // The bottom bar owns the navigation-bar inset itself so its color
          // can extend to the physical screen edge (the inner SafeArea inside
          // BrowserBottomBar pads the touch targets).
          bottom: false,
          left: !hideChrome,
          right: !hideChrome,
          child: Stack(
            children: [
              Positioned.fill(
                child: IndexedStack(
                  index: activeIndex,
                  children: [for (final tab in allTabs) _cachedTabView(tab, keyboardOpen: keyboardOpen, bottomInset: bottomInset)],
                ),
              ),
              if (!hideChrome && !_activeTab.isHome)
                FloatingMediaGrabberButton(
                  count: _detectedMedia.length,
                  loading: _isDetecting,
                  forceVisible: YoutubeGrabberService.extractVideoId(_activeTab.url) != null,
                  chromeAnimation: keyboardOpen ? null : _chromeAnimation,
                  bottomBarHeight: effectiveBottomBarHeight,
                  bottomInset: bottomInset,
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
                          offset: Offset(0, -effectiveTopBarHeight * (1.0 - t)),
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
                                if (isTablet)
                                  TabletTabStrip(
                                    tabs: [
                                      for (final t in _activeTabs)
                                        t.info(isActive: t.id == _activeTabId),
                                    ],
                                    activeTabId: _activeTabId,
                                    isPrivate: _isPrivateMode,
                                    onSelectTab: _selectTab,
                                    onCloseTab: _closeTab,
                                    onNewTab: () => _newTab(),
                                    onTogglePrivate: () {
                                      final nextPrivate = !_isPrivateMode;
                                      final targetPool = nextPrivate ? _privateTabs : _normalTabs;
                                      if (targetPool.isEmpty) {
                                        _newTab(nextPrivate);
                                      } else {
                                        setState(() => _isPrivateMode = nextPrivate);
                                        _selectTab(targetPool.first.id);
                                      }
                                    },
                                  ),
                                if (isTablet)
                                  TabletNavigationBar(
                                    canGoBack: _activeTab.canGoBack,
                                    canGoForward: _activeTab.canGoForward,
                                    isHome: _activeTab.isHome,
                                    isPrivate: _isPrivateMode,
                                    isAppFullScreen: _isAppFullScreen,
                                    isDesktopMode: _activeTab.isDesktopMode,
                                    canShare: !_activeTab.isHome && !_activeTab.isInternalPage && _activeTab.url.isNotEmpty,
                                    onBack: () => _activeTab.controller.goBack(),
                                    onForward: () => _activeTab.controller.goForward(),
                                    onHome: _loadHome,
                                    onShare: _sharePage,
                                    onDownloads: _openDownloads,
                                    onBookmarks: _openBookmarks,
                                    onMenuAction: _handleMenuAction,
                                    addressBar: BrowserAddressBar(
                                      controller: _urlController,
                                      focusNode: _urlFocusNode,
                                      onSubmitted: _handleSubmit,
                                      isBookmarked: !_activeTab.isHome && isCurrentBookmarked,
                                      onToggleBookmark: _activeTab.isHome ? null : _toggleBookmark,
                                      onOpenPageInfo: _openPageSecurity,
                                      onReload: () {
                                        if (!_activeTab.isHome) {
                                          setState(() => _activeTab.pageError = null);
                                          unawaited(_activeTab.controller.retry());
                                        }
                                      },
                                      onStop: _activeTab.isHome ? null : () => unawaited(_activeTab.controller.stop()),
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
                                  )
                                else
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
                                      unawaited(_activeTab.controller.retry());
                                    }
                                  },
                                  onStop: _activeTab.isHome ? null : () => unawaited(_activeTab.controller.stop()),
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
              if (!hideChrome && !keyboardOpen && !isTablet)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _chromeAnimation,
                      builder: (context, child) {
                        final t = _shouldPinChrome ? 1.0 : _chromeAnimation.value;
                        // Include the system inset so the bar slides fully past
                        // the physical bottom edge instead of leaving a strip.
                        return Transform.translate(
                          offset: Offset(0, (_bottomBarHeight + bottomInset) * (1.0 - t)),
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
                  bottom: keyboardOpen ? 0.0 : effectiveBottomBarHeight + bottomInset,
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
    // Keep the status/navigation icons legible now that the bars paint down to
    // the physical screen edges (private mode is dark even in a light theme).
    final darkSystemBars = isDark || _isPrivateMode;
    final systemBars = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: darkSystemBars ? Brightness.light : Brightness.dark,
        statusBarBrightness: darkSystemBars ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: darkSystemBars ? const Color(0xFF131620) : colorScheme.surfaceContainerLowest,
        systemNavigationBarIconBrightness: darkSystemBars ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: screen,
    );
    if (PlatformViewRendering.useHcpp) return systemBars;
    // No ripple/highlight animations over GeckoView on classic HC.
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: systemBars,
    );
  }
}
