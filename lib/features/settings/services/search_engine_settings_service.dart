import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../browser/models/search_engine.dart';
import '../../browser/utils/storage_persistence_helper.dart';

/// Persistent model for search engine preferences.
/// Complies with rules.md §13, §29.2 (< 200 lines).
class SearchEngineSettingsModel {
  static const List<SearchEngine> defaultBuiltInOrder = [
    SearchEngine.google,
    SearchEngine.duckDuckGo,
    SearchEngine.bing,
    SearchEngine.brave,
    SearchEngine.startpage,
  ];

  final SearchEngine defaultEngine;
  final bool searchSuggestions;
  final String safeSearchMode; // 'Strict', 'Moderate', 'Off'
  final String customEngineName;
  final String customEngineUrl;
  final List<SearchEngine> engineOrder;
  final List<SearchEngine> removedEngines;

  const SearchEngineSettingsModel({
    this.defaultEngine = SearchEngine.google,
    this.searchSuggestions = true,
    this.safeSearchMode = 'Moderate',
    this.customEngineName = '',
    this.customEngineUrl = '',
    this.engineOrder = defaultBuiltInOrder,
    this.removedEngines = const [],
  });

  /// Active built-in search engines in the user's configured order.
  List<SearchEngine> get orderedActiveEngines {
    final removedSet = removedEngines.toSet();
    final ordered = <SearchEngine>[];
    for (final e in engineOrder) {
      if (e != SearchEngine.custom && !removedSet.contains(e) && !ordered.contains(e)) {
        ordered.add(e);
      }
    }
    for (final e in defaultBuiltInOrder) {
      if (!removedSet.contains(e) && !ordered.contains(e)) {
        ordered.add(e);
      }
    }
    if (ordered.isEmpty) {
      return const [SearchEngine.google];
    }
    return List.unmodifiable(ordered);
  }

  SearchEngineSettingsModel copyWith({
    SearchEngine? defaultEngine,
    bool? searchSuggestions,
    String? safeSearchMode,
    String? customEngineName,
    String? customEngineUrl,
    List<SearchEngine>? engineOrder,
    List<SearchEngine>? removedEngines,
  }) {
    return SearchEngineSettingsModel(
      defaultEngine: defaultEngine ?? this.defaultEngine,
      searchSuggestions: searchSuggestions ?? this.searchSuggestions,
      safeSearchMode: safeSearchMode ?? this.safeSearchMode,
      customEngineName: customEngineName ?? this.customEngineName,
      customEngineUrl: customEngineUrl ?? this.customEngineUrl,
      engineOrder: engineOrder ?? this.engineOrder,
      removedEngines: removedEngines ?? this.removedEngines,
    );
  }

  Map<String, dynamic> toJson() => {
        'defaultEngine': defaultEngine.name,
        'searchSuggestions': searchSuggestions,
        'safeSearchMode': safeSearchMode,
        'customEngineName': customEngineName,
        'customEngineUrl': customEngineUrl,
        'engineOrder': engineOrder.map((e) => e.name).toList(),
        'removedEngines': removedEngines.map((e) => e.name).toList(),
      };

  static List<SearchEngine> _parseEngineList(dynamic raw, List<SearchEngine> fallback) {
    if (raw is! List) return fallback;
    final parsed = <SearchEngine>[];
    for (final item in raw) {
      if (item is String) {
        for (final e in SearchEngine.values) {
          if (e.name == item && e != SearchEngine.custom && !parsed.contains(e)) {
            parsed.add(e);
            break;
          }
        }
      }
    }
    return parsed;
  }

  factory SearchEngineSettingsModel.fromJson(Map<String, dynamic> json) {
    final engineName = json['defaultEngine'] as String? ?? 'google';
    final engine = SearchEngine.values.firstWhere(
      (e) => e.name == engineName,
      orElse: () => SearchEngine.google,
    );
    final rawOrder = json['engineOrder'];
    final order = rawOrder is List ? _parseEngineList(rawOrder, defaultBuiltInOrder) : defaultBuiltInOrder;
    final removed = _parseEngineList(json['removedEngines'], const []);
    return SearchEngineSettingsModel(
      defaultEngine: engine,
      searchSuggestions: json['searchSuggestions'] as bool? ?? true,
      safeSearchMode: json['safeSearchMode'] as String? ?? 'Moderate',
      customEngineName: json['customEngineName'] as String? ?? '',
      customEngineUrl: json['customEngineUrl'] as String? ?? '',
      engineOrder: order.isEmpty ? defaultBuiltInOrder : order,
      removedEngines: removed,
    );
  }
}

/// Persistent service managing search engine settings across the app.
class SearchEngineSettingsService extends ChangeNotifier {
  static final SearchEngineSettingsService instance = SearchEngineSettingsService._internal();

  SearchEngineSettingsService._internal();

  static const String _fileName = 'search_engine_settings.json';
  SearchEngineSettingsModel _settings = const SearchEngineSettingsModel();
  bool _isInitialized = false;

  SearchEngineSettingsModel get settings => _settings;

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    try {
      final content = await StoragePersistenceHelper.readData(_fileName);
      if (content != null && content.trim().isNotEmpty) {
        final decoded = jsonDecode(content) as Map<String, dynamic>;
        _settings = SearchEngineSettingsModel.fromJson(decoded);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('SearchEngineSettingsService.init error: $e');
    }
  }

  Future<void> updateSettings(SearchEngineSettingsModel Function(SearchEngineSettingsModel current) updater) async {
    _settings = updater(_settings);
    notifyListeners();
    try {
      final data = jsonEncode(_settings.toJson());
      await StoragePersistenceHelper.writeData(_fileName, data);
    } catch (e) {
      debugPrint('SearchEngineSettingsService.updateSettings error: $e');
    }
  }

  /// Reorders the active built-in search engines cleanly.
  Future<void> reorderEngines(int oldIndex, int newIndex) async {
    final active = List<SearchEngine>.from(_settings.orderedActiveEngines);
    if (oldIndex < 0 || oldIndex >= active.length) return;
    var targetIndex = newIndex;
    if (oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    if (targetIndex < 0 || targetIndex >= active.length) return;
    final moved = active.removeAt(oldIndex);
    active.insert(targetIndex, moved);
    await updateSettings((s) => s.copyWith(engineOrder: active));
  }

  /// Removes a built-in search engine while keeping at least one active.
  Future<void> removeEngine(SearchEngine engine) async {
    final active = _settings.orderedActiveEngines;
    if (active.length <= 1 || !active.contains(engine)) return;
    final updatedOrder = active.where((e) => e != engine).toList();
    final updatedRemoved = List<SearchEngine>.from(_settings.removedEngines);
    if (!updatedRemoved.contains(engine)) {
      updatedRemoved.add(engine);
    }
    final nextDefault = _settings.defaultEngine == engine ? updatedOrder.first : _settings.defaultEngine;
    await updateSettings((s) => s.copyWith(
          defaultEngine: nextDefault,
          engineOrder: updatedOrder,
          removedEngines: updatedRemoved,
        ));
  }

  /// Restores all default built-in search engines and ordering.
  Future<void> restoreDefaultEngines() async {
    await updateSettings((s) => s.copyWith(
          engineOrder: SearchEngineSettingsModel.defaultBuiltInOrder,
          removedEngines: const [],
        ));
  }
}
