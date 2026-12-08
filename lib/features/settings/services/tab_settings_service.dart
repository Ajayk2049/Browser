import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../browser/utils/storage_persistence_helper.dart';

/// How long inactive tabs are kept before automatic cleanup.
enum TabAutoClosePeriod {
  never,
  days3,
  days7,
  days15,
  days30;

  int? get days {
    switch (this) {
      case TabAutoClosePeriod.never:
        return null;
      case TabAutoClosePeriod.days3:
        return 3;
      case TabAutoClosePeriod.days7:
        return 7;
      case TabAutoClosePeriod.days15:
        return 15;
      case TabAutoClosePeriod.days30:
        return 30;
    }
  }

  String get label {
    switch (this) {
      case TabAutoClosePeriod.never:
        return 'Never';
      case TabAutoClosePeriod.days3:
        return 'After 3 days';
      case TabAutoClosePeriod.days7:
        return 'After 7 days';
      case TabAutoClosePeriod.days15:
        return 'After 15 days';
      case TabAutoClosePeriod.days30:
        return 'After 30 days';
    }
  }
}

/// User preferences model for tab management.
/// Complies with rules.md §13, §29.2 (< 200 lines).
class TabSettingsModel {
  final TabAutoClosePeriod autoClosePeriod;

  const TabSettingsModel({
    this.autoClosePeriod = TabAutoClosePeriod.never,
  });

  TabSettingsModel copyWith({TabAutoClosePeriod? autoClosePeriod}) {
    return TabSettingsModel(
      autoClosePeriod: autoClosePeriod ?? this.autoClosePeriod,
    );
  }

  Map<String, dynamic> toJson() => {
        'autoClosePeriod': autoClosePeriod.name,
      };

  factory TabSettingsModel.fromJson(Map<String, dynamic> json) {
    final raw = json['autoClosePeriod'] as String?;
    final period = TabAutoClosePeriod.values.firstWhere(
      (p) => p.name == raw,
      orElse: () => TabAutoClosePeriod.never,
    );
    return TabSettingsModel(autoClosePeriod: period);
  }
}

/// Persistent service managing tab auto-close preferences.
class TabSettingsService extends ChangeNotifier {
  static final TabSettingsService instance = TabSettingsService._internal();

  TabSettingsService._internal();

  static const String _fileName = 'tab_settings.json';
  TabSettingsModel _settings = const TabSettingsModel();
  Future<void>? _initFuture;

  TabSettingsModel get settings => _settings;

  Future<void> init() => _initFuture ??= _performInit();

  Future<void> _performInit() async {
    try {
      final content = await StoragePersistenceHelper.readData(_fileName);
      if (content != null && content.trim().isNotEmpty) {
        final decoded = jsonDecode(content) as Map<String, dynamic>;
        _settings = TabSettingsModel.fromJson(decoded);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('TabSettingsService.init error: $e');
    }
  }

  Future<void> updateSettings(TabSettingsModel Function(TabSettingsModel current) updater) async {
    _settings = updater(_settings);
    notifyListeners();
    try {
      final data = jsonEncode(_settings.toJson());
      await StoragePersistenceHelper.writeData(_fileName, data);
    } catch (e) {
      debugPrint('TabSettingsService.updateSettings error: $e');
    }
  }
}
