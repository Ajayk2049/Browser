part of 'browser_screen.dart';

/// Media sniffing, YouTube stream resolution and the media grabber.
mixin _BrowserMediaMixin on _BrowserCoreMixin, State<BrowserScreen> {
  /// Media sniffers can emit bursts (especially after resume). Coalesce them
  /// into one rebuild instead of rebuilding the browser for every message.
  void _scheduleMediaSync() {
    if (!mounted) return;
    _mediaSyncTimer?.cancel();
    _mediaSyncTimer = Timer(const Duration(milliseconds: 50), () {
      if (mounted) _mediaVersionNotifier.value++;
    });
  }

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
    unawaited(BrowserShortcutHelper.openMediaGrabber(context, sheetItems, previews: previews));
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
    final displayable = UrlHelper.isDisplayableWebUrl(u) || (u == 'about:blank' && _activeTab.requestedUrl == 'about:blank');
    if (!displayable) return;
    final prevBookmarked = BookmarksService.instance.isBookmarked(_urlController.text);
    final nextBookmarked = BookmarksService.instance.isBookmarked(u);
    final wasYt = YoutubeGrabberService.extractVideoId(_urlController.text) != null;
    // Never overwrite text the user is currently editing in the address bar.
    if (!_isAddressBarFocused) _urlController.text = u;
    if (u.isNotEmpty && u != _homeUrl) {
      _activeTab
        ..url = u
        ..requestedUrl = u
        ..lastAccessedAtMs = DateTime.now().millisecondsSinceEpoch;
      if (!_isPrivateMode && u != 'about:blank') _schedulePersistTabs();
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
    if (idx >= 0) {
      _detectedMedia[idx] = detected;
    } else {
      _detectedMedia.add(detected);
    }
    _scheduleMediaSync();
  }
}
