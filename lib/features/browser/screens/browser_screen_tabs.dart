part of 'browser_screen.dart';

/// Tab pools, selection, session restore and the tabs sheet.
mixin _BrowserTabsMixin on _BrowserCoreMixin, _BrowserChromeMixin, State<BrowserScreen> {
  Future<void> _consumePendingExternalUrl() async {
    try {
      final url = await _channel.invokeMethod<String>('consumePendingExternalUrl');
      if (mounted && url != null && url.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _handleExternalUrl(url.trim());
        });
      }
    } catch (_) {}
  }

  void _handleExternalUrl(String url) {
    if (UrlHelper.isDownloadable(url)) {
      _promptDownload(url);
    } else if (UrlHelper.isDisplayableWebUrl(url)) {
      _openInNewTab(url, isPrivate: false);
    }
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
        // Never restore external schemes or transient engine documents.
        if (!UrlHelper.isDisplayableWebUrl(rec.url)) continue;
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
          if (_normalTabs.isEmpty) _createTab();
          target.lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
          _activeTabId = target.id;
          _urlController.text = target.url;
        } else {
          final startupUrl = hs.resolvedStartupUrl;
          if (startupUrl != null && startupUrl.isNotEmpty) {
            _activeTab
              ..url = startupUrl
              ..requestedUrl = UrlHelper.isDisplayableWebUrl(startupUrl) ? startupUrl : ''
              ..lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
            _urlController.text = startupUrl;
          }
        }
      }
      _activeTab.isLoaded = true;
    });
  }

  void _selectTab(String id, [bool? isPrivate]) {
    if (_isFindInPageVisible) {
      _isFindInPageVisible = false;
      _activeTab.controller.clearFindInPage();
    }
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

  void _newTab([bool? isPrivate, bool focusAddressBar = true]) {
    if (_isFindInPageVisible) {
      _isFindInPageVisible = false;
      _activeTab.controller.clearFindInPage();
    }
    final oldTab = _activeTab;
    _lastCheckedVideoId = null;
    setState(() {
      final priv = isPrivate ?? _isPrivateMode;
      _isPrivateMode = priv;
      final pool = priv ? _privateTabs : _normalTabs;
      final existingHome = pool.cast<BrowserTabSession?>().firstWhere((t) => t?.isHome ?? false, orElse: () => null);
      _activeTabId = (existingHome ?? _createTab(_homeUrl, priv)).id;
      _urlController.text = '';
      _detectedMedia.clear();
    });
    _syncLoadProgress();
    if (oldTab.id != _activeTab.id && !oldTab.isHome) oldTab.controller.setActive(false);
    _setChromeVisible(true);
    if (focusAddressBar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _urlFocusNode.requestFocus();
      });
    }
  }

  void _openInNewTab(String url, {bool? isPrivate, bool isDesktopMode = false}) {
    if (url.trim().isEmpty) return;
    if (_isFindInPageVisible) {
      _isFindInPageVisible = false;
      _activeTab.controller.clearFindInPage();
    }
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
          _isPrivateMode = false;
          if (_normalTabs.isEmpty) _createTab();
          _activeTabId = _normalTabs.last.id;
        } else {
          _activeTabId = _createTab().id;
        }
      } else if (_activeTabId == id) {
        _activeTabId = pool[idx < pool.length ? idx : pool.length - 1].id;
      }
      _urlController.text = _activeTab.isHome ? '' : _activeTab.url;
      _detectedMedia.clear();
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
      _privateTabs.clear();
      _notifyPrivateCount();
      if (_isPrivateMode) {
        _isPrivateMode = false;
        if (_normalTabs.isEmpty) _createTab();
        _activeTabId = _normalTabs.last.id;
        _urlController.text = _activeTab.isHome ? '' : _activeTab.url;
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
}
