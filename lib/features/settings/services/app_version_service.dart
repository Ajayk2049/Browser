import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'app_update_installer.dart';

/// Version metadata for the installed build and the latest version published
/// in the project's GitHub repository.
class AppVersionInfo {
  final String versionName;
  final int buildNumber;
  final List<String> supportedAbis;
  final String? latestVersion;
  final int? latestBuild;
  final bool updateAvailable;
  final bool latestCheckFailed;
  final String? releaseNotes;
  final String? releasePageUrl;
  final AppReleaseAsset? matchedAsset;

  const AppVersionInfo({
    required this.versionName,
    required this.buildNumber,
    this.supportedAbis = const [],
    this.latestVersion,
    this.latestBuild,
    this.updateAvailable = false,
    this.latestCheckFailed = false,
    this.releaseNotes,
    this.releasePageUrl,
    this.matchedAsset,
  });

  /// Example: `Version 1.0.0`.
  String get shortInstalledLabel =>
      versionName.isEmpty ? 'Version unavailable' : 'Version $versionName';

  /// Example: `Version 1.0.0 (Build 1)`.
  String get installedLabel => versionName.isEmpty
      ? 'Version unavailable'
      : 'Version $versionName (Build $buildNumber)';

  /// Example: `1.0.1`.
  String get shortLatestLabel => latestVersion ?? 'Unknown';

  /// Example: `1.0.0 (Build 1)`.
  String get latestPatchLabel {
    if (latestVersion == null) return 'Unknown';
    return latestBuild == null
        ? latestVersion!
        : '$latestVersion (Build $latestBuild)';
  }
}

class _RemoteReleaseMeta {
  final String version;
  final int? buildNumber;
  final String? notes;
  final String? pageUrl;
  final List<AppReleaseAsset> assets;

  const _RemoteReleaseMeta({
    required this.version,
    this.buildNumber,
    this.notes,
    this.pageUrl,
    this.assets = const [],
  });
}

/// Reads the real version/build/ABIs from the Android package manager and checks
/// GitHub Releases for updates. Results are cached for ten minutes.
class AppVersionService extends ChangeNotifier {
  AppVersionService._();

  static final AppVersionService instance = AppVersionService._();

  static const MethodChannel _channel = MethodChannel('com.dab/downloader');
  static const String _repoSlug = 'Ajayk2049/Dab-Browser';
  static const String _defaultRef = 'HEAD';
  static const Duration _cacheTtl = Duration(minutes: 10);
  static const Duration _networkTimeout = Duration(seconds: 8);
  static const Duration defaultBackgroundCheckDelay = Duration(seconds: 90);

  AppVersionInfo? _cached;
  DateTime? _cachedAt;
  Future<AppVersionInfo>? _pending;
  Timer? _backgroundTimer;
  bool _backgroundScheduled = false;
  bool _isChecking = false;

  AppVersionInfo? get latestInfo => _cached;
  bool get isChecking => _isChecking;

  /// Schedules a single low-priority background check after app startup so
  /// cold-start rendering on low-powered devices stays unaffected.
  void scheduleBackgroundCheck({
    Duration delay = defaultBackgroundCheckDelay,
    Future<AppVersionInfo> Function()? loader,
  }) {
    if (_backgroundScheduled || (_cached?.updateAvailable ?? false)) return;
    _backgroundScheduled = true;
    _backgroundTimer?.cancel();
    _backgroundTimer = Timer(delay, () async {
      _backgroundTimer = null;
      if (_cached != null && (_cached!.updateAvailable || !_cached!.latestCheckFailed)) return;
      try {
        await (loader != null ? loader() : load());
      } catch (_) {}
    });
  }

  @visibleForTesting
  void resetForTesting() {
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    _backgroundScheduled = false;
    _cached = null;
    _cachedAt = null;
    _pending = null;
    _isChecking = false;
  }

  Future<AppVersionInfo> load({bool forceRefresh = false, void Function(AppVersionInfo installed)? onInstalled}) {
    final cached = _cached;
    final cachedAt = _cachedAt;
    if (!forceRefresh && cached != null && cachedAt != null) {
      // Once an update is already discovered in this session, stop re-checking.
      if (cached.updateAvailable) return Future.value(cached);
      if (!cached.latestCheckFailed && DateTime.now().difference(cachedAt) < _cacheTtl) {
        return Future.value(cached);
      }
    }
    return _pending ??= _load(onInstalled).whenComplete(() => _pending = null);
  }

  Future<AppVersionInfo> _load(void Function(AppVersionInfo installed)? onInstalled) async {
    _isChecking = true;
    try {
      final (versionName, buildNumber, supportedAbis) = await _readInstalledVersion();
      final installedOnly = AppVersionInfo(versionName: versionName, buildNumber: buildNumber, supportedAbis: supportedAbis);
      onInstalled?.call(installedOnly);
      if (_cached == null) {
        _cached = installedOnly;
        notifyListeners();
      }
      final latest = await _readLatestPublishedVersion();

      var updateAvailable = false;
      if (latest != null && versionName.isNotEmpty) {
        final comparison = _compareVersions(latest.version, versionName);
        final latestBuildNumber = latest.buildNumber;
        updateAvailable = comparison > 0 || (comparison == 0 && latestBuildNumber != null && latestBuildNumber > buildNumber);
      }

      final matchedAsset = latest == null ? null : AppUpdateInstaller.selectBestAsset(latest.assets, supportedAbis);

      final info = AppVersionInfo(
        versionName: versionName,
        buildNumber: buildNumber,
        supportedAbis: supportedAbis,
        latestVersion: latest?.version,
        latestBuild: latest?.buildNumber,
        updateAvailable: updateAvailable,
        latestCheckFailed: latest == null,
        releaseNotes: latest?.notes,
        releasePageUrl: latest?.pageUrl,
        matchedAsset: matchedAsset,
      );
      _cached = info;
      _cachedAt = DateTime.now();
      if (!info.latestCheckFailed) {
        _backgroundTimer?.cancel();
        _backgroundTimer = null;
      }
      return info;
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  Future<(String, int, List<String>)> _readInstalledVersion() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getAppVersionInfo',
      );
      final version = (res?['versionName'] as String? ?? '').trim();
      final build = (res?['versionCode'] as num?)?.toInt() ?? 0;
      final rawAbis = res?['supportedAbis'];
      final abis = rawAbis is List
          ? rawAbis.whereType<String>().where((e) => e.isNotEmpty).toList()
          : const <String>[];
      if (version.isNotEmpty) return (version, build, abis);
    } catch (_) {}
    return ('', 0, const <String>[]);
  }

  Future<_RemoteReleaseMeta?> _readLatestPublishedVersion() async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: _networkTimeout,
        receiveTimeout: _networkTimeout,
        sendTimeout: _networkTimeout,
        headers: const {'User-Agent': 'Dab-Browser-Version-Check'},
      ),
    );

    try {
      // A tagged GitHub release is the canonical "latest patch" when present.
      try {
        final res = await dio.get<Map<String, dynamic>>(
          'https://api.github.com/repos/$_repoSlug/releases/latest',
          options: Options(
            responseType: ResponseType.json,
            headers: const {'Accept': 'application/vnd.github+json'},
          ),
        );
        final data = res.data;
        if (data != null) {
          final parsed = _parseVersion(data['tag_name'] as String? ?? '');
          if (parsed != null) {
            final rawAssets = data['assets'] as List<dynamic>? ?? const [];
            final assets = rawAssets
                .whereType<Map<String, dynamic>>()
                .map(AppReleaseAsset.fromGitHubJson)
                .whereType<AppReleaseAsset>()
                .toList();
            final rawNotes = (data['body'] as String? ?? '').trim();
            final pageUrl = (data['html_url'] as String? ?? '').trim();
            return _RemoteReleaseMeta(
              version: parsed.$1,
              buildNumber: parsed.$2,
              notes: rawNotes.isNotEmpty ? rawNotes : null,
              pageUrl: pageUrl.isNotEmpty ? pageUrl : null,
              assets: assets,
            );
          }
        }
      } catch (_) {}

      // No releases yet: fall back to the version declared on the default branch.
      try {
        final res = await dio.get<String>(
          'https://raw.githubusercontent.com/$_repoSlug/$_defaultRef/pubspec.yaml',
          options: Options(responseType: ResponseType.plain),
        );
        final match = RegExp(
          r'^version:\s*([^\s#]+)',
          multiLine: true,
        ).firstMatch(res.data ?? '');
        if (match != null) {
          final parsed = _parseVersion(match.group(1)!);
          if (parsed != null) {
            return _RemoteReleaseMeta(
              version: parsed.$1,
              buildNumber: parsed.$2,
            );
          }
        }
      } catch (_) {}

      return null;
    } finally {
      dio.close(force: true);
    }
  }

  /// Parses `1.2.3`, `v1.2.3` or `1.2.3+418` into a normalized name and build.
  (String, int?)? _parseVersion(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final match = RegExp(r'^(\d+(?:\.\d+){0,2})(?:\+(\d+))?').firstMatch(cleaned);
    if (match == null) return null;
    return (_normalizeVersion(match.group(1)!), int.tryParse(match.group(2) ?? ''));
  }

  String _normalizeVersion(String version) {
    final parts = version.split('.');
    while (parts.length < 3) { parts.add('0'); }
    return parts.take(3).join('.');
  }

  int _compareVersions(String a, String b) {
    final left = _normalizeVersion(a).split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final right = _normalizeVersion(b).split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      if (left[i] != right[i]) return left[i].compareTo(right[i]);
    }
    return 0;
  }
}
