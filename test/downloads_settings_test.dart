import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/downloads/services/download_preferences_service.dart';
import 'package:browser/features/settings/screens/downloads_settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('dab_downloads_settings_test_');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathChannel,
      (call) async => tempDir.path,
    );
  });

  tearDownAll(() async {
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathChannel,
      null,
    );
    if (tempDir.existsSync()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {
        // Windows may briefly hold a lock on the temp files; best-effort cleanup.
      }
    }
  });

  group('DownloadsSettingsScreen & DownloadPreferencesService', () {
    test('shouldConfirmDownload separates direct URLs from magnet & torrent files', () async {
      final prefs = DownloadPreferencesService.instance;
      await prefs.init();

      expect(prefs.confirmBeforeDownload, isFalse);
      expect(prefs.confirmBeforeTorrent, isTrue);

      expect(prefs.shouldConfirmDownload('https://example.com/archive.zip'), isFalse);
      expect(prefs.shouldConfirmDownload('magnet:?xt=urn:btih:1234567890abcdef1234567890abcdef12345678'), isTrue);
      expect(prefs.shouldConfirmDownload('https://example.com/ubuntu.torrent'), isTrue);
      expect(prefs.shouldConfirmDownload('/storage/emulated/0/Download/linux.torrent'), isTrue);

      await prefs.setConfirmBeforeDownload(true);
      await prefs.setConfirmBeforeTorrent(false);
      expect(prefs.shouldConfirmDownload('https://example.com/archive.zip'), isTrue);
      expect(prefs.shouldConfirmDownload('magnet:?xt=urn:btih:abc'), isFalse);

      await prefs.setConfirmBeforeDownload(false);
      await prefs.setConfirmBeforeTorrent(true);
    });

    testWidgets('shows and toggles Direct vs Torrent confirmation switches independently', (tester) async {
      final prefs = DownloadPreferencesService.instance;
      await prefs.init();
      await prefs.setConfirmBeforeDownload(false);
      await prefs.setConfirmBeforeTorrent(true);

      await tester.pumpWidget(
        const MaterialApp(home: DownloadsSettingsScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Downloads'), findsOneWidget);
      expect(find.text('CONFIRMATION'), findsOneWidget);
      expect(find.text('Direct download confirmation'), findsOneWidget);
      expect(find.text('Torrent & magnet confirmation'), findsOneWidget);
      expect(find.text('Start direct downloads automatically without asking'), findsOneWidget);
      expect(find.text('Ask to review torrent folder & pick files before starting'), findsOneWidget);

      final switches = find.byType(Switch);
      expect(switches, findsNWidgets(2));

      await tester.tap(switches.at(0));
      await tester.pumpAndSettle();
      expect(prefs.confirmBeforeDownload, isTrue);
      expect(find.text('Ask before starting files, videos & direct links'), findsOneWidget);

      await tester.tap(switches.at(1));
      await tester.pumpAndSettle();
      expect(prefs.confirmBeforeTorrent, isFalse);
      expect(find.text('Start magnet links & .torrent files automatically'), findsOneWidget);

      await prefs.setConfirmBeforeDownload(false);
      await prefs.setConfirmBeforeTorrent(true);
    });
  });
}
