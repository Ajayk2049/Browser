import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../utils/storage_persistence_helper.dart';

/// Represents a persistent tab record for session restoration.
/// Complies with rules.md §13, §29.1, §29.2 (< 200 lines).
class TabPersistenceRecord {
  final String id;
  final String url;
  final String title;
  final int lastAccessedAtMs;

  const TabPersistenceRecord({
    required this.id,
    required this.url,
    required this.title,
    this.lastAccessedAtMs = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'title': title,
        'lastAccessedAtMs': lastAccessedAtMs,
      };

  factory TabPersistenceRecord.fromJson(Map<String, dynamic> json, {int? fallbackTimestampMs}) {
    final rawTs = json['lastAccessedAtMs'];
    final ts = rawTs is int
        ? rawTs
        : (fallbackTimestampMs ?? DateTime.now().millisecondsSinceEpoch);
    return TabPersistenceRecord(
      id: json['id'] as String? ?? '',
      url: json['url'] as String? ?? '',
      title: json['title'] as String? ?? '',
      lastAccessedAtMs: ts,
    );
  }
}

/// Restored session snapshot containing non-expired tabs and last active URL.
class TabSessionSnapshot {
  final List<TabPersistenceRecord> tabs;
  final String? activeTabUrl;

  const TabSessionSnapshot({
    this.tabs = const [],
    this.activeTabUrl,
  });
}

/// Service managing persistent tab sessions across app restarts.
class TabPersistenceService {
  static final TabPersistenceService instance = TabPersistenceService._internal();

  TabPersistenceService._internal();

  static const String _fileName = 'tabs_session.json';

  static bool _isValidUrl(String url) =>
      url.isNotEmpty && url != 'Welcome to Dab Browser' && url != 'dab.app/home';

  /// Loads saved tabs, optionally pruning any inactive tab older than [autoCloseAfterDays].
  Future<TabSessionSnapshot> loadSession({int? autoCloseAfterDays, DateTime? now}) async {
    try {
      // Older builds mirrored this file to shared storage. It contains browsing
      // URLs, so discard the legacy mirror rather than restore it.
      await StoragePersistenceHelper.deleteExternalBackup(_fileName);
      final content = await StoragePersistenceHelper.readInternalOnly(_fileName);
      if (content == null || content.isEmpty) return const TabSessionSnapshot();

      final decoded = jsonDecode(content);
      final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
      List<dynamic> rawTabs = const [];
      String? activeUrl;

      if (decoded is List<dynamic>) {
        rawTabs = decoded;
      } else if (decoded is Map<String, dynamic>) {
        rawTabs = decoded['tabs'] as List<dynamic>? ?? const [];
        activeUrl = decoded['activeTabUrl'] as String?;
      }

      final parsed = rawTabs
          .whereType<Map<String, dynamic>>()
          .map((m) => TabPersistenceRecord.fromJson(m, fallbackTimestampMs: currentMs))
          .where((t) => _isValidUrl(t.url))
          .toList();

      if (autoCloseAfterDays == null || autoCloseAfterDays <= 0) {
        return TabSessionSnapshot(tabs: parsed, activeTabUrl: activeUrl);
      }

      final cutoffMs = currentMs - autoCloseAfterDays * Duration.millisecondsPerDay;
      final kept = parsed.where((t) => t.lastAccessedAtMs >= cutoffMs).toList();
      final validActiveUrl = activeUrl != null && kept.any((t) => t.url == activeUrl)
          ? activeUrl
          : (kept.isNotEmpty ? kept.last.url : null);

      if (kept.length != parsed.length) {
        await saveSession(kept, activeTabUrl: validActiveUrl);
      }

      return TabSessionSnapshot(tabs: kept, activeTabUrl: validActiveUrl);
    } catch (e) {
      debugPrint('TabPersistenceService.loadSession error: $e');
      return const TabSessionSnapshot();
    }
  }

  Future<List<TabPersistenceRecord>> loadSavedTabs() async {
    final snapshot = await loadSession();
    return snapshot.tabs;
  }

  Future<void> saveSession(List<TabPersistenceRecord> tabs, {String? activeTabUrl}) async {
    try {
      final valid = tabs.where((t) => _isValidUrl(t.url)).toList();
      final payload = {
        'activeTabUrl': activeTabUrl,
        'tabs': valid.map((t) => t.toJson()).toList(),
      };
      await StoragePersistenceHelper.writeData(_fileName, jsonEncode(payload), mirrorToExternal: false);
    } catch (e) {
      debugPrint('TabPersistenceService.saveSession error: $e');
    }
  }

  Future<void> saveTabs(List<TabPersistenceRecord> tabs) => saveSession(tabs);
}
