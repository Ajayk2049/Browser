import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../browser/utils/storage_persistence_helper.dart';

/// Determines what opens when the browser cold-starts.
enum StartupMode {
  homepage,
  continueLast,
  google,
  youtube,
  custom;

  String get label {
    switch (this) {
      case StartupMode.homepage:
        return 'Homepage';
      case StartupMode.continueLast:
        return 'Continue where you left off';
      case StartupMode.google:
        return 'Google';
      case StartupMode.youtube:
        return 'YouTube';
      case StartupMode.custom:
        return 'Custom URL';
    }
  }

  String get subtitle {
    switch (this) {
      case StartupMode.homepage:
        return 'Open Explore & Discover on launch';
      case StartupMode.continueLast:
        return 'Restore the last tab you were viewing';
      case StartupMode.google:
        return 'https://www.google.com';
      case StartupMode.youtube:
        return 'https://m.youtube.com';
      case StartupMode.custom:
        return 'Open a custom web address on launch';
    }
  }

  String? get fixedUrl {
    switch (this) {
      case StartupMode.google:
        return 'https://www.google.com';
      case StartupMode.youtube:
        return 'https://m.youtube.com';
      case StartupMode.homepage:
      case StartupMode.continueLast:
      case StartupMode.custom:
        return null;
    }
  }
}

/// User preferences model for homepage behaviors and contents.
/// Complies with rules.md §13, §29.2 (< 200 lines).
class HomepageSettingsModel {
  final StartupMode startupMode;
  final String customHomepageUrl;
  final bool showTopSites;
  final bool showBookmarksBar;

  const HomepageSettingsModel({
    this.startupMode = StartupMode.homepage,
    this.customHomepageUrl = '',
    this.showTopSites = true,
    this.showBookmarksBar = true,
  });

  /// Returns the fixed/custom URL to load on cold start, or null for
  /// [StartupMode.homepage] and [StartupMode.continueLast].
  String? get resolvedStartupUrl {
    if (startupMode == StartupMode.custom) {
      final trimmed = customHomepageUrl.trim();
      return trimmed.isNotEmpty ? trimmed : null;
    }
    return startupMode.fixedUrl;
  }

  HomepageSettingsModel copyWith({
    StartupMode? startupMode,
    String? customHomepageUrl,
    bool? showTopSites,
    bool? showBookmarksBar,
  }) {
    return HomepageSettingsModel(
      startupMode: startupMode ?? this.startupMode,
      customHomepageUrl: customHomepageUrl ?? this.customHomepageUrl,
      showTopSites: showTopSites ?? this.showTopSites,
      showBookmarksBar: showBookmarksBar ?? this.showBookmarksBar,
    );
  }

  Map<String, dynamic> toJson() => {
        'startupMode': startupMode.name,
        'customHomepageUrl': customHomepageUrl,
        'showTopSites': showTopSites,
        'showBookmarksBar': showBookmarksBar,
      };

  factory HomepageSettingsModel.fromJson(Map<String, dynamic> json) {
    final customUrl = (json['customHomepageUrl'] as String? ?? '').trim();
    final rawMode = json['startupMode'] as String?;
    StartupMode resolvedMode;
    if (rawMode != null) {
      resolvedMode = StartupMode.values.firstWhere(
        (m) => m.name == rawMode,
        orElse: () => StartupMode.homepage,
      );
    } else if (json['openOnStartup'] == false) {
      resolvedMode = StartupMode.continueLast;
    } else if (customUrl.isNotEmpty) {
      resolvedMode = StartupMode.custom;
    } else {
      resolvedMode = StartupMode.homepage;
    }

    return HomepageSettingsModel(
      startupMode: resolvedMode,
      customHomepageUrl: customUrl,
      showTopSites: json['showTopSites'] as bool? ?? true,
      showBookmarksBar: json['showBookmarksBar'] as bool? ?? true,
    );
  }
}

/// Persistent service managing homepage and startup settings.
class HomepageSettingsService extends ChangeNotifier {
  static final HomepageSettingsService instance = HomepageSettingsService._internal();

  HomepageSettingsService._internal();

  static const String _fileName = 'homepage_settings.json';
  HomepageSettingsModel _settings = const HomepageSettingsModel();
  Future<void>? _initFuture;

  HomepageSettingsModel get settings => _settings;

  Future<void> init() => _initFuture ??= _performInit();

  Future<void> _performInit() async {
    try {
      final content = await StoragePersistenceHelper.readData(_fileName);
      if (content != null && content.trim().isNotEmpty) {
        final decoded = jsonDecode(content) as Map<String, dynamic>;
        _settings = HomepageSettingsModel.fromJson(decoded);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('HomepageSettingsService.init error: $e');
    }
  }

  Future<void> updateSettings(HomepageSettingsModel Function(HomepageSettingsModel current) updater) async {
    _settings = updater(_settings);
    notifyListeners();
    try {
      final data = jsonEncode(_settings.toJson());
      await StoragePersistenceHelper.writeData(_fileName, data);
    } catch (e) {
      debugPrint('HomepageSettingsService.updateSettings error: $e');
    }
  }
}
