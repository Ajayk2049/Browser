import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../browser/utils/storage_persistence_helper.dart';

/// Persistent download tuning preferences (parallel connection count).
class DownloadPreferencesService extends ChangeNotifier {
  DownloadPreferencesService._internal();

  static final DownloadPreferencesService instance = DownloadPreferencesService._internal();

  static const String _fileName = 'download_preferences.json';
  static const int defaultParts = 4;
  static const int minParts = 1;
  static const int maxParts = 16;
  static const int defaultMaxConcurrent = 3;
  static const int minMaxConcurrent = 1;
  static const int maxFiniteConcurrent = 10;
  static const int unlimitedConcurrent = 999;
  static const int maxMaxConcurrent = unlimitedConcurrent;

  int _parts = defaultParts;
  int _maxConcurrent = defaultMaxConcurrent;
  bool _isInitialized = false;

  int get parts => _parts;
  int get maxConcurrent => _maxConcurrent;
  String get maxConcurrentLabel => _maxConcurrent > maxFiniteConcurrent ? 'Unlimited' : '$_maxConcurrent';

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    try {
      final content = await StoragePersistenceHelper.readData(_fileName);
      if (content == null || content.trim().isEmpty) return;
      final decoded = jsonDecode(content) as Map<String, dynamic>;
      final stored = (decoded['parts'] as num?)?.toInt();
      if (stored != null) {
        _parts = stored.clamp(minParts, maxParts);
      }
      final storedConcurrent = (decoded['maxConcurrent'] as num?)?.toInt();
      if (storedConcurrent != null) {
        _maxConcurrent = storedConcurrent.clamp(minMaxConcurrent, maxMaxConcurrent);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('DownloadPreferencesService.init error: $e');
    }
  }

  Future<void> setParts(int value) async {
    final next = value.clamp(minParts, maxParts);
    if (next == _parts) return;
    _parts = next;
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> setMaxConcurrent(int value) async {
    final next = value.clamp(minMaxConcurrent, maxMaxConcurrent);
    if (next == _maxConcurrent) return;
    _maxConcurrent = next;
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> _persist() async {
    try {
      await StoragePersistenceHelper.writeData(
        _fileName,
        jsonEncode({'parts': _parts, 'maxConcurrent': _maxConcurrent}),
      );
    } catch (e) {
      debugPrint('DownloadPreferencesService.setParts error: $e');
    }
  }
}
