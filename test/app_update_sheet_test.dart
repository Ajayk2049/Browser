import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/settings/services/app_update_installer.dart';
import 'package:browser/features/settings/services/app_version_service.dart';
import 'package:browser/features/settings/widgets/app_update_sheet.dart';

void main() {
  group('AppUpdateSheet', () {
    testWidgets('renders latest version, APK asset size, release notes, and Download & install', (tester) async {
      const info = AppVersionInfo(
        versionName: '1.0.0',
        buildNumber: 1,
        supportedAbis: ['arm64-v8a'],
        latestVersion: '1.0.1',
        latestBuild: 2,
        updateAvailable: true,
        releaseNotes: '• Fixed App Links\n• Faster media pages',
        releasePageUrl: 'https://github.com/Ajayk2049/Dab-Browser/releases/tag/v1.0.1',
        matchedAsset: AppReleaseAsset(
          name: 'Dab_Browser_release_arm64-v8a.apk',
          downloadUrl: 'https://example.com/Dab_Browser_release_arm64-v8a.apk',
          sizeBytes: 100 * 1024 * 1024,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => AppUpdateSheet.show(context, info: info),
                child: const Text('Show Update'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Update'));
      await tester.pumpAndSettle();

      expect(find.text('Update 1.0.1 (Build 2)'), findsOneWidget);
      expect(find.text('Dab_Browser_release_arm64-v8a.apk • 100.0 MB'), findsOneWidget);
      expect(find.textContaining('Fixed App Links'), findsOneWidget);
      expect(find.text('Download & install'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);

      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Download & install'), findsNothing);
    });

    testWidgets('shows Open release fallback when no APK asset matched', (tester) async {
      String? returnedUrl;
      const info = AppVersionInfo(
        versionName: '1.0.0',
        buildNumber: 1,
        latestVersion: '1.0.1',
        updateAvailable: true,
        releasePageUrl: 'https://github.com/Ajayk2049/Dab-Browser/releases/tag/v1.0.1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  returnedUrl = await AppUpdateSheet.show(context, info: info);
                },
                child: const Text('Show Update'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Update'));
      await tester.pumpAndSettle();

      expect(find.text('Open release'), findsOneWidget);
      await tester.tap(find.text('Open release'));
      await tester.pumpAndSettle();
      expect(returnedUrl, 'https://github.com/Ajayk2049/Dab-Browser/releases/tag/v1.0.1');
    });
  });
}
