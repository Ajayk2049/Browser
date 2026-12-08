import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/settings/services/app_update_installer.dart';
import 'package:browser/features/settings/services/app_version_service.dart';

void main() {
  group('AppReleaseAsset & ABI selection', () {
    final assets = [
      AppReleaseAsset.fromGitHubJson({
        'name': 'Dab_Browser_release_armeabi-v7a.apk',
        'browser_download_url': 'https://example.com/v7a.apk',
        'size': 96000000,
        'digest': 'sha256:aaaa',
      })!,
      AppReleaseAsset.fromGitHubJson({
        'name': 'Dab_Browser_release_arm64-v8a.apk',
        'browser_download_url': 'https://example.com/arm64.apk',
        'size': 100000000,
        'digest': 'sha256:bbbb',
      })!,
      AppReleaseAsset.fromGitHubJson({
        'name': 'Dab_Browser_release_x86_64.apk',
        'browser_download_url': 'https://example.com/x86_64.apk',
        'size': 98000000,
      })!,
      AppReleaseAsset.fromGitHubJson({
        'name': 'Dab_Browser_release_universal.apk',
        'browser_download_url': 'https://example.com/universal.apk',
        'size': 150000000,
      })!,
    ];

    test('parses sha256 digest and ignores non-apk assets', () {
      expect(
        AppReleaseAsset.fromGitHubJson({
          'name': 'checksums.txt',
          'browser_download_url': 'https://example.com/checksums.txt',
          'size': 120,
        }),
        isNull,
      );
      expect(assets[1].sha256, 'bbbb');
      expect(assets[2].sha256, isNull);
    });

    test('matches preferred ABI first and falls back to universal APK', () {
      final arm64 = AppUpdateInstaller.selectBestAsset(assets, ['arm64-v8a', 'armeabi-v7a']);
      expect(arm64?.name, 'Dab_Browser_release_arm64-v8a.apk');

      final fallback = AppUpdateInstaller.selectBestAsset(assets, ['riscv64']);
      expect(fallback?.name, 'Dab_Browser_release_universal.apk');
    });

    test('32-bit x86 does not match an x86_64 asset', () {
      final onlyX86 = [
        AppReleaseAsset.fromGitHubJson({
          'name': 'Dab_Browser_release_x86_64.apk',
          'browser_download_url': 'https://example.com/x86_64.apk',
          'size': 1,
        })!,
        AppReleaseAsset.fromGitHubJson({
          'name': 'Dab_Browser_release_universal.apk',
          'browser_download_url': 'https://example.com/universal.apk',
          'size': 1,
        })!,
      ];
      expect(
        AppUpdateInstaller.selectBestAsset(onlyX86, ['x86'])?.name,
        'Dab_Browser_release_universal.apk',
      );
      expect(
        AppUpdateInstaller.selectBestAsset(onlyX86, ['x86_64'])?.name,
        'Dab_Browser_release_x86_64.apk',
      );
    });

    test('maps native install status codes accurately', () {
      expect(AppUpdateInstallStatus.fromNativeCode('LAUNCHED'), AppUpdateInstallStatus.launched);
      expect(AppUpdateInstallStatus.fromNativeCode('NEEDS_PERMISSION'), AppUpdateInstallStatus.needsPermission);
      expect(AppUpdateInstallStatus.fromNativeCode('SHA256_MISMATCH'), AppUpdateInstallStatus.sha256Mismatch);
      expect(AppUpdateInstallStatus.fromNativeCode('FILE_NOT_FOUND'), AppUpdateInstallStatus.fileNotFound);
      expect(AppUpdateInstallStatus.fromNativeCode('OTHER'), AppUpdateInstallStatus.installError);
    });

    test('AppVersionInfo exposes release metadata defaults cleanly', () {
      const info = AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
      expect(info.installedLabel, 'Version 1.0.0 (Build 1)');
      expect(info.matchedAsset, isNull);
      expect(info.supportedAbis, isEmpty);
    });
  });
}
