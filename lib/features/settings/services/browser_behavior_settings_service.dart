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
/// play and Media notification controls).
class BrowserBehaviorSettingsService extends ChangeNotifier {
  static final BrowserBehaviorSettingsService instance =
      BrowserBehaviorSettingsService._internal();

  BrowserBehaviorSettingsService._internal();

  static const String _fileName = 'browser_behavior_settings.json';
  static const MethodChannel _channel = MethodChannel('com.dab/downloader');

  AppLinksMode _appLinksMode = AppLinksMode.prompt;
  bool _backgroundPlayEnabled = false;
  bool _mediaControlsEnabled = true;
  bool _notificationsGranted = true;
  Future<void>? _initFuture;

  AppLinksMode get appLinksMode => _appLinksMode;
  bool get backgroundPlayEnabled => _backgroundPlayEnabled;
  bool get mediaControlsEnabled => _mediaControlsEnabled;
  bool get pipEnabled => false;
  bool get notificationsGranted => _notificationsGranted;

  Future<void> init() => _initFuture ??= _performInit();

  Future<void> _performInit() async {
    try {
      final content = await StoragePersistenceHelper.readData(_fileName);
      if (content != null && content.trim().isNotEmpty) {
        final map = jsonDecode(content) as Map<String, dynamic>;
        _appLinksMode = AppLinksMode.fromKey(map['appLinksMode'] as String?);
        _backgroundPlayEnabled = map['backgroundPlayEnabled'] as bool? ?? false;
        _mediaControlsEnabled = map['mediaControlsEnabled'] as bool? ?? true;
        notifyListeners();
      }
      await refreshPermissionStatus();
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

  Future<void> refreshPermissionStatus() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getMediaPermissionsStatus');
      if (res == null) return;
      _notificationsGranted = res['notifications'] as bool? ?? true;
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> requestNotificationPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('requestNotificationPermission') ?? false;
      _notificationsGranted = granted;
      notifyListeners();
      return granted;
    } catch (_) {
      return false;
    }
  }

  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  @visibleForTesting
  void setForTesting({
    AppLinksMode? appLinksMode,
    bool? backgroundPlayEnabled,
    bool? mediaControlsEnabled,
    bool? notificationsGranted,
  }) {
    if (appLinksMode != null) _appLinksMode = appLinksMode;
    if (backgroundPlayEnabled != null) _backgroundPlayEnabled = backgroundPlayEnabled;
    if (mediaControlsEnabled != null) _mediaControlsEnabled = mediaControlsEnabled;
    if (notificationsGranted != null) _notificationsGranted = notificationsGranted;
    _initFuture = Future<void>.value();
    notifyListeners();
  }

  Future<void> _syncToNative() async {
    try {
      await _channel.invokeMethod('syncBrowserBehavior', {
        'appLinksMode': _appLinksMode.storageKey,
        'backgroundPlayEnabled': _backgroundPlayEnabled,
        'mediaControlsEnabled': _mediaControlsEnabled,
        'pipEnabled': false,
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
          'pipEnabled': false,
        }),
      );
    } catch (e) {
      debugPrint('BrowserBehaviorSettingsService._persist error: $e');
    }
  }
}
