import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/settings/screens/app_update_screen.dart';
import 'package:browser/features/settings/services/app_update_installer.dart';
import 'package:browser/features/settings/services/app_version_service.dart';

void main() {
  group('AppVersionInfo short labels', () {
    test('shortInstalledLabel omits build number and shortLatestLabel handles nulls', () {
      const info = AppVersionInfo(
        versionName: '1.2.3',
        buildNumber: 45,
        latestVersion: '1.2.4',
        latestBuild: 46,
      );
      const unknownLatest = AppVersionInfo(versionName: '1.2.3', buildNumber: 45);

      expect(info.shortInstalledLabel, 'Version 1.2.3');
      expect(info.shortLatestLabel, '1.2.4');
      expect(unknownLatest.shortLatestLabel, 'Unknown');
    });

    test('scheduleBackgroundCheck triggers once after delay and ignores duplicate scheduling', () async {
      final service = AppVersionService.instance;
      service.resetForTesting();
      addTearDown(service.resetForTesting);

      var calls = 0;
      service.scheduleBackgroundCheck(
        delay: const Duration(milliseconds: 25),
        loader: () async {
          calls++;
          return const AppVersionInfo(
            versionName: '1.0.0',
            buildNumber: 1,
            latestVersion: '1.0.1',
            updateAvailable: true,
          );
        },
      );
      service.scheduleBackgroundCheck(
        delay: const Duration(milliseconds: 5),
        loader: () async {
          calls++;
          return const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
        },
      );

      expect(calls, 0);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(calls, 1);
    });
  });

  group('AppUpdateScreen', () {
    testWidgets(
      'renders showcase without build number, scrollable changelog, and pinned Update button',
      (tester) async {
        final longNotes = List.generate(
          40,
          (i) => '• Improvement item #${i + 1} for stability and speed.',
        ).join('\n');

        final info = AppVersionInfo(
          versionName: '1.0.0',
          buildNumber: 1,
          supportedAbis: const ['arm64-v8a'],
          latestVersion: '1.0.1',
          latestBuild: 2,
          updateAvailable: true,
          releaseNotes: longNotes,
          releasePageUrl: 'https://github.com/Ajayk2049/Dab-Browser/releases/tag/v1.0.1',
          matchedAsset: const AppReleaseAsset(
            name: 'Dab_Browser_release_arm64-v8a.apk',
            downloadUrl: 'https://example.com/Dab_Browser_release_arm64-v8a.apk',
            sizeBytes: 100 * 1024 * 1024,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AppUpdateScreen(initialInfo: info),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Update'), findsNWidgets(2)); // AppBar title + Update button
        expect(find.text('Dab Browser'), findsOneWidget);
        expect(find.text('Version 1.0.1 • 100.0 MB'), findsOneWidget);
        expect(find.textContaining('Build'), findsNothing);
        expect(find.text('CHANGELOG'), findsOneWidget);
        expect(find.byType(SingleChildScrollView), findsOneWidget);

        // Pinned Update CTA stays visible inside the viewport even with long changelog text.
        final buttonRect = tester.getRect(find.widgetWithText(FilledButton, 'Update'));
        expect(buttonRect.bottom <= 600, isTrue);
      },
    );

    testWidgets('shows Open release page fallback when no APK asset matched', (tester) async {
      String? poppedUrl;
      const info = AppVersionInfo(
        versionName: '1.0.0',
        buildNumber: 1,
        latestVersion: '1.0.1',
        updateAvailable: true,
        releasePageUrl: 'https://github.com/Ajayk2049/Dab-Browser/releases/tag/v1.0.1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  poppedUrl = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => const AppUpdateScreen(initialInfo: info),
                    ),
                  );
                },
                child: const Text('Open Screen'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Screen'));
      await tester.pumpAndSettle();

      expect(find.text('Open release page'), findsOneWidget);
      await tester.tap(find.text('Open release page'));
      await tester.pumpAndSettle();
      expect(poppedUrl, 'https://github.com/Ajayk2049/Dab-Browser/releases/tag/v1.0.1');
    });
  });
}
