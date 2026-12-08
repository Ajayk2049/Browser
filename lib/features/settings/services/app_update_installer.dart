import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Metadata for a single APK asset attached to a GitHub release.
class AppReleaseAsset {
  final String name;
  final String downloadUrl;
  final int sizeBytes;
  final String? sha256;

  const AppReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256,
  });

  static AppReleaseAsset? fromGitHubJson(Map<String, dynamic> json) {
    final name = (json['name'] as String? ?? '').trim();
    final url = (json['browser_download_url'] as String? ?? '').trim();
    if (name.isEmpty || url.isEmpty || !name.toLowerCase().endsWith('.apk')) {
      return null;
    }
    final rawDigest = (json['digest'] as String? ?? '').trim();
    final sha256 = rawDigest.toLowerCase().startsWith('sha256:')
        ? rawDigest.substring(7).trim()
        : null;
    return AppReleaseAsset(
      name: name,
      downloadUrl: url,
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      sha256: (sha256 != null && sha256.isNotEmpty) ? sha256 : null,
    );
  }
}

/// Outcome of attempting to download, verify, and install a release APK.
enum AppUpdateInstallStatus {
  launched,
  needsPermission,
  sha256Mismatch,
  fileNotFound,
  downloadFailed,
  installError;

  static AppUpdateInstallStatus fromNativeCode(String? code) {
    switch (code) {
      case 'LAUNCHED':
        return AppUpdateInstallStatus.launched;
      case 'NEEDS_PERMISSION':
        return AppUpdateInstallStatus.needsPermission;
      case 'SHA256_MISMATCH':
        return AppUpdateInstallStatus.sha256Mismatch;
      case 'FILE_NOT_FOUND':
        return AppUpdateInstallStatus.fileNotFound;
      default:
        return AppUpdateInstallStatus.installError;
    }
  }
}

/// Handles ABI-matched APK selection, download to cacheDir, SHA-256 verification,
/// and launching Android's package installer via MethodChannel.
class AppUpdateInstaller {
  AppUpdateInstaller._();

  static final AppUpdateInstaller instance = AppUpdateInstaller._();
  static const MethodChannel _channel = MethodChannel('com.dab/downloader');

  static const List<String> _knownAbis = ['arm64-v8a', 'armeabi-v7a', 'x86_64', 'x86'];

  /// Selects the best APK asset matching [supportedAbis], falling back to a universal APK.
  static AppReleaseAsset? selectBestAsset(
    List<AppReleaseAsset> assets,
    List<String> supportedAbis,
  ) {
    final apks = assets.where((a) => a.name.toLowerCase().endsWith('.apk')).toList();
    if (apks.isEmpty) return null;

    for (final abi in supportedAbis) {
      final token = abi.toLowerCase().trim();
      final underscoreToken = token.replaceAll('-', '_');
      for (final asset in apks) {
        final lower = asset.name.toLowerCase();
        if (lower.contains(token) || lower.contains(underscoreToken)) {
          return asset;
        }
      }
    }

    for (final asset in apks) {
      final lower = asset.name.toLowerCase();
      final hasOtherAbi = _knownAbis.any(
        (abi) => lower.contains(abi) || lower.contains(abi.replaceAll('-', '_')),
      );
      if (!hasOtherAbi) return asset;
    }
    return null;
  }

  Future<bool> canInstallUpdates() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallUpdates') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openInstallPermissionSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openInstallUnknownAppsSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<String?> downloadApk(
    AppReleaseAsset asset, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final updatesDir = Directory('${tempDir.path}${Platform.pathSeparator}updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    final safeName = asset.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final targetPath = '${updatesDir.path}${Platform.pathSeparator}$safeName';
    final tmpPath = '$targetPath.part';
    final tmpFile = File(tmpPath);
    if (await tmpFile.exists()) {
      await tmpFile.delete();
    }

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(minutes: 5),
        headers: const {'User-Agent': 'Dab-Browser-Updater'},
      ),
    );
    try {
      await dio.download(
        asset.downloadUrl,
        tmpPath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          final resolvedTotal = total > 0 ? total : asset.sizeBytes;
          onProgress?.call(received, resolvedTotal);
        },
      );
      final targetFile = File(targetPath);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tmpFile.rename(targetPath);
      return targetPath;
    } catch (_) {
      if (await tmpFile.exists()) {
        try { await tmpFile.delete(); } catch (_) {}
      }
      return null;
    } finally {
      dio.close(force: true);
    }
  }

  Future<AppUpdateInstallStatus> installDownloadedApk(
    String filePath, {
    String? expectedSha256,
  }) async {
    try {
      final code = await _channel.invokeMethod<String>('installUpdateApk', {
        'filePath': filePath,
        'sha256': expectedSha256,
      });
      return AppUpdateInstallStatus.fromNativeCode(code);
    } catch (_) {
      return AppUpdateInstallStatus.installError;
    }
  }

  Future<AppUpdateInstallStatus> downloadAndInstall(
    AppReleaseAsset asset, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final allowed = await canInstallUpdates();
    if (!allowed) return AppUpdateInstallStatus.needsPermission;

    final filePath = await downloadApk(
      asset,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    if (filePath == null) return AppUpdateInstallStatus.downloadFailed;

    return installDownloadedApk(filePath, expectedSha256: asset.sha256);
  }
}
