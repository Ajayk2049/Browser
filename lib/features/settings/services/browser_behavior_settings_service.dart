import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../browser/utils/storage_persistence_helper.dart';

enum AppLinksMode {
  prompt('prompt', 'Ask before opening', 'Confirm before leaving Dab Browser for an external app'),
  always('always', 'Open in app directly', 'Launch matching external apps automatically'),
  browser('browser', 'Always keep in browser', 'Block external app handoffs and stay in Dab Browser');

  const AppLinksMode(this.storageKey, this.label, this.description);
  final String storageKey;
  final String label;
  final String description;

  static AppLinksMode fromKey(String? key) => values.firstWhere(
        (m) => m.storageKey == key,
        orElse: () => AppLinksMode.prompt,
      );
}

/// Manages external app link behavior and Media & Playback toggles (Background
/// play, Media notification controls, and Picture-in-Picture).
class BrowserBehaviorSettingsService extends ChangeNotifier {
  static final BrowserBehaviorSettingsService instance =
      BrowserBehaviorSettingsService._internal();

  BrowserBehaviorSettingsService._internal();

  static const String _fileName = 'browser_behavior_settings.json';
  static const MethodChannel _channel = MethodChannel('com.dab/downloader');

  AppLinksMode _appLinksMode = AppLinksMode.prompt;
  bool _backgroundPlayEnabled = false;
  bool _mediaControlsEnabled = true;
  bool _pipEnabled = true;
  bool _isInitialized = false;

  AppLinksMode get appLinksMode => _appLinksMode;
  bool get backgroundPlayEnabled => _backgroundPlayEnabled;
  bool get mediaControlsEnabled => _mediaControlsEnabled;
  bool get pipEnabled => _pipEnabled;

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    try {
      final content = await StoragePersistenceHelper.readData(_fileName);
      if (content != null && content.trim().isNotEmpty) {
        final map = jsonDecode(content) as Map<String, dynamic>;
        _appLinksMode = AppLinksMode.fromKey(map['appLinksMode'] as String?);
        _backgroundPlayEnabled = map['backgroundPlayEnabled'] as bool? ?? false;
        _mediaControlsEnabled = map['mediaControlsEnabled'] as bool? ?? true;
        _pipEnabled = map['pipEnabled'] as bool? ?? true;
        notifyListeners();
      }
      await _syncToNative();
    } catch (e) {
      debugPrint('BrowserBehaviorSettingsService.init error: $e');
    }
  }

  Future<void> setAppLinksMode(AppLinksMode mode) async {
    if (_appLinksMode == mode) return;
    _appLinksMode = mode;
    notifyListeners();
    await _syncToNative();
    await _persist();
  }

  Future<void> setBackgroundPlayEnabled(bool enabled) async {
    if (_backgroundPlayEnabled == enabled) return;
    _backgroundPlayEnabled = enabled;
    notifyListeners();
    await _syncToNative();
    await _persist();
  }

  Future<void> setMediaControlsEnabled(bool enabled) async {
    if (_mediaControlsEnabled == enabled) return;
    _mediaControlsEnabled = enabled;
    notifyListeners();
    await _syncToNative();
    await _persist();
  }

  Future<void> setPipEnabled(bool enabled) async {
    if (_pipEnabled == enabled) return;
    _pipEnabled = enabled;
    notifyListeners();
    await _syncToNative();
    await _persist();
  }

  @visibleForTesting
  void setForTesting({
    AppLinksMode? appLinksMode,
    bool? backgroundPlayEnabled,
    bool? mediaControlsEnabled,
    bool? pipEnabled,
  }) {
    if (appLinksMode != null) _appLinksMode = appLinksMode;
    if (backgroundPlayEnabled != null) _backgroundPlayEnabled = backgroundPlayEnabled;
    if (mediaControlsEnabled != null) _mediaControlsEnabled = mediaControlsEnabled;
    if (pipEnabled != null) _pipEnabled = pipEnabled;
    _isInitialized = true;
    notifyListeners();
  }

  Future<void> _syncToNative() async {
    try {
      await _channel.invokeMethod('syncBrowserBehavior', {
        'appLinksMode': _appLinksMode.storageKey,
        'backgroundPlayEnabled': _backgroundPlayEnabled,
        'mediaControlsEnabled': _mediaControlsEnabled,
        'pipEnabled': _pipEnabled,
      });
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      await StoragePersistenceHelper.writeData(
        _fileName,
        jsonEncode({
          'appLinksMode': _appLinksMode.storageKey,
          'backgroundPlayEnabled': _backgroundPlayEnabled,
          'mediaControlsEnabled': _mediaControlsEnabled,
          'pipEnabled': _pipEnabled,
        }),
      );
    } catch (e) {
      debugPrint('BrowserBehaviorSettingsService._persist error: $e');
    }
  }
}
