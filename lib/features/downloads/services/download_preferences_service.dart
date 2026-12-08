import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../browser/utils/storage_persistence_helper.dart';

enum DownloadSortBy {
  date('Sort by date'),
  name('Sort by name'),
  size('Sort by size');

  const DownloadSortBy(this.label);
  final String label;

  static DownloadSortBy fromKey(String? key) => values.firstWhere(
        (v) => v.name == key,
        orElse: () => DownloadSortBy.date,
      );
}

/// Persistent download tuning and list sorting preferences.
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
  DownloadSortBy _sortBy = DownloadSortBy.date;
  bool _confirmBeforeDownload = false;
  bool _confirmBeforeTorrent = true;
  bool _isInitialized = false;

  int get parts => _parts;
  int get maxConcurrent => _maxConcurrent;
  DownloadSortBy get sortBy => _sortBy;
  bool get confirmBeforeDownload => _confirmBeforeDownload;
  bool get confirmBeforeTorrent => _confirmBeforeTorrent;
  bool get isInitialized => _isInitialized;
  String get maxConcurrentLabel => _maxConcurrent > maxFiniteConcurrent ? 'Unlimited' : '$_maxConcurrent';

  static bool isTorrentOrMagnet(String url) {
    final lower = url.trim().toLowerCase();
    if (lower.startsWith('magnet:')) return true;
    final clean = lower.split('?').first.split('#').first;
    return clean.endsWith('.torrent') || lower.contains('.torrent');
  }

  bool shouldConfirmDownload(String url) =>
      isTorrentOrMagnet(url) ? _confirmBeforeTorrent : _confirmBeforeDownload;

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
      _sortBy = DownloadSortBy.fromKey(decoded['sortBy'] as String?);
      _confirmBeforeDownload = decoded['confirmBeforeDownload'] as bool? ?? false;
      _confirmBeforeTorrent = decoded['confirmBeforeTorrent'] as bool? ?? true;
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

  Future<void> setSortBy(DownloadSortBy value) async {
    if (value == _sortBy) return;
    _sortBy = value;
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> setConfirmBeforeDownload(bool value) async {
    if (value == _confirmBeforeDownload) return;
    _confirmBeforeDownload = value;
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> setConfirmBeforeTorrent(bool value) async {
    if (value == _confirmBeforeTorrent) return;
    _confirmBeforeTorrent = value;
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> _persist() async {
    try {
      await StoragePersistenceHelper.writeData(
        _fileName,
        jsonEncode({
          'parts': _parts,
          'maxConcurrent': _maxConcurrent,
          'sortBy': _sortBy.name,
          'confirmBeforeDownload': _confirmBeforeDownload,
          'confirmBeforeTorrent': _confirmBeforeTorrent,
        }),
      );
    } catch (e) {
      debugPrint('DownloadPreferencesService.setParts error: $e');
    }
  }
}
